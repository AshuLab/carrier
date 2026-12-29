import type { EventsReply, TranscriptEvent } from '../../../../../src/client/connection/protocol.ts';
import { applyInside, applyTask, callOf, field, finish, stopCalls, subagentOf } from './calls.ts';
import { endNotices, handOverTools, quietTools, readingsOf } from './handed.ts';
import type { Call, FeedRow, Of, Row, Subagent, Thought, TurnSummary } from './rows.ts';

function summaryOf(end: Of<'turn_end'>, turnStart: number | undefined): TurnSummary | undefined {
  const usage = (end.usage ?? {}) as Record<string, unknown>;
  const count = (snake: string) => {
    const value = usage[snake] ?? usage[snake.replace(/_(\w)/g, (_, letter: string) => letter.toUpperCase())];
    return typeof value === 'number' && value > 0 ? value : undefined;
  };
  const counts = { input: count('input_tokens'), cacheRead: count('cache_read_input_tokens'), cacheWrite: count('cache_creation_input_tokens'), output: count('output_tokens'), context: count('context_tokens') };
  const counted = Object.values(counts).some((value) => value !== undefined);
  if (counted === false && (end.outcome === 'error' || (end.model === undefined && turnStart === undefined))) return undefined;
  return { ...counts, window: count('context_window'), model: end.model, ms: turnStart === undefined ? undefined : end.at - turnStart };
}

type Said = Pick<EventsReply, 'streaming'>['streaming']['text'];

/** The rows of a stretch of transcript. `waiting` are the approvals with no answer yet, `working` whether the agent still runs. */
export function feedRows(events: TranscriptEvent[], { streaming = '', waiting = [], working = true }: { streaming?: Said; waiting?: string[]; working?: boolean } = {}): FeedRow[] {
  const rows: FeedRow[] = [];
  const nested = new Set(events.flatMap((event) => (event.kind === 'task' && event.parentCallId !== undefined ? [event.callId] : [])));
  const launches = new Set(events.flatMap((event) => (event.kind === 'task' && nested.has(event.callId) === false ? [event.callId] : [])));
  const subagents = new Map<string, Subagent>();
  const running = new Map<string, Call>();
  const reaching = new Map<string, Row<'handedOver'>>();
  const approvals = new Map<string, Row<'approval'>>();
  const handedBack = new Set<string>();
  let held: Thought[] = []; // thoughts with no group yet
  let turnStart: number | undefined;
  let context: number | undefined;
  let answer: Row<'agent'> | undefined;
  const ends = new Map<number, Row<'agent'>>();

  const group = (id: string): Row<'tools'> => {
    const last = rows.at(-1);
    if (last?.row === 'tools') return last;
    const made: Row<'tools'> = { id: held[0]?.id ?? id, row: 'tools', calls: [], thoughts: held, subagents: [], since: turnStart, erred: false };
    held = [];
    rows.push(made);
    return made;
  };
  /** A row that ends the group before it. */
  const add = <Added extends FeedRow>(row: Added): Added => {
    if (held.length > 0) group('');
    rows.push(row);
    return row;
  };

  for (const event of events) {
    const id = `e${event.id}`;
    if ('parentCallId' in event && event.parentCallId !== undefined) {
      const launcher = subagents.get(event.parentCallId);
      if (launcher !== undefined) applyInside(launcher, event);
      continue;
    }
    switch (event.kind) {
      case 'task': {
        if (launches.has(event.callId) === false) break;
        let subagent = subagents.get(event.callId);
        if (subagent === undefined) {
          subagent = subagentOf(event);
          subagents.set(event.callId, subagent);
          group(id).subagents.push(subagent);
        }
        applyTask(subagent, event);
        break;
      }
      case 'reasoning': {
        const text = event.text.trim();
        if (text === '') break;
        const last = rows.at(-1);
        if (last?.row === 'tools') last.thoughts.push({ id, text, at: event.at, before: last.calls.length });
        else held.push({ id, text, at: event.at, before: 0 });
        break;
      }
      case 'user':
        add({ id, row: 'user', event });
        if (turnStart === undefined || event.steered !== true) turnStart = event.at;
        answer = undefined;
        break;
      case 'assistant':
        answer = add({ id, row: 'agent', text: event.text, writing: false });
        break;
      case 'tool_start': {
        const made = handOverTools[event.tool];
        if (launches.has(event.callId) || quietTools.has(event.tool)) break;
        if (made !== undefined) {
          const arg = event.arg ?? '';
          const reach = { made, agent: field('account', arg), model: field('model', arg), effort: field('effort', arg), project: field('project', arg) || undefined, task: field('task', arg), host: field('host', arg) || undefined };
          reaching.set(event.callId, add({ id, row: 'handedOver', status: 'running', ...reach }));
          break;
        }
        const call = callOf(event);
        running.set(event.callId, call);
        group(id).calls.push(call);
        break;
      }
      case 'tool_end': {
        if (launches.has(event.callId) || (quietTools.has(event.tool) && event.status !== 'err')) break;
        const reach = reaching.get(event.callId);
        if (reach !== undefined) {
          const output = (event.output ?? []).join('\n');
          reaching.delete(event.callId);
          const host = field('host', output); // only a session on another host answers with one, and naming this one is not another
          Object.assign(reach, event.status === 'err' ? { status: 'failed', problem: output } : { status: 'ok', host, serverId: host && field('serverId', output), to: field(reach.made === 'session' ? 'sessionId' : 'runId', output) });
          break;
        }
        let call = running.get(event.callId);
        if (call === undefined) group(id).calls.push((call = callOf(event))); // its start is before what is held
        running.delete(event.callId);
        finish(call, event);
        break;
      }
      case 'approval':
        approvals.set(event.approvalId, add({ id, row: 'approval', event, state: waiting.includes(event.approvalId) ? 'waiting' : 'gone' }));
        break;
      case 'approval_answered': {
        const row = approvals.get(event.approvalId);
        if (row !== undefined) Object.assign(row, { state: 'answered', choiceId: event.choiceId, answers: event.answers });
        break;
      }
      case 'turn_end': {
        if (held.length > 0) group('');
        stopCalls([...running.values()]);
        running.clear();
        for (const reach of reaching.values()) reach.status = 'stopped';
        reaching.clear();
        if (event.outcome === 'error') {
          const last = rows.findLast(({ row }) => row === 'tools' || row === 'user' || row === 'agent');
          if (last?.row === 'tools') last.erred = true;
        }
        if (event.forkable && answer !== undefined) ends.set(event.id, answer);
        answer = undefined;
        const last = rows.at(-1);
        if (event.outcome === 'ok' && last?.row === 'user' && last.event.text.trim() === '/clear') {
          add({ id, row: 'cleared', freed: context });
          context = undefined;
        } else if (last?.row !== 'compacted') {
          const summary = summaryOf(event, turnStart);
          if (summary !== undefined) add({ id, row: 'turnEnd', summary });
          context = summary?.context ?? context;
        }
        if (event.outcome === 'interrupted') add({ id: `${id}-stopped`, row: 'stopped' });
        turnStart = undefined;
        break;
      }
      case 'error':
        add({ id, row: 'error', event });
        break;
      case 'compact':
        add({ id, row: 'compacted', event });
        if (event.error === undefined) context = event.after;
        break;
      case 'notice':
        if (endNotices.has(event.code ?? '') && handedBack.has(event.session ?? '')) break; // the row that came back says it
        add({ id, row: 'notice', event });
        break;
      case 'page':
        add({ id, row: 'page', page: event.page, title: event.title || 'HTML' });
        break;
      case 'handback':
        handedBack.add(event.session);
        add({ id, row: 'handedBack', event });
        break;
    }
  }
  if (held.length > 0) group('');
  if (working === false) {
    for (const [end, row] of ends) row.forkAt = end;
    for (const subagent of subagents.values()) {
      if (subagent.status !== 'running') continue;
      Object.assign(subagent, { status: 'stopped', endedAt: Math.max(subagent.startedAt, events.at(-1)!.at) });
      stopCalls(subagent.calls);
    }
  }
  const readings = readingsOf(events);
  for (const row of rows) if (row.row === 'handedBack') row.reading = readings.get(row.event.id);
  if (streaming !== '') add({ id: 'streaming', row: 'agent', text: streaming, writing: true });
  return rows;
}
