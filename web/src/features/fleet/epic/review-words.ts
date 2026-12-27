import * as copy from '../../../core/copy/copy.generated.ts';
import type { RoundBlocker, RoundView } from '../../../core/fleet/epics/rounds.ts';
import type { EpicRow } from '../../../core/fleet/epics/rows.ts';
import { durationWords } from '../../chat/figures.ts';
import { agentName } from '../home-words.ts';

const locale = navigator.language;
export type ReviewStep = { state: 'done' | 'current' | 'waiting' | 'stopped'; title: string; detail: string; holds?: 'findings' | 'commits' };

export const markWords = (mark: RoundBlocker['mark']): string =>
  typeof mark === 'object' ? copy.epicsMarkSince(locale, { round: mark.since }) : { new: copy.epicsMarkNew(locale), carried: copy.epicsMarkCarriedOver(locale), fixed: copy.epicsMarkFixed(locale) }[mark];

/** Where a round is, as a tag. */
export function roundTag({ state, blockers }: RoundView): { words: string; tone: 'success' | 'warning' | 'secondary' } {
  switch (state) {
    case 'reviewing': return { words: copy.epicsChipReviewing(locale), tone: 'success' };
    case 'approved': return { words: copy.epicsChipApproved(locale), tone: 'success' };
    case 'limitReached': return { words: copy.epicsChipStillOpen(locale), tone: 'warning' };
    case 'fixing': return { words: copy.epicsChipFixingNow(locale), tone: 'success' };
    case 'allFixed': return { words: copy.epicsChipAllFixed(locale), tone: 'success' };
    case 'carriedOver': return { words: copy.epicsChipCarriedOver(locale, { count: blockers.filter(({ mark }) => mark === 'carried').length }), tone: 'warning' };
    case 'changesRequested': return { words: copy.epicsChipChangesRequested(locale), tone: 'secondary' };
  }
}

function verdictStep({ state, number }: RoundView, reviewer: string): ReviewStep {
  switch (state) {
    case 'reviewing': return { state: 'waiting', title: copy.epicsReviewVerdict(locale), detail: copy.epicsReviewAfterReview(locale) };
    case 'approved': return { state: 'done', title: copy.epicsReviewApproved(locale), detail: copy.epicsStateReady(locale) };
    case 'limitReached': return { state: 'stopped', title: copy.epicsReviewLimit(locale), detail: copy.epicsReviewLimitDetail(locale) };
    case 'allFixed': case 'carriedOver': return { state: 'done', title: copy.epicsReviewReReviewed(locale), detail: copy.epicsReviewInRound(locale, { round: number + 1 }) };
    default: return { state: 'waiting', title: copy.epicsReviewReReview(locale), detail: copy.epicsReviewChecksAgain(locale, { who: reviewer }) };
  }
}

/** The review, the fix when there is something to fix, and the verdict. */
export function reviewSteps(view: RoundView, row: EpicRow): ReviewStep[] {
  const agents = row.state === 'running' || row.state === 'needsYou' ? row.epic.agents : null;
  const { round, fix } = view;
  const author = agents ? agentName(agents.author.harness) : copy.epicsReviewTheAuthor(locale);
  const reviewedBy = round?.reviewer ?? agents?.reviewer;
  const reviewer = reviewedBy ? agentName(reviewedBy.harness) : copy.epicsReviewTheReviewer(locale);
  if (round === undefined) {
    return [
      { state: 'current', title: copy.epicsReviewIsReviewing(locale, { who: reviewer }), detail: copy.epicsReviewRound(locale, { round: view.number }) },
      { state: 'waiting', title: copy.sessionPlaceFix(locale), detail: copy.epicsReviewIfBlockers(locale) }, verdictStep(view, reviewer),
    ];
  }
  const open = round.blockers.filter(({ mark }) => mark !== 'fixed').length;
  const found = round.verdict === 'approved' ? copy.epicsNoBlockers(locale) : copy.epicsBlockers(locale, { count: open });
  const count = round.commits.length;
  const fixes: Record<NonNullable<RoundView['fix']>, ReviewStep> = {
    current: { state: 'current', title: copy.epicsReviewIsFixing(locale, { who: author }), detail: copy.epicsChipFixingNow(locale) },
    waiting: { state: 'waiting', title: copy.sessionPlaceFix(locale), detail: copy.epicsReviewWaitingAuthor(locale) },
    done: { state: 'done', title: count === 0 ? copy.epicsReviewPushedFix(locale, { who: author }) : copy.epicsReviewPushedCommits(locale, { count, who: author }), detail: round.fixMs === null ? '' : durationWords(round.fixMs), holds: 'commits' },
  };
  return [
    { state: 'done', title: copy.epicsReviewReviewed(locale, { who: reviewer }), detail: [found, round.reviewMs !== null && durationWords(round.reviewMs)].filter(Boolean).join(' · '), holds: 'findings' },
    ...(fix ? [fixes[fix]] : []), verdictStep(view, reviewer),
  ];
}
