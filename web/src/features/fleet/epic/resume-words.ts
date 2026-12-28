import { Refused } from '../../../../../src/client/connection/service.ts';
import * as copy from '../../../../../src/client/copy/copy.generated.ts';
import { attentionOf, type ActiveEpic } from '../../../core/fleet/epics/rows.ts';
import { errorWords, raised, reasonWords, stopWords } from '../epic-words.ts';

const locale = navigator.language;

export type StopNotice = { title: string; words: string; /** Fleet's own reason of an error or of a stop on the quota: it names what failed. */ detail?: string };
/** Why an epic stopped and what to do before it goes on. */
export function stopNotice(epic: ActiveEpic, isStopping = false): StopNotice {
  const { needsHumanKind: kind, maxReviews } = epic;
  const words = kind === 'review_limit' ? copy.epicsResumeWordsReviewLimit(locale, { count: maxReviews })
    : kind === 'agent_needs_human' ? copy.epicsResumeWordsAgentNeedsHuman(locale)
      : kind === 'triage_human' ? copy.epicsResumeWordsTriageHuman(locale) : (errorWords(epic) ?? copy.epicsResumeWordsOther(locale));
  return {
    title: raised(stopWords(epic)),
    words: isStopping ? `${words} ${copy.fleetStoppingResume(locale)}` : words,
    detail: attentionOf(epic) === 'error' || kind === 'usage_limit' ? reasonWords(epic) : undefined,
  };
}
/** What resuming does, to agree to. */
export const resumeDoes = [copy.epicsResumeSheetLabel, copy.epicsResumeSheetStart, copy.epicsResumeSheetRounds, copy.epicsResumeSheetStops].map((words) => `• ${words(locale)}`).join('\n');

const refusals: Record<string, string> = {
  'epic.unknown': copy.epicsResumeRefusedUnknown(locale), 'resume.notStopped': copy.epicsResumeRefusedNotStopped(locale), 'github.unavailable': copy.epicsResumeRefusedGithub(locale), 'resume.didNotRestart': copy.epicsResumeRefusedNotRestarted(locale),
  'resume.stopping': copy.fleetStoppingRefused(locale),
};
/** Fleet's words for these say it all. */
const ownWords = new Set<string | undefined>(['resume.answerFileRefused', 'resume.answerFileTooLarge', 'resume.quotaTimeUnknown', 'resume.notOnQuota']);
/** Why it did not go on. */
export function resumeRefusal(error: Error): string {
  if (error instanceof Refused === false) return copy.epicsResumeStopped(locale);
  return ownWords.has(error.code) ? error.message : (refusals[error.code ?? ''] ?? copy.epicsResumeFailed(locale, { reason: error.message }));
}
