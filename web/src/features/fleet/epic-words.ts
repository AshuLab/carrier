import { codedWords } from '../../core/copy/coded.ts';
import * as copy from '../../core/copy/copy.generated.ts';
import type { EpicGroup } from '../../core/fleet/epics/groups.ts';
import type { ActiveEpic, EpicRow, EpicState } from '../../core/fleet/epics/rows.ts';
import type { FleetWork } from '../../core/fleet/standing.ts';

const locale = navigator.language;

export const workWords: Record<FleetWork['is'], string> = {
  running: copy.sidebarRunning(locale), idle: copy.sidebarIdle(locale), paused: copy.sidebarPaused(locale), stopped: copy.sidebarStopped(locale), problem: copy.sidebarProblem(locale), connecting: copy.sidebarConnecting(locale),
};
export const workTone = (is: FleetWork['is']) => (is === 'running' ? 'success' : is === 'paused' || is === 'problem' ? 'warning' : 'secondary');

export const stateWords: Record<EpicState, string> = {
  needsYou: copy.epicsStateNeedsAttention(locale), running: copy.epicsStateRunning(locale), waiting: copy.epicsStateUpNext(locale), ready: copy.epicsStateReady(locale), done: copy.epicsStateDone(locale), cancelled: copy.epicsStateCancelled(locale),
};
export const epicGroupTitle = ({ of, title }: EpicGroup) => title ?? (of === 'repo' ? '' : stateWords[of]);
export const epicTitle = ({ title, issue }: Pick<EpicRow, 'title' | 'issue'>) => title ?? copy.epicsTitleFallback(locale, { issue: String(issue) });

/** Its stage, with the round of the review or the slices that are done. */
export function stageLine({ stage, round, maxReviews, slices }: ActiveEpic): string {
  const words = stage === null ? copy.sidebarStageStarting(locale) : { ship: copy.sidebarStageShip, review: copy.sidebarStageReview, fix: copy.sidebarStageFix }[stage](locale);
  if (round !== null) return copy.sidebarStageRound(locale, { stage: words, round, max: maxReviews });
  return slices !== null && slices.total > 0 ? copy.sidebarStageSlices(locale, { stage: words, done: slices.done, total: slices.total }) : words;
}

/** What is asked before Fleet stops with epics running. */
export const stopQuestion = (running: number) => ({ title: copy.alertStopTitle(locale), detail: copy.alertStopMessage(locale, { running }), action: copy.chatStop(locale), destructive: true });

const needs: Partial<Record<string, string>> = {
  review_limit: copy.sidebarNeedReviewLimit(locale), agent_needs_human: copy.sidebarNeedAgentNeedsHuman(locale), retries_exhausted: copy.sidebarNeedRetriesExhausted(locale), timeout: copy.sidebarNeedTimeout(locale), auth: copy.sidebarNeedAuth(locale),
  workspace: copy.sidebarNeedWorkspace(locale), pr_invalid: copy.sidebarNeedPrInvalid(locale), skill_missing: copy.sidebarNeedSkillMissing(locale), reviewers_failed: copy.sidebarNeedReviewersFailed(locale), lead_limit: copy.sidebarNeedLeadLimit(locale),
};
export const reasonWords = ({ needsHumanReason: words, needsHumanCode, needsHumanParams }: ActiveEpic) => (words ? codedWords(locale, words, needsHumanCode, needsHumanParams) : undefined);
export const needWords = (epic: ActiveEpic) => needs[epic.needsHumanKind ?? ''] ?? reasonWords(epic) ?? copy.sidebarNeedYou(locale);

/** What matters of it where it is: why it stopped, what its agent does, what it waits for, or its pull request. */
export function epicLine(row: EpicRow): string {
  switch (row.state) {
    case 'needsYou': return needWords(row.epic);
    case 'running': return row.doing ?? stageLine(row.epic);
    case 'waiting': return copy.sidebarWaitingForSlot(locale);
    case 'ready': return row.epic.prNumber === null ? copy.sidebarReadyForTest(locale) : copy.sidebarPr(locale, { number: String(row.epic.prNumber) });
    case 'done': return row.epic.prNumber === null ? copy.sidebarMerged(locale) : copy.sidebarPrMerged(locale, { number: String(row.epic.prNumber) });
    case 'cancelled': return row.epic.cancelReason || copy.sidebarCancelled(locale);
  }
}
