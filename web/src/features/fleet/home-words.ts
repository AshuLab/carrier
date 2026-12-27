import * as copy from '../../core/copy/copy.generated.ts';
import type { ActiveEpic, EpicKey, Snapshot } from '../../core/fleet/epics/rows.ts';
import { spanWords } from '../span-words.ts';
import { needWords, stageLine } from './epic-words.ts';

const locale = navigator.language;

export const shortName = ({ repo, issue }: EpicKey) => `${repo.split('/').at(-1)} #${issue}`;
export const issueUrl = ({ repo, issue }: EpicKey) => `https://github.com/${repo}/issues/${issue}`;
export const agentName = (harness: string) => ({ claude: 'Claude', codex: 'Codex', agy: 'Antigravity' })[harness] ?? harness;
export const stageRole = { ship: copy.sessionRoleShip(locale), review: copy.sessionRoleReview(locale), fix: copy.sessionRoleFix(locale) };

function nextCheck({ nextCheckAt, now }: Snapshot): string {
  if (nextCheckAt === null) return copy.epicsNextCheckStarting(locale);
  return nextCheckAt <= now ? copy.epicsNextCheckNow(locale) : copy.epicsNextCheckLine(locale, { duration: spanWords(nextCheckAt - now) });
}
/** What it watches, since when and when it looks again. */
export const homeLine = (snapshot: Snapshot) =>
  [copy.epicsRepos(locale, { count: snapshot.watched.length }), copy.epicsUptime(locale, { duration: spanWords(snapshot.now - snapshot.startedAt) }), nextCheck(snapshot)].join(' · ');

/** Why it stopped, with what Fleet says of it when that adds something. */
export function stopLine(epic: ActiveEpic): string {
  const need = needWords(epic);
  const round = epic.needsHumanKind === 'review_limit' && epic.round !== null ? ` (${epic.round}/${epic.maxReviews})` : '';
  const reason = epic.needsHumanReason && epic.needsHumanReason.toLowerCase() !== need.toLowerCase() ? epic.needsHumanReason : undefined;
  return [need + round, reason, epic.blockers > 0 && copy.epicsBlockersOpen(locale, { count: epic.blockers })].filter(Boolean).join(' · ');
}

/** What can be counted of a running epic: its slices, then its rounds. */
export function progressOf({ stage, slices, round, maxReviews }: ActiveEpic): { done: number; total: number } | undefined {
  if (stage === 'ship' || stage === null) return slices !== null && slices.total > 0 ? slices : undefined;
  return round !== null && maxReviews > 0 ? { done: round, total: maxReviews } : undefined;
}
export function progressLine(epic: ActiveEpic): string {
  const steps = progressOf(epic);
  if (steps === undefined) return stageLine(epic);
  return epic.stage === 'ship' || epic.stage === null ? copy.epicsSlicesLine(locale, steps) : copy.epicsRoundLine(locale, { round: steps.done, max: steps.total });
}

export function queueLine(place: number, waitedMs: number | undefined): string {
  const isTeen = place % 100 >= 11 && place % 100 <= 13;
  const kind = isTeen ? 'other' : ({ 1: 'one', 2: 'two', 3: 'few' } as const)[place % 10] ?? 'other';
  return [copy.epicsQueuePlace(locale, { kind, place: String(place) }), waitedMs !== undefined && copy.epicsUpNextWaiting(locale, { duration: spanWords(waitedMs) })].filter(Boolean).join(' · ');
}

/** The places that are left, and who takes the next one. */
export function roomWords({ slots: { busy, total }, queue: [next] }: Snapshot): { title: string; line: string; isFull: boolean } {
  const free = Math.max(0, total - busy);
  return {
    title: free > 0 ? copy.epicsRoomFree(locale, { count: free }) : copy.epicsRoomAllUsed(locale, { total }),
    line: next === undefined ? copy.epicsRoomNothing(locale) : free > 0 ? copy.epicsRoomStartsNext(locale, { name: shortName(next) }) : copy.epicsRoomStartsWhenFree(locale, { name: shortName(next) }),
    isFull: free === 0,
  };
}
