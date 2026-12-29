import * as copy from '../../../../src/client/copy/copy.generated.ts';
import type { EpicActions } from '../../core/fleet/epics/actions.ts';
import { quotaStop } from '../../core/fleet/epics/quota.ts';
import { attentionOf, type ActiveEpic, type Snapshot } from '../../core/fleet/epics/rows.ts';
import { spanWords } from '../span-words.ts';
import { raised, reasonWords, runningWords, shortName, stopWords } from './epic-words.ts';

const locale = navigator.language;

export const stageRole = { ship: copy.sessionRoleShip(locale), review: copy.sessionRoleReview(locale), fix: copy.sessionRoleFix(locale) };

/** What it watches and since when. */
export const homeLine = ({ watched, now, startedAt }: Snapshot) => [copy.epicsRepos(locale, { count: watched.length }), copy.epicsUptime(locale, { duration: spanWords(now - startedAt) })].join(' · ');

const oneLiners = new Set<string | null>(['review_limit', 'lead_limit', 'usage_limit', null]);
const spaced = (words: string) => words.toLowerCase().replaceAll('_', ' ');
/** Why it stopped: a question with the agent's words, any other only what it is, since its page says the rest. */
export function stopLine(epic: ActiveEpic): string {
  const { needsHumanKind: kind, round, maxReviews, blockers } = epic;
  const words = stopWords(epic);
  const said = attentionOf(epic) === 'error' || oneLiners.has(kind) ? undefined : reasonWords(epic);
  const reason = said !== undefined && said.toLowerCase() !== words.toLowerCase() && spaced(said) !== spaced(kind ?? '') ? said : undefined;
  const of = kind === 'review_limit' && round !== null ? ` (${round}/${maxReviews})` : '';
  return [raised(words) + of, reason, blockers > 0 && copy.epicsBlockersOpen(locale, { count: blockers })].filter(Boolean).join(' · ');
}

/** What the button of a stopped epic says, when its page has something to answer; `writes` when that is a box. */
export function turnAction(epic: ActiveEpic, { now, stopping }: Snapshot, can: EpicActions['can']): { words: string; writes: boolean } | undefined {
  const { needsHumanKind: kind, positions } = epic;
  if ((kind === 'agent_needs_human' || kind === 'triage_human') && can('resumeWithAnswer')) return { words: copy.epicsYourTurnAnswer(locale), writes: true };
  if ((kind === 'review_limit' || kind === 'lead_limit') && positions && positions.reviewer.blockers.length > 0 && can('resumeWithAnswer')) return { words: copy.epicsYourTurnDecide(locale), writes: true };
  return stopping !== true && quotaStop(epic, can, now) !== undefined ? { words: copy.epicsYourTurnChoose(locale), writes: false } : undefined;
}

/** What can be counted of a running epic: its slices, then its reviews. */
export function progressOf({ stage, slices, round, maxReviews }: ActiveEpic): { done: number; total: number } | undefined {
  if (stage === 'ship' || stage === null) return slices !== null && slices.total > 0 ? slices : undefined;
  return round !== null && maxReviews > 0 ? { done: round, total: maxReviews } : undefined;
}
export function progressLine(epic: ActiveEpic): string {
  const steps = progressOf(epic);
  if (steps === undefined) return runningWords(epic);
  return epic.stage === 'ship' || epic.stage === null ? copy.epicsSlicesLine(locale, steps) : copy.epicsRoundLine(locale, { round: steps.done, max: steps.total });
}

/** The places that are left, and who takes the next one. */
export function roomWords({ slots: { busy, total }, queue: [next], stopping }: Snapshot): { title: string; line: string; isFull: boolean } {
  const free = Math.max(0, total - busy);
  const line = stopping ? copy.fleetStoppingRoom(locale) : next === undefined ? copy.epicsRoomNothing(locale) : (free > 0 ? copy.epicsRoomStartsNext : copy.epicsRoomStartsWhenFree)(locale, { name: shortName(next) });
  return { title: free > 0 ? copy.epicsRoomFree(locale, { count: free }) : copy.epicsRoomAllUsed(locale, { total }), line, isFull: free === 0 };
}
