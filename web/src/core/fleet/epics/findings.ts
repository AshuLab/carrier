import type { EpicDetail } from './pipeline.ts';

export type Round = EpicDetail['rounds'][number];
export type Blocker = Round['blockers'][number];

const normal = (title: string) => title.trim().split(/\s+/).join(' ').toLowerCase();
/** The same blocker in two rounds: by its id, or by its title when one of the two has none. */
export const isSameBlocker = (one: Blocker, other: Blocker) => (one.id !== null && other.id !== null ? one.id === other.id : normal(one.title) === normal(other.title));
export const openBlockers = ({ blockers }: Round) => blockers.filter(({ mark }) => mark !== 'fixed');

export type Findings = { round: Round; ready: boolean; /** The ones still open first. */ blockers: Blocker[] };

/**
 * What a review found, for the session that reviewed or the one that fixes it: the fixer's has the ones the next round saw fixed marked so.
 * Undefined while there is no review of that round, and for a fixer with nothing to fix.
 */
export function findingsOf(detail: EpicDetail | undefined, stage: string, round: number | null): Findings | undefined {
  const at = detail?.rounds.findLastIndex((one) => one.round === round) ?? -1;
  if (at < 0 || (stage !== 'review' && stage !== 'fix')) return undefined;
  const found = detail!.rounds[at]!;
  const later = detail!.rounds[at + 1];
  const asFixed = (blocker: Blocker): Blocker => {
    const verified = later?.blockers.find((other) => other.mark === 'fixed' && isSameBlocker(other, blocker));
    return verified === undefined ? blocker : { ...blocker, mark: 'fixed', approximate: verified.approximate };
  };
  const all = stage === 'review' ? found.blockers : openBlockers(found).map(asFixed);
  if (stage === 'fix' && all.length + found.observations.length === 0) return undefined;
  return { round: found, ready: found.verdict === 'approved', blockers: [...all.filter(({ mark }) => mark !== 'fixed'), ...all.filter(({ mark }) => mark === 'fixed')] };
}
