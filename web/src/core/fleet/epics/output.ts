import type { ExecEvent } from '../../../../../src/client/connection/protocol.ts';
import { toolKind } from '../../chat/feed/calls.ts';
import type { Call } from '../../chat/feed/rows.ts';
import type { EpicDetail } from './history.ts';

// What the agent of an epic did, as the rows its output shows, the same as the Mac's (`apple/Sources/CarrierCore/Epics/Lanes.swift` and `Dictation/TranscriptFlow.swift`).

export type EpicCall = Call & { /** Fleet's own line for what came back. */ summary?: string; diff?: ExecEvent['diff'] };
export type Counts = Record<'calls' | 'edits' | 'added' | 'removed' | 'tests' | 'errors', number>;
/** A subagent, which builds a slice when its description names one. */
export type Lane = {
  agentId: string;
  title?: string;
  slice?: EpicDetail['slices'][number];
  lane?: number;
  status: 'running' | 'finished' | 'failed';
  startedAt?: number;
  endedAt?: number;
  /** How many times it was called again. */
  resumes: number;
  /** What it does now, when that is all the agent says. */
  step?: string;
  counts: Counts;
  rows: OutputRow[];
};
export type OutputRow = { id: number } & (
  | { row: 'say' | 'note' | 'error'; text: string }
  | { row: 'skill'; call: EpicCall }
  | { row: 'tools'; calls: EpicCall[] }
  | { row: 'lane'; lane: Lane }
);

const testWord = /^(test|tests|--test|vitest|jest|pytest|mocha|rspec|phpunit|test:.*)$/;
const runsTests = (command: string) => command.split(/[\s;&|()]+/).some((word) => testWord.test(word));

/** The calls by their id, each with its end once it came; an event with no id is a call of its own. */
function callsOf(events: ExecEvent[]): Map<ExecEvent, EpicCall> {
  const known = new Map<string, EpicCall>();
  const first = new Map<ExecEvent, EpicCall>();
  for (const event of events) {
    if (event.kind !== 'tool_start' && event.kind !== 'tool_end') continue;
    const id = event.callId ?? `event ${event.id}`;
    let call = known.get(id);
    if (call === undefined) {
      call = { id, tool: '', kind: 'other', arg: '', status: 'running', startedAt: event.at, output: [] };
      known.set(id, call);
      first.set(event, call);
    }
    call.tool = event.tool ?? call.tool;
    call.kind = toolKind(call.tool);
    call.arg = event.arg ?? call.arg;
    if (event.kind === 'tool_end') {
      Object.assign(call, { status: event.status === 'err' ? 'failed' : 'ok', endedAt: event.durationMs === undefined ? event.at : call.startedAt + event.durationMs, output: event.output ?? [], summary: event.summary, diff: event.diff });
    }
  }
  return first;
}

export function countsOf(events: ExecEvent[]): Counts {
  const calls = [...callsOf(events).values()];
  const lines = calls.flatMap(({ diff }) => diff ?? []);
  return {
    calls: calls.length,
    edits: calls.filter(({ kind }) => kind === 'edit').length,
    added: lines.filter(({ sign }) => sign === '+').length,
    removed: lines.filter(({ sign }) => sign === '-').length,
    tests: calls.filter(({ kind, arg }) => kind === 'shell' && runsTests(arg)).length,
    errors: events.filter(({ kind }) => kind === 'error').length + calls.filter(({ status }) => status === 'failed').length,
  };
}

/** The rows of one agent; `lanes` are put where each began. */
function rowsOf(events: ExecEvent[], running: boolean, lanes: { at: number; lane: Lane }[] = []): OutputRow[] {
  const rows: OutputRow[] = [];
  const calls = callsOf(events);
  const later = lanes.toSorted((one, other) => one.at - other.at);
  /** The agent went on with something else, so what had not ended will not. */
  const movedOn = () => {
    const last = rows.at(-1);
    if (last?.row === 'tools') for (const call of last.calls) if (call.status === 'running') call.status = 'stopped';
  };
  for (const event of events) {
    while (later[0] !== undefined && later[0].at < event.id) rows.push({ id: later[0].at, row: 'lane', lane: later.shift()!.lane });
    if (event.kind === 'say' || event.kind === 'error' || event.kind === 'note') {
      if (event.kind !== 'note') movedOn();
      rows.push({ id: event.id, row: event.kind, text: event.text ?? '' });
      continue;
    }
    const call = calls.get(event);
    if (call === undefined) continue;
    if (running === false && call.status === 'running') call.status = 'stopped';
    const last = rows.at(-1);
    if (call.tool === 'Skill') rows.push({ id: event.id, row: 'skill', call });
    else if (last?.row === 'tools') last.calls.push(call);
    else rows.push({ id: event.id, row: 'tools', calls: [call] });
  }
  return [...rows, ...later.map(({ at, lane }): OutputRow => ({ id: at, row: 'lane', lane }))];
}

const numberIn = (text: string | undefined, before: RegExp) => {
  const found = before.exec(text ?? '')?.[1];
  return found === undefined ? undefined : Number(found);
};

function laneOf(agentId: string, events: ExecEvent[], slices: EpicDetail['slices'], isWorking: boolean): Lane {
  const turns = events.filter(({ kind, tool, status }) => kind === 'task' && (status !== undefined || tool === undefined));
  const start = turns.find(({ status }) => status === undefined);
  const end = turns.at(-1)?.status === undefined ? undefined : turns.at(-1);
  const status = end === undefined ? (isWorking ? 'running' : 'failed') : end.status === 'ok' ? 'finished' : 'failed';
  const number = numberIn(start?.text, /slice #(\d+)/i);
  const steps = events.slice(events.findLastIndex((event) => event === turns.findLast((turn) => turn.status === undefined)) + 1);
  return {
    agentId,
    title: start?.text,
    slice: slices.find((slice) => slice.number === number),
    lane: events.map(({ arg }) => numberIn(arg, /--lane-(\d+)/i)).find((found) => found !== undefined),
    status,
    startedAt: start?.at,
    endedAt: end?.at,
    resumes: Math.max(0, turns.filter((turn) => turn.status === undefined).length - 1),
    step: status === 'running' ? steps.findLast(({ kind, tool }) => kind === 'task' && tool !== undefined && tool !== '')?.tool : undefined,
    counts: countsOf(events),
    rows: rowsOf(events, status === 'running'),
  };
}

/** The output of an execution: what its agent said and did, with each subagent where it began. The call that launched one is not shown twice. */
export function outputRows(events: ExecEvent[], { slices = [], running }: { slices?: EpicDetail['slices']; running: boolean }): OutputRow[] {
  const byAgent = Map.groupBy(events.filter(({ agentId }) => agentId !== undefined), ({ agentId }) => agentId!);
  const lanes = [...byAgent].map(([agentId, mine]) => ({ at: mine[0]!.id, lane: laneOf(agentId, mine, slices, running) }));
  const launches = new Set(events.filter(({ kind, agentId, status }) => kind === 'task' && agentId !== undefined && status === undefined).map(({ callId }) => callId));
  const own = events.filter(({ agentId, callId }) => agentId === undefined && (callId === undefined || launches.has(callId) === false));
  return rowsOf(own, running, lanes);
}
