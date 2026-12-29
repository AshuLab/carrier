import type { ActiveEpic } from '../../../core/fleet/epics/rows.ts';
import { activeOf } from '../../../core/fleet/epics/rows.ts';
import * as copy from '../../../../../src/client/copy/copy.generated.ts';
import { agentRuns, attendedOf, changesOf, grouped, isAuthor, isReview, type Group, type Run } from '../../../core/fleet/epics/history.ts';
import { agentOf, failureOf, type TimelineAgent } from './timeline-agents.ts';
import { changesWords, nounOf, type TimelineInput, type TimelineStep } from './timeline.ts';

// One agent's whole session: Fleet's runs that are one conversation, with a cut where a review stands between two of the builder's. The same as `apple/Sources/CarrierCore/Epics/AgentSession.swift`.

const locale = navigator.language;

export type SessionRun = {
  /** Its execution. */
  id: string;
  /** "Review 1 · 2 changes": the review the builder answers with this run. */
  cut?: string;
  failure?: string;
  /** Before its work it shows what the review it answers left. */
  answers: boolean;
};
export type AgentSession = { title: string; agent: TimelineAgent; /** Oldest first. */ runs: SessionRun[]; /** Fleet stopped in the middle of the last one, which goes on once it starts. */ isCut: boolean };

/** The reviews between the builder's run before this one and this one. */
function cutBefore(run: Run, { history, detail }: TimelineInput, groups: Group[]): string | undefined {
  const at = history.indexOf(run);
  const before = isAuthor(run) ? history.slice(0, at).findLastIndex(isAuthor) : -1;
  if (before < 0) return undefined;
  const reviews = history.slice(before + 1, at).filter((one) => isReview(one) && one.setAside !== true);
  const outcomes = reviews.map(({ result }) => result?.outcome);
  const group = groups.find(({ runs }) => runs.includes(reviews.at(-1)!));
  if (group === undefined) return undefined;
  const suggestions = attendedOf(group, detail);
  const what = outcomes.includes('changes_requested') ? changesWords(changesOf(group, detail))
    : suggestions > 0 ? copy.epicsTimelineApprovedSuggestions(locale, { count: suggestions })
      : outcomes.includes('completed') ? copy.epicsTimelineApproved(locale) : undefined;
  return what && `${nounOf(group.kind)} · ${what}`;
}

/** Undefined for an agent Fleet does not know. */
export function agentSession(id: string, input: TimelineInput): AgentSession | undefined {
  const { history, isOff, row } = input;
  const found = agentRuns(id, history);
  const last = found?.runs.at(-1);
  const groups = grouped(history);
  const group = groups.find(({ runs }) => runs.includes(last!));
  if (found === undefined || last === undefined || group === undefined) return undefined;
  const agent = agentOf(last, group, input, { attempt: found.attempt, isAsking: false });
  const shown = new Set<number>();
  /** The first fix of a review shows it, unless a later review took its number: a restart counts from 1 again. */
  const answers = (run: Run): boolean => {
    const round = run.round ?? 0;
    if (run.stage !== 'fix' || shown.has(round) || history.slice(history.indexOf(run)).some((one) => one.stage === 'review' && one.round === run.round)) return false;
    shown.add(round);
    return true;
  };
  return {
    title: last.stage === 'review' ? `${agent.role} · ${nounOf(group.kind).toLowerCase()}` : agent.role,
    agent,
    runs: found.runs.map((run) => ({ id: run.executionId, cut: cutBefore(run, input, groups), failure: failureOf(run) ?? undefined, answers: answers(run) })),
    isCut: isOff === true && activeOf(row)?.status === 'running' && (last.status === 'running' || last.status === 'interrupted'),
  };
}

/** The agent of this session that the epic waits for: its page has the box too. A disagreement is answered in the timeline only. */
export function askerOf({ runs }: AgentSession, { needsHumanKind }: ActiveEpic, steps: TimelineStep[]): TimelineAgent | undefined {
  const asker = needsHumanKind === 'agent_needs_human' || needsHumanKind === 'triage_human' ? steps.find(({ state }) => state === 'stopped')?.agents[0] : undefined;
  return runs.some(({ id }) => id === asker?.id) ? asker : undefined;
}
