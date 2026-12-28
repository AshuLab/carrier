import { toolKind } from '../../../core/chat/feed/calls.ts';
import type { ToolKind } from '../../../core/chat/feed/rows.ts';
import * as copy from '../../../../../src/client/copy/copy.generated.ts';
import { attendedOf, changesOf, grouped, isReview, reviewOf, standing, type Group, type Run } from '../../../core/fleet/epics/history.ts';
import { identityOf } from '../../../core/fleet/epics/identity.ts';
import { activeOf, isResting, type Snapshot } from '../../../core/fleet/epics/rows.ts';
import { spanWords } from '../../span-words.ts';
import { goesOnWords } from '../time-words.ts';
import { ciWords } from './execution-words.ts';
import { changesWords, type TimelineInput } from './timeline.ts';

// Who worked in a step, what each says and its verdict. The same as `apple/Sources/CarrierCore/Epics/EpicTimelineAgents.swift`.

const locale = navigator.language;

export type Mark = { text: string; tone: 'success' | 'warning' | 'destructive' | 'secondary' };
export type TimelineAgent = {
  /** Its execution. */
  id: string;
  role: string;
  harness: string;
  /** Its account; undefined on the tool's default one. */
  account?: string;
  model?: string;
  effort?: string;
  /** The bot it acted as on GitHub. */
  bot?: string;
  says?: string;
  mark?: Mark;
  /** How long it ran, once it ended. */
  time?: string;
  isWorking: boolean;
  /** What it did last; no kind for words that are not a call. */
  action?: { kind?: ToolKind; tool?: string; text: string; ms: number };
  attempt?: string;
};

const lowered = (words: string) => words.charAt(0).toLowerCase() + words.slice(1);
/** "sonnet 5.6": the name with no maker, date or dashes between its numbers. */
export function modelWords(model: string): string {
  if (model.startsWith('claude-') === false) return model;
  const [name, ...parts] = model.slice('claude-'.length).split('-').filter((part) => /^\d{8}$/.test(part) === false);
  const numbers = parts.filter((part) => /^\d+$/.test(part));
  return numbers.length === parts.length ? [name, numbers.join('.')].filter(Boolean).join(' ') : model.slice('claude-'.length);
}

export const failureOf = ({ failure }: Run) => failure && (failure.detail || failure.kind);

function roleOf({ stage, reviewer }: Run): string {
  if (stage === 'triage' || stage === 'refine') return copy.epicsTimelineNoun(locale, { kind: 'triage' });
  if (stage === 'lead') return copy.epicsTimelineLeadReviewer(locale);
  if (stage !== 'review') return copy.sessionRoleShip(locale);
  if (reviewer == null || reviewer === 'reviewer') return copy.sessionRoleReview(locale);
  return reviewer.replaceAll(/[-_]/g, ' ').replaceAll(/(^|\s)\S/g, (letter) => letter.toUpperCase());
}

function sentence({ stage, reviewer }: Run, group: Group, { row, detail, history }: TimelineInput): string {
  switch (stage) {
    case 'triage': return copy.epicsTimelineDeciding(locale);
    case 'refine': return copy.epicsTimelineSettling(locale);
    case 'lead': return copy.epicsTimelineLookingWhole(locale);
    case 'fix': {
      const attended = attendedOf(group, detail);
      return attended > 0 ? copy.epicsTimelineAttending(locale, { count: attended }) : copy.epicsTimelineFixing(locale, { count: changesOf(group, detail) });
    }
    case 'review': {
      const number = reviewOf(group.kind) ?? 1;
      if (number <= 1) return copy.epicsTimelineLooking(locale);
      const before = grouped(history).findLast(({ kind }) => kind === `review ${number - 1}`) ?? { kind: `review ${number - 1}` as const, runs: [] };
      return copy.epicsTimelineCheckingFixes(locale, { count: changesOf(before, detail, reviewer ?? 'reviewer') });
    }
    default: {
      const slices = activeOf(row)?.slices;
      return slices && slices.total > 0 ? copy.epicsTimelineBuildingSlices(locale, slices) : copy.epicsTimelineMaking(locale);
    }
  }
}

function markOf(run: Run, group: Group, input: TimelineInput, isAsking: boolean): Mark | undefined {
  const { stage, status, failure, result, setAside, reviewer } = run;
  if (failure !== null || (result === null && status !== 'finished' && status !== 'running')) return { text: copy.epicsTimelineFailed(locale), tone: 'destructive' };
  // a review set aside, or run again later in the step, has no verdict to show
  if (isReview(run) && result?.outcome !== 'needs_human' && (setAside || (stage === 'review' && standing(group).includes(run) === false))) return undefined;
  // a triage that leaves it to a person completes: it waits all the same
  switch (isAsking && activeOf(input.row)?.needsHumanKind === 'triage_human' ? 'needs_human' : result?.outcome) {
    case 'needs_human': return isAsking && input.isAnswered !== true ? { text: copy.epicsTimelineWaitingForYou(locale), tone: 'warning' } : { text: copy.epicsTimelineAsked(locale), tone: 'secondary' };
    case 'changes_requested': return { text: changesWords(changesOf(group, input.detail, reviewer ?? undefined)), tone: 'warning' };
    case 'completed': return isReview(run) ? { text: copy.epicsTimelineApproved(locale), tone: 'success' } : result?.verification ? { text: ciWords[result.verification.ci], tone: 'success' } : undefined;
    default: return undefined;
  }
}

/** The run that ran out did not fail: it says so, or when it goes on. */
function quotaMark({ row, isOff, times }: TimelineInput): Mark | undefined {
  const epic = activeOf(row);
  if (epic === undefined || (isOff && isResting(epic))) return undefined;
  const goesOn = goesOnWords(epic, times);
  return goesOn === undefined ? { text: copy.sidebarNoQuota(locale).toLowerCase(), tone: 'warning' } : { text: lowered(goesOn), tone: 'secondary' };
}

function actionOf({ kind: event, text, at }: NonNullable<Snapshot['sessions'][number]['last']>, now: number): TimelineAgent['action'] {
  const ms = Math.max(0, now - at);
  if (event !== 'tool_start' && event !== 'tool_end') return { text, ms };
  const [tool = '', ...rest] = text.split(' ');
  const kind = toolKind(tool);
  return kind === 'other' ? { text, ms } : { kind, tool, text: rest.join(' '), ms };
}

/** One agent, in the words of its step. `attempt` counts from 1. */
export function agentOf(run: Run, group: Group, input: TimelineInput, { attempt, isAsking }: { attempt: number; isAsking: boolean }): TimelineAgent {
  const { row, live = [], config, isOff, hasBox, times: { now } } = input;
  const { executionId: id, agent, status, result, failure, startedAt, finishedAt } = run;
  const epic = activeOf(row);
  // one that Fleet left marked as running in an epic that is stopped does not work
  const runs = status === 'running' && epic?.status === 'running';
  const base = {
    id, role: roleOf(run), harness: agent.harness, account: agent.provider || undefined, model: agent.model || undefined, ...identityOf(run, config), isWorking: runs && isOff !== true,
    attempt: attempt > 1 ? copy.epicsTimelineAttempt(locale, { kind: attempt === 2 ? 'second' : attempt === 3 ? 'third' : 'other' }) : undefined,
  };
  if (base.isWorking) {
    const last = live.find(({ executionId }) => executionId === id)?.last;
    return { ...base, says: sentence(run, group, input), action: last ? actionOf(last, now) : undefined };
  }
  if (runs) return { ...base, says: copy.fleetOffGoesOn(locale), mark: { text: copy.fleetOffCut(locale), tone: 'secondary' } };
  // the box right under it says the question
  const isSaidBelow = isAsking && hasBox;
  const says = result === null ? failureOf(run) : result.outcome === 'needs_human' && isSaidBelow !== true ? (result.reason ?? result.summary) : result.summary;
  const isOutOfQuota = epic?.needsHumanKind === 'usage_limit' && (isAsking || failure?.kind === 'usage_limit');
  return { ...base, says: says ?? undefined, mark: isOutOfQuota ? quotaMark(input) : markOf(run, group, input, isAsking), time: finishedAt === null ? undefined : spanWords(finishedAt - startedAt) };
}

export function agentsOf(group: Group, input: TimelineInput, isStopped: boolean): TimelineAgent[] {
  const lost = new Map<string, number>();
  const made = group.runs.map((run, at) => {
    const slot = `${run.stage} ${run.reviewer ?? ''}`;
    const before = lost.get(slot) ?? 0;
    if (run.status !== 'running' && run.status !== 'finished') lost.set(slot, before + 1);
    return agentOf(run, group, input, { attempt: before + 1, isAsking: isStopped && at === group.runs.length - 1 });
  });
  return [...made.filter(({ isWorking }) => isWorking), ...made.filter(({ isWorking }) => isWorking === false).reverse()];
}
