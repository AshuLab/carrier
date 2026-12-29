import { codedWords } from '../../../../../src/client/copy/coded.ts';
import * as copy from '../../../../../src/client/copy/copy.generated.ts';
import type { Preferences } from '../../../../../src/client/preferences/preferences.ts';
import { clockWords } from '../../preferences/time.ts';
import { paramOf } from './quota.ts';
import { isResting, type ActiveEpic } from './rows.ts';

// What is said of an epic wherever it is shown: its page, the lists, the tray and the notifications.

type Words = (locale: string) => string;
export const raised = (words: string) => words.charAt(0).toUpperCase() + words.slice(1);
export const lowered = (words: string) => words.charAt(0).toLowerCase() + words.slice(1);

/** The step it is on, by the names of its timeline: "building · 3 of 5", "fixing · 2 changes". */
export function runningWords(locale: string, { preparing, lead, stage, blockers, round, maxReviews, slices }: ActiveEpic): string {
  if (preparing) return lowered(copy.epicsTimelineVerb(locale, { kind: preparing }));
  if (lead) return lowered(copy.epicsTimelineNoun(locale, { kind: 'final' }));
  const words = stage === null ? copy.sidebarStageStarting(locale) : { ship: copy.sidebarStageShip, review: copy.sidebarStageReview, fix: copy.sidebarStageFix }[stage](locale);
  if (stage === 'fix' && blockers > 0) return `${words} · ${copy.epicsTimelineChanges(locale, { count: blockers })}`;
  if (round !== null) return copy.sidebarStageRound(locale, { stage: words, round, max: maxReviews });
  return slices !== null && slices.total > 0 ? copy.sidebarStageSlices(locale, { stage: words, ...slices }) : words;
}

const stageNouns = { triage: 'triage', refine: 'refine', ship: 'build', review: 'review', lead: 'final' } as const;
function stageNoun(locale: string, stage: unknown): string | undefined {
  if (stage === 'fix') return copy.sessionPlaceFix(locale).toLowerCase();
  return typeof stage === 'string' && stage in stageNouns ? copy.epicsTimelineNoun(locale, { kind: stageNouns[stage as keyof typeof stageNouns] }).toLowerCase() : undefined;
}
/** Fleet's own reason. The one it gives of a triage sends the person to GitHub, and its stages are its own names. */
export function reasonWords(locale: string, { needsHumanKind, needsHumanReason: words, needsHumanCode, needsHumanParams: params }: Pick<ActiveEpic, 'needsHumanKind' | 'needsHumanReason' | 'needsHumanCode' | 'needsHumanParams'>): string | undefined {
  if (needsHumanKind === 'triage_human') return copy.epicsAnswerTriageWords(locale);
  const stage = stageNoun(locale, params?.stage);
  return words ? codedWords(locale, words, needsHumanCode, stage === undefined ? params : { ...params, stage }) : undefined;
}

const stops: Partial<Record<string, Words>> = {
  review_limit: copy.sidebarNeedReviewLimit, agent_needs_human: copy.sidebarNeedAgentNeedsHuman, triage_human: copy.sidebarNeedAgentNeedsHuman, retries_exhausted: copy.sidebarNeedRetriesExhausted, timeout: copy.sidebarNeedTimeout,
  auth: copy.sidebarNeedAuth, workspace: copy.sidebarNeedWorkspace, pr_invalid: copy.sidebarNeedPrInvalid, skill_missing: copy.sidebarNeedSkillMissing, reviewers_failed: copy.sidebarNeedReviewersFailed,
  engine_error: copy.sidebarNeedEngineError, lead_limit: copy.sidebarNeedLeadLimit,
};
/** Why it stopped, in lower case. An error of the provider is told as a stop on the quota and is not one: it keeps Fleet's words. */
export function stopWords(locale: string, epic: ActiveEpic): string {
  if (epic.needsHumanKind === 'usage_limit' && paramOf(epic, 'cause') !== 'serverError') return copy.sidebarNoQuota(locale).toLowerCase();
  return stops[epic.needsHumanKind ?? '']?.(locale) ?? reasonWords(locale, epic) ?? copy.sidebarNeedYou(locale);
}

/** With no detail no GitHub token could be made, so no agent ran; with one, the agent's tool refused its account. */
function refusedOf(epic: ActiveEpic): 'identity' | 'account' | 'other' {
  if (epic.needsHumanCode === 'epic.stop.authProfileRemoved') return 'identity';
  if (epic.needsHumanCode !== 'epic.stop.auth') return 'other';
  return paramOf(epic, 'detail') === undefined ? 'identity' : 'account';
}
const errors: Partial<Record<string, Words>> = {
  retries_exhausted: copy.epicsErrorRetriesExhausted, timeout: copy.epicsErrorTimeout, workspace: copy.epicsErrorWorkspace, pr_invalid: copy.epicsErrorPrInvalid, skill_missing: copy.epicsErrorSkillMissing, engine_error: copy.epicsErrorEngine,
  reviewers_failed: copy.epicsErrorReviewersFailed,
};
/** What failed and how to fix it; undefined for a stop that is no error. */
export const errorWords = (locale: string, epic: ActiveEpic): string | undefined =>
  epic.needsHumanKind === 'auth' ? copy.epicsErrorAuth(locale, { which: refusedOf(epic) }) : errors[epic.needsHumanKind ?? '']?.(locale);

/** Fleet's clock and how the person reads times. `isHeld`: it is paused or stopping, and nothing goes on by itself. */
export type Times = { now: number; chosen: Pick<Preferences, 'display.timeStyle' | 'display.clock'>; isHeld?: boolean };
export function dayOf(locale: string, at: number, now: number): { kind: 'today' | 'tomorrow' | 'other'; day: string } {
  const [day, today] = [new Date(at), new Date(now)];
  if (day.toDateString() === today.toDateString()) return { kind: 'today', day: '' };
  if (day.toDateString() === new Date(today.getFullYear(), today.getMonth(), today.getDate() + 1).toDateString()) return { kind: 'tomorrow', day: '' };
  return { kind: 'other', day: new Intl.DateTimeFormat(locale, { month: 'short', day: 'numeric' }).format(day) };
}
/** When one that ran out of quota goes on by itself; undefined for any other. */
export function goesOnWords(locale: string, epic: ActiveEpic, { now, chosen, isHeld }: Times): string | undefined {
  if (isResting(epic) === false) return undefined;
  if (isHeld) return copy.epicsQuotaGoesOnResumed(locale);
  const at = epic.resumeAt!;
  // a time already past: Fleet looks again at its next check
  const when = at > now ? copy.epicsQuotaAt(locale, { ...dayOf(locale, at, now), time: clockWords(at, chosen, locale) }) : copy.epicsQuotaNextCheck(locale);
  return copy.epicsQuotaGoesOn(locale, { when });
}
