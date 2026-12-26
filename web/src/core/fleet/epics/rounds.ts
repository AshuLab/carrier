import { isSameBlocker, openBlockers, type Blocker, type Round } from './findings.ts';
import type { EpicDetail } from './pipeline.ts';
import type { EpicRow } from './rows.ts';

// The rounds of review of an epic: what each found, what became of it and where the last one is.

/** `approximate` when it was told apart by its title, which can have changed. */
export type RoundBlocker = { blocker: Blocker; mark: 'new' | 'carried' | 'fixed' | { since: number }; approximate: boolean };
export type RoundState = 'reviewing' | 'approved' | 'limitReached' | 'fixing' | 'allFixed' | 'carriedOver' | 'changesRequested';
export type RoundView = {
  /** Its place in the detail: a number of round can come twice, when the epic was resumed. */
  id: number;
  number: number;
  state: RoundState;
  /** Absent while its review is being written. */
  round?: Round;
  blockers: RoundBlocker[];
  /** How many more blockers are open than in the round before. */
  change?: number;
  /** Absent when there is nothing to fix. */
  fix?: 'current' | 'done' | 'waiting';
};
export type Rounds = { /** The one to look at now. */ current?: RoundView; /** The ones before, the last first. */ earlier: RoundView[] };

const hasFix = ({ fixedSha, fixMs }: Round) => fixedSha !== null || fixMs !== null;

/** The rounds split where the count begins again: a resumed epic is reviewed anew. */
function attemptsOf(rounds: Round[]): number[] {
  let attempt = 0;
  return rounds.map((round, at) => (at > 0 && round.round <= rounds[at - 1]!.round ? ++attempt : attempt));
}

export function epicRounds(row: EpicRow, detail: EpicDetail | undefined): Rounds {
  const rounds = detail?.rounds ?? [];
  const attempts = attemptsOf(rounds);
  const active = row.state === 'running' ? row.epic : undefined;
  const lastStage = detail?.stages.at(-1);
  const isIn = (stage: 'review' | 'fix') => active?.stage === stage || (lastStage?.stage === stage && lastStage.endedAt === null);
  const before = (at: number) => (at > 0 && attempts[at - 1] === attempts[at] ? at - 1 : undefined);
  const after = (at: number) => (at + 1 < rounds.length && attempts[at + 1] === attempts[at] ? at + 1 : undefined);

  /** A blocker of the last round: since which one it is open. */
  const sinceWhen = (blocker: Blocker, at: number): RoundBlocker => {
    let since = at;
    let match = blocker;
    let approximate = false;
    for (let earlier = before(at); earlier !== undefined; earlier = before(earlier)) {
      const open = openBlockers(rounds[earlier]!);
      if (earlier === before(at)) approximate = blocker.id === null || open.some(({ id }) => id === null);
      const found = open.find((other) => isSameBlocker(match, other));
      if (found === undefined) break;
      [since, match] = [earlier, found];
      approximate ||= found.id === null;
    }
    return { blocker, mark: since === at ? 'new' : { since: rounds[since]!.round }, approximate };
  };
  const blockersOf = (at: number): RoundBlocker[] => {
    const round = rounds[at]!;
    if (round.verdict === 'approved') return round.blockers.filter(({ mark }) => mark === 'fixed').map((blocker) => ({ blocker, mark: 'fixed', approximate: blocker.approximate }));
    const next = after(at);
    return openBlockers(round).map((blocker) => {
      if (next === undefined) return sinceWhen(blocker, at);
      const open = openBlockers(rounds[next]!);
      return { blocker, mark: open.some((other) => isSameBlocker(blocker, other)) ? 'carried' : 'fixed', approximate: blocker.id === null || open.some(({ id }) => id === null) };
    });
  };
  const viewOf = (at: number, isLatest: boolean): RoundView => {
    const round = rounds[at]!;
    const blockers = blockersOf(at);
    const isFixing = isLatest && isIn('fix') && round.verdict === 'changes_requested';
    const stateOf = (): RoundState => {
      if (round.verdict === 'approved') return 'approved';
      if (round.verdict === 'limit_reached') return 'limitReached';
      if (isFixing) return 'fixing';
      if (after(at) === undefined) return 'changesRequested';
      return blockers.some(({ mark }) => mark === 'carried') ? 'carriedOver' : 'allFixed';
    };
    const previous = before(at);
    const change = previous === undefined ? 0 : openBlockers(round).length - openBlockers(rounds[previous]!).length;
    const needsFix = round.verdict === 'changes_requested' || hasFix(round);
    return {
      id: at, number: round.round, state: stateOf(), round, blockers,
      ...(change !== 0 && { change }),
      ...(needsFix && { fix: isFixing ? 'current' : hasFix(round) ? 'done' : 'waiting' }),
    };
  };

  const last = rounds.at(-1);
  const isSettled = last !== undefined && (last.verdict === 'approved' || (last.verdict === 'changes_requested' && hasFix(last) === false));
  const earlier = (count: number) => rounds.slice(0, count).map((_, at) => viewOf(at, false)).reverse();
  if (isIn('review') && isSettled === false) {
    const number = active?.round ?? (last?.verdict === 'changes_requested' ? last.round + 1 : 1);
    return { current: { id: rounds.length, number, state: 'reviewing', blockers: [] }, earlier: earlier(rounds.length) };
  }
  if (last === undefined || active?.stage === 'ship') return { earlier: earlier(rounds.length) };
  return { current: viewOf(rounds.length - 1, true), earlier: earlier(rounds.length - 1) };
}
