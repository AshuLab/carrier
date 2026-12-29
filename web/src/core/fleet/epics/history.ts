import type { EngineReplies } from '../../../../../src/client/connection/protocol.ts';
import type { ActiveEpic } from './rows.ts';

// What the agents' sessions say of an epic: the step each belongs to, whose verdicts stand and which runs are one conversation. The same as `apple/Sources/CarrierCore/Epics/EpicTimeline*.swift` and `AgentSession.swift`.

export type Run = EngineReplies['sessions']['sessions'][number];
export type EpicDetail = EngineReplies['epic'];
type Round = EpicDetail['rounds'][number];
export type StepKind = 'queued' | 'triage' | 'refine' | 'build' | 'final' | 'ready' | 'merged' | 'cancelled' | `review ${number}`;
/** The sessions of one step; a review and the fixes it asked for are one. */
export type Group = { kind: StepKind; runs: Run[] };

/** The number of a review; undefined for any other step. */
export const reviewOf = (kind: StepKind | undefined) => (kind?.startsWith('review ') ? Number(kind.slice(7)) : undefined);
export const isAuthor = ({ stage }: Run) => stage === 'ship' || stage === 'fix';
export const isReview = ({ stage }: Run) => stage === 'review' || stage === 'lead';

/** `runs` are the oldest first. */
export function grouped(runs: Run[]): Group[] {
  const groups: Group[] = [];
  const kindOf = ({ stage, round }: Run): StepKind => {
    const last = groups.at(-1)?.kind;
    if (stage === 'triage' || stage === 'refine') return stage;
    if (stage === 'lead') return 'final';
    if (stage === 'review') return `review ${round ?? 1}`;
    if (stage === 'fix') return last !== undefined && (last === 'final' || reviewOf(last) !== undefined) ? last : `review ${round ?? 1}`;
    return 'build';
  };
  for (const run of runs) {
    const kind = kindOf(run);
    if (groups.at(-1)?.kind === kind) groups.at(-1)!.runs.push(run);
    else groups.push({ kind, runs: [run] });
  }
  return groups;
}

export function currentKind({ preparing, lead, stage, round }: ActiveEpic, groups: Group[]): StepKind {
  if (preparing) return preparing;
  if (lead) return 'final';
  if (stage === 'ship' || stage === null) return 'build';
  return `review ${round ?? reviewOf(groups.at(-1)?.kind) ?? 1}`;
}

/** Time worked: the parallel ones count once, and the hours stopped or waiting are left out. `now` ends the ones still running. */
export function worked(runs: Run[], now?: number): number | undefined {
  const spans = runs.flatMap(({ startedAt, finishedAt, status }) => {
    const end = finishedAt ?? (status === 'running' ? now : undefined);
    return end === undefined ? [] : [{ startedAt, end }];
  }).sort((one, other) => one.startedAt - other.startedAt);
  if (spans.length === 0) return undefined;
  let [total, reached] = [0, -Infinity];
  for (const { startedAt, end } of spans) {
    total += Math.max(0, end - Math.max(startedAt, reached));
    reached = Math.max(reached, end);
  }
  return total;
}

/** Each reviewer's last review of the step, but the ones set aside. */
export function standing({ runs }: Group): Run[] {
  const reviews = runs.filter(isReview);
  const last = new Map(reviews.map((run) => [`${run.stage} ${run.reviewer ?? ''}`, run]));
  return reviews.filter((run) => run.setAside !== true && [...last.values()].includes(run));
}
export const outcomesOf = (group: Group) => standing(group).flatMap(({ result }) => result?.outcome ?? []);

/** The round of a review step. A restart counts from 1 again, so its sessions tell it apart; an older Fleet only has the number. */
function roundOf({ kind, runs }: Group, detail: EpicDetail | undefined): Round | undefined {
  const number = reviewOf(kind);
  if (number === undefined || detail === undefined) return undefined;
  if (detail.rounds.every(({ executionIds }) => executionIds === undefined)) return detail.rounds.findLast(({ round }) => round === number);
  return detail.rounds.findLast(({ executionIds }) => executionIds?.some((id) => runs.some(({ executionId }) => executionId === id)));
}

/** The blockers a review step was left with: of one reviewer, or of all of them. 0 when Fleet has not said. */
export function changesOf(group: Group, detail: EpicDetail | undefined, slot?: string): number {
  const round = roundOf(group, detail);
  if (round === undefined) return 0;
  const all = [{ slot: round.slot ?? 'reviewer', blockers: round.blockers }, ...(round.otherReviewers ?? [])];
  return all.filter((one) => slot === undefined || one.slot === slot).flatMap(({ blockers }) => blockers).filter(({ mark }) => mark !== 'fixed').length;
}

/** The suggestions of the pass after an approval: 0 unless every verdict that stands approved and a fix follows. */
export function attendedOf(group: Group, detail: EpicDetail | undefined): number {
  const outcomes = outcomesOf(group);
  const round = roundOf(group, detail);
  if (round === undefined || group.runs.every(({ stage }) => stage !== 'fix') || outcomes.includes('completed') === false || outcomes.includes('changes_requested')) return 0;
  return [round, ...(round.otherReviewers ?? [])].reduce((sum, { observations }) => sum + (observations?.length ?? 0), 0);
}

/** Whether `run` goes on in the conversation of `last`. One that runs has no `resume` yet, so how `last` ended tells. */
function goesOn(last: Run, run: Run): boolean {
  if (last.setAside || last.agent.harness !== run.agent.harness || last.agent.provider !== run.agent.provider) return false;
  if (last.resume && run.resume) return last.resume.sessionId === run.resume.sessionId;
  if (last.status === 'running' || last.status === 'interrupted') return true;
  // only the builder goes on after it finished, and whoever asked: a review launched again is a new conversation
  if (last.status === 'finished') return run.status !== 'running' || isAuthor(run) || last.result?.outcome === 'needs_human';
  // it is retried in the same conversation unless it was lost; a timeout is not retried
  return run.status === 'running' && last.resume !== null && last.failure?.kind !== 'session_lost' && (isAuthor(run) || last.status !== 'timed_out');
}

/** The runs that are one session with `id`, and which attempt it is. The builder keeps one through ship and fix; every other has one for each review. */
export function agentRuns(id: string, history: Run[]): { runs: Run[]; attempt: number } | undefined {
  const sessions: { runs: Run[]; attempt: number }[] = [];
  const open = new Map<string, (typeof sessions)[number]>();
  const lost = new Map<string, number>();
  for (const run of history) {
    const author = isAuthor(run);
    // after the builder worked, a review of the same number is another one: a restart counts from 1 again
    if (author) for (const slots of [open, lost]) for (const slot of slots.keys()) if (slot !== 'author') slots.delete(slot);
    const slot = author ? 'author' : `${run.stage} ${run.reviewer ?? ''} ${run.round ?? 0}`;
    const last = open.get(slot);
    if (last !== undefined && goesOn(last.runs.at(-1)!, run)) last.runs.push(run);
    else {
      const made = { runs: [run], attempt: (lost.get(slot) ?? 0) + 1 };
      open.set(slot, made);
      sessions.push(made);
    }
    if (run.status === 'finished') lost.set(slot, 0);
    else if (run.status !== 'running') lost.set(slot, (lost.get(slot) ?? 0) + 1);
  }
  return sessions.find(({ runs }) => runs.some(({ executionId }) => executionId === id));
}
