import * as copy from '../../../../../src/client/copy/copy.generated.ts';
import type { Answer } from '../../../core/fleet/epics/answers.ts';
import { attendedOf, changesOf, currentKind, grouped, isReview, outcomesOf, reviewOf, standing, worked, type EpicDetail, type Group, type Run, type StepKind } from '../../../core/fleet/epics/history.ts';
import { activeOf, isResting, type Attention, type DoneEpic, type EpicRow, type FinishedEpic, type Snapshot } from '../../../core/fleet/epics/rows.ts';
import type { FleetConfig } from '../../../core/settings/roles.ts';
import { spanWords } from '../../span-words.ts';
import { agoWords, queuePlaceWords, type Times } from '../time-words.ts';
import { agentsOf, type TimelineAgent } from './timeline-agents.ts';

// An epic from its first step to its last, in words. The same as `apple/Sources/CarrierCore/Epics/EpicTimeline.swift`; its tests are ported too.

const locale = navigator.language;

export type TimelineInput = {
  row: EpicRow;
  /** Oldest first. */
  history: Run[];
  detail?: EpicDetail;
  live?: Snapshot['sessions'];
  slots?: Snapshot['slots'];
  config?: FleetConfig;
  answers?: Answer[];
  /** The box to answer is there. */
  hasBox?: boolean;
  /** The accounts to choose from are there. */
  hasChoice?: boolean;
  /** The stop has its answer, and Fleet does not say yet that the epic runs again. */
  isAnswered?: boolean;
  note?: string;
  isOff?: boolean;
  /** Fleet stops when its agents finish: no step after this one is promised. */
  isStopping?: boolean;
  times: Times;
};
export type StepState = 'done' | 'current' | 'toCome' | 'ready' | 'cancelled' | 'queued' | /** On its quota, and goes on by itself. */ 'waiting' | /** It worked when Fleet was stopped. */ 'halfway' | 'stopped';
export type TimelineAnswer = Pick<Answer, 'at' | 'text' | 'option' | 'files'> & { /** The side it took, in words. */ side?: string; /** The execution of the agent that asked. */ above?: string };
export type TimelineStep = {
  kind: StepKind;
  state: StepState;
  attention?: Attention;
  title: string;
  /** Beside the title of the current one. */
  detail?: string;
  /** What a done one left, what has to happen to reach one to come, or what is said of a queued or ready one. */
  line?: string;
  time?: string;
  /** Why the epic did not restart yet on an answer that is saved. */
  note?: string;
  /** The ones working first, then the newest. */
  agents: TimelineAgent[];
  answers: TimelineAnswer[];
};
export type StepRow = { agent: TimelineAgent } | { answer: TimelineAnswer };

/** The agents with the answers between them: each above the agent that asked. */
export function rowsOf({ agents, answers }: TimelineStep): StepRow[] {
  const newest = answers.toReversed();
  const known = new Set(agents.map(({ id }) => id));
  return [
    ...agents.flatMap((agent): StepRow[] => [...newest.filter(({ above }) => above === agent.id).map((answer) => ({ answer })), { agent }]),
    ...newest.filter(({ above }) => above === undefined || known.has(above) === false).map((answer) => ({ answer })),
  ];
}

export function nounOf(kind: StepKind): string {
  const number = reviewOf(kind);
  if (number !== undefined) return copy.epicsTimelineReview(locale, { number });
  return copy.epicsTimelineNoun(locale, { kind: kind === 'cancelled' ? 'other' : (kind as Exclude<StepKind, 'cancelled' | `review ${number}`>) });
}
const step = (kind: StepKind, state: StepState, more: Partial<TimelineStep>): TimelineStep => ({ kind, state, title: nounOf(kind), agents: [], answers: [], ...more });
const isFixing = ({ runs }: Group) => runs.some(({ status, stage }) => status === 'running' && stage === 'fix');
const hasLead = ({ row, detail }: TimelineInput) => (detail?.lead ?? null) !== null || activeOf(row)?.lead === true;
export const changesWords = (count: number) => (count > 0 ? copy.epicsTimelineChanges(locale, { count }) : copy.epicsTimelineChangesAsked(locale));

function currentStep(group: Group, input: TimelineInput): TimelineStep {
  const { isAnswered, isOff, note, times: { now } } = input;
  const epic = activeOf(input.row)!;
  const rests = isResting(epic);
  const isStopped = epic.status === 'needs_human' && rests === false && isAnswered !== true;
  const isHalted = isStopped || isOff || rests;
  const number = reviewOf(group.kind);
  const count = number === undefined ? undefined : { number, max: Math.max(epic.maxReviews, number) };
  const verb = group.kind === 'triage' || group.kind === 'refine' || group.kind === 'build' ? group.kind : number === undefined ? undefined : isFixing(group) || epic.stage === 'fix' ? 'fix' : 'other';
  const noun = count === undefined ? nounOf(group.kind) : copy.epicsTimelineReviewTitleOf(locale, count);
  const ends = isStopped || rests ? undefined : now;
  // one that Fleet has just entered has no session yet: its time is the stage's
  const ms = isOff && isStopped === false ? undefined : group.runs.length > 0 ? worked(group.runs, ends) : ends && Math.max(0, now - epic.stageSince);
  return step(group.kind, isStopped ? 'stopped' : isOff ? 'halfway' : rests ? 'waiting' : 'current', {
    attention: input.row.state === 'needsYou' ? input.row.attention : undefined,
    title: isHalted || verb === undefined ? noun : copy.epicsTimelineVerb(locale, { kind: verb }),
    detail: [isHalted || count === undefined ? undefined : copy.epicsTimelineReviewOf(locale, count), ms === undefined ? undefined : spanWords(ms)].filter(Boolean).join(' · ') || undefined,
    note,
    agents: agentsOf(group, input, epic.status === 'needs_human'),
  });
}

function reviewLine(group: Group, detail: EpicDetail | undefined): string | undefined {
  const outcomes = outcomesOf(group);
  const count = changesOf(group, detail);
  if (group.kind !== 'final' && group.runs.some(({ stage, result }) => stage === 'fix' && result?.outcome === 'completed')) {
    if (outcomes.includes('changes_requested') && count > 0) return copy.epicsTimelineChangesFixed(locale, { count });
    const attended = attendedOf(group, detail);
    if (attended > 0) return copy.epicsTimelineApprovedSuggestions(locale, { count: attended });
  }
  if (outcomes.includes('changes_requested')) return changesWords(count);
  return outcomes.includes('completed') ? copy.epicsTimelineApproved(locale) : undefined;
}

function doneLine(group: Group, next: StepKind | undefined, detail: EpicDetail | undefined): string | undefined {
  if (group.kind === 'build') return detail && detail.slices.length > 0 ? copy.epicsTimelineSlices(locale, { count: detail.slices.length }) : undefined;
  if (group.kind === 'triage') return next === 'refine' ? copy.epicsTimelineShaping(locale) : next === 'build' ? copy.epicsTimelineContained(locale) : undefined;
  return group.runs.some(isReview) ? reviewLine(group, detail) : undefined;
}

/** A review to come has no number yet, unless it is the one after a fix. */
type Coming = StepKind | 'review';
function comingStep(kind: Coming): TimelineStep {
  if (kind === 'review') return step('review 0', 'toCome', { title: copy.epicsTimelineNoun(locale, { kind }), line: copy.epicsTimelineReviewerLooks(locale) });
  const line = reviewOf(kind) !== undefined ? copy.epicsTimelineReviewerLooks(locale) : kind === 'final' ? copy.epicsTimelineLeadLooks(locale) : kind === 'ready' ? copy.epicsTimelineYouTest(locale) : undefined;
  return step(kind, 'toCome', { line });
}

function afterReview(number: number, max: number, reviewers: number, lead: boolean): string {
  const several = reviewers > 1;
  const next = { number: number + 1, max };
  const changes = number >= max ? copy.epicsTimelineThenLimit(locale) : several ? copy.epicsTimelineThenAnyChanges(locale, next) : copy.epicsTimelineThenChanges(locale, next);
  return `${copy.epicsTimelineThenApproved(locale, { kind: lead ? (several ? 'finalAll' : 'other') : several ? 'readyAll' : 'readyOne' })} ${changes}`;
}

/** The steps after this one when nothing stops it, and what has to happen to reach the first. */
function nextOf(group: Group, input: TimelineInput): { kinds: Coming[]; then: string } {
  const epic = activeOf(input.row)!;
  const lead = hasLead(input);
  const end: Coming[] = [...(lead ? (['final'] as const) : []), 'ready'];
  const number = reviewOf(group.kind);
  if (group.kind === 'triage') return { kinds: ['build', 'review', ...end], then: copy.epicsTimelineThenTriaged(locale) };
  if (group.kind === 'refine') return { kinds: ['build', 'review', ...end], then: copy.epicsTimelineThenRefined(locale) };
  if (group.kind === 'build') {
    const total = epic.slices?.total ?? 0;
    return { kinds: ['review', ...end], then: total > 1 ? copy.epicsTimelineThenSlices(locale, { count: total }) : copy.epicsTimelineThenBuilt(locale) };
  }
  if (number === undefined) return { kinds: ['ready'], then: copy.epicsTimelineThenLead(locale) };
  if (isFixing(group) || epic.stage === 'fix') {
    const isAsked = standing(group).some(({ result }) => result?.outcome === 'changes_requested');
    if (isAsked && number < epic.maxReviews) return { kinds: [`review ${number + 1}`, ...end], then: copy.epicsTimelineThenFixed(locale) };
    return { kinds: end, then: lead ? copy.epicsTimelineThenFinal(locale) : copy.epicsTimelineThenReady(locale) };
  }
  const reviewers = new Set(group.runs.filter(({ stage }) => stage === 'review').map(({ reviewer }) => reviewer ?? ''));
  return { kinds: end, then: afterReview(number, epic.maxReviews, reviewers.size, lead) };
}

function stepsToCome(group: Group, input: TimelineInput): TimelineStep[] {
  const { hasBox, hasChoice, isAnswered, isOff, isStopping } = input;
  const epic = activeOf(input.row)!;
  const isStopped = epic.status === 'needs_human' && isResting(epic) === false && hasChoice !== true && isAnswered !== true;
  const next = nextOf(group, input);
  let { then } = next;
  if (isStopped) {
    const isDisputed = epic.needsHumanKind === 'review_limit' || epic.needsHumanKind === 'lead_limit';
    const stage = isDisputed ? 'decision' : group.kind === 'triage' || group.kind === 'refine' ? 'triage' : group.kind === 'build' ? 'build' : 'other';
    then = hasBox ? copy.epicsAnswerThen(locale, { stage }) : copy.epicsTimelineThenResume(locale);
  }
  // a stopped one with no box keeps its sentence: its notice already says that Fleet is stopping
  if (isStopping && (isStopped === false || hasBox)) then = isStopped ? copy.fleetStoppingAnswer(locale) : copy.fleetStoppingStep(locale);
  if (isOff && isStopped) then = copy.fleetOffNeedsYou(locale);
  return next.kinds.map((kind, at) => ({ ...comingStep(kind), ...(at === 0 && { line: then }) }));
}

function queuedSteps(place: number, { slots, isStopping }: TimelineInput): TimelineStep[] {
  const line = isStopping ? copy.fleetStoppingRoom(locale) : slots && (slots.busy < slots.total ? copy.epicsTimelineQueuedRoom : copy.epicsTimelineQueuedFull)(locale, slots);
  // whether it has a lead is not known until it starts
  return [step('queued', 'queued', { detail: queuePlaceWords(place), line }), ...(['build', 'review', 'ready'] as const).map(comingStep)];
}

function readySteps(done: DoneEpic, before: TimelineStep[], { detail, history, times }: TimelineInput): TimelineStep[] {
  const slices = detail?.slices.length ?? 0;
  const reviews = before.filter(({ kind }) => reviewOf(kind) !== undefined).length;
  const checks = detail?.pr?.checks;
  const ms = worked(history);
  const parts = [
    slices > 0 && copy.epicsTimelineSlices(locale, { count: slices }),
    reviews > 0 && copy.epicsTimelineReviews(locale, { count: reviews }),
    checks && checks.failing === 0 && checks.pending === 0 && copy.sessionCiPassed(locale),
    ms !== undefined && copy.epicsTimelineIn(locale, { duration: spanWords(ms) }),
  ].filter(Boolean);
  const left = done.unansweredObservations?.count ?? detail?.unansweredObservations?.count ?? 0;
  const line = [parts.length > 0 && `${parts.join(', ')}.`, left > 0 && copy.epicsTimelineUnanswered(locale, { count: left })].filter(Boolean).join(' ');
  return [
    step('ready', 'ready', { detail: done.finishedAt == null ? undefined : agoWords(done.finishedAt, times), line: line || undefined }),
    { ...comingStep('merged'), line: copy.epicsTimelineThenMerged(locale) },
  ];
}

function lastStep(epic: FinishedEpic, { history, times }: TimelineInput): TimelineStep {
  const time = agoWords(epic.finishedAt, times);
  if (epic.status !== 'merged') return step('cancelled', 'cancelled', { line: epic.cancelReason || undefined, time });
  const ms = worked(history);
  return step('merged', 'done', { line: ms === undefined ? undefined : copy.epicsTimelineWork(locale, { duration: spanWords(ms) }), time });
}

const sides = { author: 'author', reviewer: 'reviewer', more: 'more' } as const;
/** Puts an answer in the step of the last session that had started when it was given; with no sessions, in the one of its stage. */
function place(answer: Answer, steps: TimelineStep[], groups: Group[], history: Run[]): void {
  const asked = history.findLast(({ startedAt }) => startedAt <= answer.at);
  const byStage: Partial<Record<Answer['stage'], StepKind>> = { triage: 'triage', refine: 'refine', lead: 'final', review: `review ${answer.round ?? 1}`, fix: `review ${answer.round ?? 1}` };
  const of = asked === undefined ? -1 : groups.findIndex(({ runs }) => runs.includes(asked));
  const at = of >= 0 ? of : groups.findLastIndex(({ kind }) => kind === (byStage[answer.stage] ?? 'build'));
  // `more` with words or files may be a decision with no side picked: no choice is claimed then
  const isWritten = answer.text !== null || answer.files.length > 0;
  const side = answer.side && (answer.side === 'more' && isWritten ? 'other' : (sides[answer.side] ?? 'other'));
  steps[at]?.answers.push({ at: answer.at, text: answer.text, option: answer.option, files: answer.files, side: side ? copy.epicsAnswerSide(locale, { side }) : undefined, above: asked?.executionId });
}

/** The steps, the oldest first. */
export function timeline(input: TimelineInput): TimelineStep[] {
  const { row, history, detail, answers = [] } = input;
  if (row.state === 'waiting') return queuedSteps(row.place, input);
  const groups = grouped(history);
  const epic = activeOf(row);
  if (epic !== undefined) {
    const kind = currentKind(epic, groups);
    const last = groups.at(-1)?.kind;
    if (last !== kind && (last !== 'final' || epic.stage !== 'fix')) groups.push({ kind, runs: [] });
  }
  const steps = groups.map((group, at): TimelineStep => {
    if (epic !== undefined && at === groups.length - 1) return currentStep(group, input);
    const ms = worked(group.runs);
    return step(group.kind, 'done', { line: doneLine(group, groups[at + 1]?.kind, detail), time: ms === undefined ? undefined : spanWords(ms), agents: agentsOf(group, input, false) });
  });
  for (const answer of answers) place(answer, steps, groups, history);
  if (epic !== undefined) return [...steps, ...stepsToCome(groups.at(-1)!, input)];
  if (row.state === 'ready') return [...steps, ...readySteps(row.epic, steps, input)];
  return row.state === 'done' || row.state === 'cancelled' ? [...steps, lastStep(row.epic, input)] : steps;
}
