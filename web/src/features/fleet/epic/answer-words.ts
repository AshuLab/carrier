import * as copy from '../../../../../src/client/copy/copy.generated.ts';
import { blockedBy, type AnswerState, type Asked, type Side } from '../../../core/fleet/epics/answers.ts';
import type { Run } from '../../../core/fleet/epics/history.ts';
import type { ActiveEpic } from '../../../core/fleet/epics/rows.ts';
import { reasonWords } from '../epic-words.ts';
import { resumeRefusal } from './resume-words.ts';

// What an epic asks of the person. The same as `answerPiece` in `apple/Sources/CarrierCore/Epics/EpicAnswer.swift`.

const locale = navigator.language;
export type Option = { title: string; detail?: string; /** Of a disagreement, the side it takes. */ side?: Side };
export type Question = Asked & { title: string; subtitle: string; /** The agent's words, when they are not the title. */ words?: string; options: Option[]; /** Of a disagreement, the tools of the builder and of who reviewed. */ both: string[] };

const newest = (runs: Run[]) => runs.reduce<Run | undefined>((last, run) => (last === undefined || run.startedAt > last.startedAt ? run : last), undefined);

function disagreement({ needsHumanKind }: ActiveEpic, { reviewer, author, more }: NonNullable<ActiveEpic['positions']>, runs: Run[], asked: Omit<Asked, 'isDisagreement'>): Question {
  const isLead = reviewer.slot === 'lead';
  const builder = newest(runs.filter(({ stage }) => stage === 'ship' || stage === 'fix'));
  const other = newest(runs.filter((run) => (isLead ? run.stage === 'lead' : run.stage === 'review' && (run.reviewer ?? 'reviewer') === reviewer.slot)));
  return {
    ...asked,
    isDisagreement: true,
    title: copy.epicsAnswerDisagreeTitle(locale, { who: isLead ? 'lead' : 'other' }),
    subtitle: copy.epicsAnswerDisagreeLimit(locale, { limit: needsHumanKind === 'lead_limit' ? 'lead' : 'other' }),
    options: [
      { side: 'reviewer', title: copy.epicsAnswerGoWith(locale, { who: isLead ? 'lead' : reviewer.name ? 'named' : 'other', name: reviewer.name ?? '' }), detail: reviewer.blockers.length === 1 ? reviewer.blockers[0] : reviewer.blockers.map((one) => `• ${one}`).join('\n') },
      { side: 'author', title: copy.epicsAnswerSide(locale, { side: 'author' }), detail: author?.summary ?? copy.epicsAnswerNoSummary(locale) },
      { side: 'more', title: more === undefined ? copy.epicsAnswerSide(locale, { side: 'more' }) : copy.epicsAnswerMore(locale, { count: more }), detail: copy.epicsAnswerMoreDetail(locale) },
    ],
    both: [builder, other].flatMap((run) => run?.agent.harness ?? []),
  };
}

const MOST_TITLE = 120;
/** Undefined unless an agent waits for the person's words. `runs` in any order. */
export function questionOf(epic: ActiveEpic, runs: Run[] = []): Question | undefined {
  const { status, needsHumanKind: kind, positions, round, needsHumanOptions: options = [] } = epic;
  if (status !== 'needs_human') return undefined;
  const stage: Asked['stage'] = epic.preparing ?? (epic.lead ? 'lead' : (epic.stage ?? 'ship'));
  const asked = { stage, round, askedAt: newest(runs)?.startedAt ?? 0 };
  // with nothing to choose between, Resume is the way on
  if (kind === 'review_limit' || kind === 'lead_limit') return positions && positions.reviewer.blockers.length > 0 ? disagreement(epic, positions, runs, asked) : undefined;
  if (kind !== 'agent_needs_human' && kind !== 'triage_human') return undefined;
  const of = stage === 'triage' || stage === 'refine' ? 'triage' : stage === 'review' || stage === 'lead' ? stage : 'other';
  // a triage that left it to a person says why in its session
  const triage = newest(runs.filter((run) => run.stage === 'triage' || run.stage === 'refine'));
  const words = kind === 'triage_human' ? (triage?.result?.summary ?? copy.epicsAnswerTriageWords(locale)) : (reasonWords(epic) ?? '');
  const isTitle = options.length > 0 && words !== '' && words.length <= MOST_TITLE && words.includes('\n') === false;
  return {
    ...asked,
    isDisagreement: false,
    title: isTitle ? words : copy.epicsAnswerTitle(locale, { stage: of }),
    subtitle: options.length === 0 ? copy.epicsAnswerStopped(locale, { stage: stage === 'ship' ? 'other' : stage }) : copy.epicsAnswerAsks(locale, { stage: of }),
    words: isTitle ? undefined : words || undefined,
    options,
    both: [],
  };
}

/** Why it cannot be sent, or why it did not go. */
export function answerProblem(state: AnswerState): string | undefined {
  const blocked = blockedBy(state);
  if (blocked?.why === 'tooLong') return copy.epicsAnswerTooLong(locale, { count: blocked.over });
  if (blocked !== undefined) return blocked.why === 'badFile' ? copy.epicsAnswerBadFile(locale) : copy.epicsAnswerTooManyFiles(locale);
  return state.problem === 'notTaken' ? copy.epicsAnswerNotTaken(locale) : state.problem && resumeRefusal(state.problem);
}
