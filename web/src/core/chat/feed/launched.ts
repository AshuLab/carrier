import type { TranscriptEvent } from '../../../../../src/client/connection/protocol.ts';
import { applyInside, applyTask, field, stopCalls, subagentOf } from './calls.ts';
import { feedRows } from './feed.ts';
import type { FeedRow, Subagent } from './rows.ts';

// The subagents a conversation launched, and the ones those launched.

/** Every subagent by the call that launched it, with the call of the one that launched it when it was not the main agent. `working` is whether the session's agent runs. */
export function launchedSubagents(events: TranscriptEvent[], working: boolean): Map<string, { parent?: string; subagent: Subagent }> {
  const launched = new Map<string, { parent?: string; subagent: Subagent }>();
  for (const event of events) {
    const parent = 'parentCallId' in event ? event.parentCallId : undefined;
    if (event.kind === 'task') {
      const one = launched.get(event.callId) ?? { parent, subagent: subagentOf(event) };
      launched.set(event.callId, one);
      applyTask(one.subagent, event);
    } else if (parent !== undefined) {
      const launcher = launched.get(parent);
      if (launcher !== undefined) applyInside(launcher.subagent, event);
    }
  }
  if (working === false) for (const { subagent } of launched.values()) stopLost(subagent, events.at(-1)!.at);
  return launched;
}

/** One that never ended in a session that does not work was lost, at the time of the last event. */
function stopLost(subagent: Subagent, at: number): void {
  if (subagent.status !== 'running') return;
  Object.assign(subagent, { status: 'stopped', endedAt: Math.max(subagent.startedAt, at) });
  stopCalls(subagent.calls);
}

export type SubagentWork = { subagent: Subagent; /** What it was asked, as far as the host keeps it. */ brief?: string; rows: FeedRow[] };

/** What a screen of one subagent shows: its own work as the rows of a conversation. Undefined when no event names it. */
export function subagentWork(events: TranscriptEvent[], callId: string, working: boolean): SubagentWork | undefined {
  const launched = launchedSubagents(events, working);
  const subagent = launched.get(callId)?.subagent;
  if (subagent === undefined) return undefined;
  const isInside = (call: string | undefined): boolean => call !== undefined && (call === callId || isInside(launched.get(call)?.parent));
  const own = events.flatMap((event) => {
    if ('parentCallId' in event === false || isInside(event.parentCallId) === false) return [];
    return [event.parentCallId === callId ? { ...event, parentCallId: undefined } : event];
  });
  const launch = events.find((event) => event.kind === 'tool_start' && event.callId === callId);
  const brief = launch?.kind === 'tool_start' ? field('prompt', launch.arg ?? '')?.trim() : undefined;
  const rows = feedRows(own, { working: subagent.status === 'running' });
  if (subagent.status !== 'running') for (const row of rows) if (row.row === 'tools') stopCalls(row.calls);
  return { subagent, ...(brief && { brief }), rows };
}
