import * as copy from '../../core/copy/copy.generated.ts';
import type { ActiveEpic } from '../../core/fleet/epics/rows.ts';

/** What resuming a stopped epic does, to agree to before. */
export function resumeWords({ needsHumanKind, maxReviews }: Pick<ActiveEpic, 'needsHumanKind' | 'maxReviews'>, locale: string): string {
  const first =
    needsHumanKind === 'review_limit' ? copy.epicsResumeWordsReviewLimit(locale, { count: maxReviews })
    : needsHumanKind === 'agent_needs_human' ? copy.epicsResumeWordsAgentNeedsHuman(locale)
    : ['retries_exhausted', 'timeout', 'auth', 'workspace', 'pr_invalid'].includes(needsHumanKind ?? '') ? copy.epicsResumeWordsFixCause(locale)
    : copy.epicsResumeWordsOther(locale);
  const then = [copy.epicsResumeSheetLabel, copy.epicsResumeSheetStart, copy.epicsResumeSheetRounds, copy.epicsResumeSheetStops].map((words) => `• ${words(locale)}`);
  return [copy.epicsResumeQuestion(locale), first, then.join('\n')].join('\n\n');
}
