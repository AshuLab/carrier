import { Refused } from '../../../connection/service.ts';
import * as copy from '../../../core/copy/copy.generated.ts';
import type { ActiveEpic } from '../../../core/fleet/epics/rows.ts';

const locale = navigator.language;

/** What to do before a stopped epic goes on. */
export function beforeResuming({ needsHumanKind, maxReviews }: Pick<ActiveEpic, 'needsHumanKind' | 'maxReviews'>): string {
  switch (needsHumanKind) {
    case 'review_limit': return copy.epicsResumeWordsReviewLimit(locale, { count: maxReviews });
    case 'agent_needs_human': return copy.epicsResumeWordsAgentNeedsHuman(locale);
    case 'retries_exhausted': case 'timeout': case 'auth': case 'workspace': case 'pr_invalid': return copy.epicsResumeWordsFixCause(locale);
    default: return copy.epicsResumeWordsOther(locale);
  }
}
/** What resuming does, to agree to. */
export const resumeDoes = [copy.epicsResumeSheetLabel, copy.epicsResumeSheetStart, copy.epicsResumeSheetRounds, copy.epicsResumeSheetStops].map((words) => `• ${words(locale)}`).join('\n');

const refusals: Record<string, string> = {
  'epic.unknown': copy.epicsResumeRefusedUnknown(locale), 'resume.notStopped': copy.epicsResumeRefusedNotStopped(locale), 'github.unavailable': copy.epicsResumeRefusedGithub(locale), 'resume.didNotRestart': copy.epicsResumeRefusedNotRestarted(locale),
};
/** Why it was not resumed. */
export const resumeRefusal = (error: Error) => (error instanceof Refused ? (refusals[error.code ?? ''] ?? copy.epicsResumeFailed(locale, { reason: error.message })) : copy.epicsResumeStopped(locale));
