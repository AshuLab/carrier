import type { EventsReply, SessionSummary, TranscriptEvent } from '../connection/protocol.ts';

// A transcript as the rows a chat shows, the same as the apps' (`apple/Sources/CarrierCore/Chat/ChatFeed.swift`). Rows say what happened, never words: those are the page's.

type Of<Kind extends TranscriptEvent['kind']> = Extract<TranscriptEvent, { kind: Kind }>;
type Ended = 'completed' | 'failed' | 'stopped';

export type ToolKind = 'read' | 'search' | 'edit' | 'shell' | 'mcp' | 'other';
export type Call = {
  id: string;
  tool: string;
  kind: ToolKind;
  arg: string;
  status: 'running' | 'ok' | 'failed' | 'stopped';
  startedAt: number;
  endedAt?: number;
  output: string[];
};
/** `before` is how many calls of the group came before it. */
export type Thought = { id: string; text: string; at: number; before: number };
export type Subagent = {
  id: string;
  taskId: string;
  type?: string;
  title: string;
  status: 'running' | Ended;
  /** What it does now: a tool by name when that is all the provider says. */
  step?: { tool: string } | { call: Call } | 'thinking' | 'answering';
  steps: number;
  calls: Call[];
  thoughts: Thought[];
  startedAt: number;
  endedAt?: number;
  /** What it returned, or why it failed. */
  report?: string;
};
export type TurnSummary = Partial<Record<'input' | 'cacheRead' | 'cacheWrite' | 'output' | 'context' | 'window', number>> & { model?: string; ms?: number };
type HandedOver = { made: 'session' | 'run'; agent?: string; model?: string; effort?: string; project?: string; task?: string; /** The session or the run, once it is made. */ to?: string; problem?: string; status: Call['status'] };
/** Whether the agent took what came back: it has not yet, waits for it, read it, never did, or the person sent it. */
export type Reading = 'pending' | 'waiting' | 'read' | 'unread' | 'sent';

export type FeedRow = { id: string } & (
  | { row: 'user'; event: Of<'user'> }
  | { row: 'agent'; text: string; writing: boolean; /** The end of its turn, when the session can be forked there. */ forkAt?: number }
  | { row: 'tools'; calls: Call[]; thoughts: Thought[]; subagents: Subagent[]; since?: number; erred: boolean }
  | { row: 'approval'; event: Of<'approval'>; /** `gone` ended with no answer. */ state: 'waiting' | 'answered' | 'gone'; choiceId?: string; answers?: Record<string, string> }
  | { row: 'turnEnd'; summary: TurnSummary }
  | { row: 'stopped' }
  | { row: 'error'; event: Of<'error'> }
  | { row: 'compacted'; event: Of<'compact'> }
  | { row: 'cleared'; freed?: number }
  | { row: 'notice'; event: Of<'notice'> }
  | ({ row: 'handedOver' } & HandedOver)
  | { row: 'handedBack'; event: Of<'handback'>; reading?: Reading }
);
type Row<Name extends FeedRow['row']> = Extract<FeedRow, { row: Name }>;

const kinds: Record<Exclude<ToolKind, 'mcp' | 'other'>, string[]> = {
  read: ['Read', 'read_file', 'view_file'],
  search: ['Grep', 'Glob', 'grep_search', 'find_by_name'],
  edit: ['Edit', 'MultiEdit', 'Write', 'NotebookEdit', 'apply_patch', 'edit_file', 'write_file', 'write_to_file', 'replace_file_content', 'multi_replace_file_content'],
  shell: ['Bash', 'shell', 'exec_command', 'command', 'run_command'],
};
const kindOfTool = new Map(Object.entries(kinds).flatMap(([kind, tools]) => tools.map((tool) => [tool, kind as ToolKind])));
export const toolKind = (tool: string): ToolKind => (/^mcp__.+?__./.test(tool) ? 'mcp' : (kindOfTool.get(tool) ?? 'other'));

const own = 'mcp__carrier-sessions__';
const waitTools = new Set([`${own}provider_run_wait`, `${own}session_wait`]);
/** Calls that only look at what was handed over: shown when they fail. */
const quietTools = new Set([...waitTools, `${own}provider_run_list`, `${own}provider_run_stop`]);
const handOverTools: Record<string, HandedOver['made']> = { [`${own}session_create`]: 'session', [`${own}provider_run_start`]: 'run' };
const endNotices = new Set(['createdFinished', 'createdFailed', 'runFinished', 'runFailed'].map((what) => `session.notice.${what}`));

/** One field of a JSON text that can be cut: what there is of it. */
function field(name: string, json: string): string | undefined {
  const raw = new RegExp(`"${name}"\\s*:\\s*"((?:[^"\\\\]|\\\\[^])*)`).exec(json)?.[1];
  if (raw === undefined) return undefined;
  try {
    return JSON.parse(`"${raw}"`) as string;
  } catch {
    return raw;
  }
}

const callOf = (event: Of<'tool_start' | 'tool_end'>): Call => ({ id: event.callId, tool: event.tool, kind: toolKind(event.tool), arg: event.arg ?? '', status: 'running', startedAt: event.at, output: [] });
function finish(call: Call, end: Of<'tool_start' | 'tool_end'>): void {
  const output = end.output ?? [];
  Object.assign(call, { status: end.status === 'err' ? 'failed' : 'ok', endedAt: end.at, output: output.slice(0, output.findLastIndex((line) => line !== '') + 1) });
}
const stopCalls = (calls: Call[]) => {
  for (const call of calls) if (call.status === 'running') call.status = 'stopped';
};

function applyTask(subagent: Subagent, event: Of<'task'>): void {
  subagent.type = event.agentType ?? subagent.type;
  subagent.steps = Math.max(subagent.steps, event.tools ?? 0);
  if (event.state === 'started') subagent.title = event.text || subagent.title;
  else if (event.state === 'progress') {
    if (subagent.calls.length === 0 && event.lastTool !== undefined) subagent.step = { tool: event.lastTool };
  } else {
    Object.assign(subagent, { status: event.state, endedAt: event.at, report: event.state === 'stopped' ? undefined : event.summary?.trim() || subagent.report });
    stopCalls(subagent.calls);
  }
}
function applyInside(subagent: Subagent, event: TranscriptEvent): void {
  if (event.kind === 'tool_start') {
    const call = callOf(event);
    subagent.calls.push(call);
    subagent.steps = Math.max(subagent.steps, subagent.calls.length);
    subagent.step = { call };
  } else if (event.kind === 'tool_end') {
    const call = subagent.calls.find(({ id }) => id === event.callId);
    if (call !== undefined) finish(call, event);
  } else if (event.kind === 'reasoning') {
    subagent.step = 'thinking';
    if (event.text.trim() !== '') subagent.thoughts.push({ id: `e${event.id}`, text: event.text.trim(), at: event.at, before: subagent.calls.length });
  } else if (event.kind === 'assistant') subagent.step = 'answering';
}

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
          subagent = { id: event.callId, taskId: event.taskId, title: '', status: 'running', steps: 0, calls: [], thoughts: [], startedAt: event.at };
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
          const reach = { made, agent: field('account', arg), model: field('model', arg), effort: field('effort', arg), project: field('project', arg) || undefined, task: field('task', arg) };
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
          Object.assign(reach, event.status === 'err' ? { status: 'failed', problem: output } : { status: 'ok', to: field(reach.made === 'session' ? 'sessionId' : 'runId', output) });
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
        if (event.forkable && answer !== undefined) answer.forkAt = event.id;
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
      case 'handback':
        handedBack.add(event.session);
        add({ id, row: 'handedBack', event });
        break;
    }
  }
  if (held.length > 0) group('');
  if (working === false) {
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

/** What became of each thing that came back, by the id of its event; one that asks for the person has none. */
function readingsOf(events: TranscriptEvent[]): Map<number, Reading> {
  type Back = Of<'handback'>;
  const readings = new Map<number, Reading>();
  const answering = new Map<string, Back>();
  const unread = new Map<string, Back>();
  let holding: { back: Back; calls: Set<string> }[] = [];
  let waits = new Set<string>();
  const say = (back: Back, reading: Reading) => void readings.set(back.id, reading);

  for (const event of events) {
    if ('parentCallId' in event && event.parentCallId !== undefined) continue;
    if (event.kind === 'tool_start' && waitTools.has(event.tool)) waits.add(event.callId);
    else if (event.kind === 'tool_end' && waits.delete(event.callId)) {
      for (const { back, calls } of holding) if (calls.delete(event.callId) && calls.size === 0) say(back, 'read');
      holding = holding.filter(({ calls }) => calls.size > 0);
    } else if (event.kind === 'turn_end') {
      waits = new Set();
      for (const { back } of holding) {
        answering.set(back.session, back);
        say(back, 'pending');
      }
      holding = [];
    } else if (event.kind === 'user' && event.from === undefined) {
      for (const [session, back] of unread) {
        if (event.text.trim().endsWith(`\n\n${back.answer.trim()}`) === false) continue;
        say(back, 'sent');
        unread.delete(session);
      }
    } else if (event.kind === 'handback' && event.outcome !== 'needs_you') {
      answering.set(event.session, event);
      say(event, 'pending');
    } else if (event.kind === 'wake' || (event.kind === 'notice' && endNotices.has(event.code ?? ''))) {
      const back = answering.get(event.session ?? '');
      if (back === undefined) continue;
      answering.delete(back.session);
      if (event.kind === 'wake') say(back, 'read');
      else if (event.waited === true && waits.size > 0) {
        holding.push({ back, calls: new Set(waits) });
        say(back, 'waiting');
      } else if (event.waited === true) say(back, 'read');
      else if (back.answer === '') readings.delete(back.id);
      else {
        unread.set(back.session, back);
        say(back, 'unread');
      }
    }
  }
  return readings;
}

/** The context the conversation takes, after the last turn that said it. */
export function contextUse(rows: FeedRow[]): { tokens: number; window?: number } | undefined {
  const windowBefore = (at: number) => rows.slice(0, at).findLast((row): row is Row<'turnEnd'> => row.row === 'turnEnd' && row.summary.window !== undefined)?.summary.window;
  for (const [at, row] of [...rows.entries()].reverse()) {
    if (row.row === 'cleared') return undefined;
    if (row.row === 'compacted' && row.event.error === undefined) return row.event.after === undefined ? undefined : { tokens: row.event.after, window: windowBefore(at) };
    if (row.row === 'turnEnd' && row.summary.context !== undefined) return { tokens: row.summary.context, window: row.summary.window };
  }
  return undefined;
}

export type EndedProcess = Of<'process'>;
/** The background commands that ended, the last one first. */
export function endedProcesses(events: TranscriptEvent[]): EndedProcess[] {
  const byTask = new Map(events.flatMap((event) => (event.kind === 'process' ? [[event.taskId, event] as const] : [])));
  return [...byTask.values()].sort((a, b) => b.id - a.id);
}

/** What the session handed to others and how each goes: the runs it started and the sessions it created. */
export function handedOut(sessionId: string, sessions: SessionSummary[]) {
  return {
    runs: sessions.find(({ id }) => id === sessionId)?.children ?? [],
    sessions: sessions.filter(({ createdBySessionId }) => createdBySessionId === sessionId).sort((a, b) => a.createdAt - b.createdAt),
  };
}

export type PreparationStep = Pick<Of<'step'>, 'step' | 'status' | 'action' | 'when' | 'detail' | 'code' | 'params'>;
export type Preparation = { id: number; kind: 'start' | 'fork' | 'restore'; /** The message it goes under; the top with none. */ after?: string; steps: PreparationStep[]; live: boolean; ms?: number };

const forkNotices = new Set(['forked', 'forkedWithoutFiles', 'forkedByHandoff', 'forkLeftOut'].map((what) => `session.notice.${what}`));

/** The last state of each step; `ended` turns one that never finished into a failure. */
function stepsOf(run: Of<'step'>[], ended: boolean): PreparationStep[] {
  const steps = new Map<string, PreparationStep>();
  for (const event of run) steps.set([event.step, event.when, event.action].join(':'), ended && event.status === 'running' ? { ...event, status: 'failed' } : event);
  return [...steps.values()];
}
/** How long the last try took. */
function attemptMs(run: Of<'step'>[]): number | undefined {
  const attempt = run.slice(run.slice(0, -1).findLastIndex(({ status }) => status === 'failed') + 1);
  return attempt.length > 1 ? attempt.at(-1)!.at - attempt[0]!.at : undefined;
}

/** The preparations of a session: the first one, and each time that its worktree was brought back. `complete` says that the events begin at the first one, `restoring` that the one that runs is of a session that had worked. */
export function preparations(events: TranscriptEvent[], { preparation, complete, restoring = false }: { preparation: SessionSummary['preparation']; complete: boolean; restoring?: boolean }): Preparation[] {
  const runs: Of<'step'>[][] = [];
  let answered = false;
  let awaitsAnswer = false;
  for (const event of events) {
    if (event.kind === 'step') {
      if (answered || runs.length === 0) runs.push([]);
      answered = false;
      if (event.step === 'message') awaitsAnswer = event.status === 'running';
      runs.at(-1)!.push(event);
    } else if ((event.kind === 'assistant' && event.parentCallId === undefined) || (event.kind === 'turn_end' && (event.outcome === 'error' && awaitsAnswer) === false)) {
      answered = true;
      awaitsAnswer = false;
    }
  }
  const fork = events.some((event) => event.kind === 'notice' && forkNotices.has(event.code ?? ''));
  const users = events.filter((event) => event.kind === 'user');
  return runs.flatMap((run, at): Preparation[] => {
    const live = preparation !== null && at === runs.length - 1 && answered === false;
    const first = run[0]!;
    const base = { id: first.id, live, ms: attemptMs(run) };
    const cut = complete === false && live === false; // the first one held can be a restore whose start is older
    if (at > 0 || (live && restoring) || (cut && run.every(({ step }) => step === 'worktree' || step === 'action'))) return [{ ...base, kind: 'restore', after: rowId(users.findLast(({ id }) => id < first.id) ?? users.at(-1)), steps: stepsOf(run, live === false) }];
    if (cut) return [];
    return [{ ...base, kind: fork ? 'fork' : 'start', after: fork ? undefined : rowId(users[0]), steps: stepsOf(run, live === false) }];
  });
}
const rowId = (event: { id: number } | undefined) => (event === undefined ? undefined : `e${event.id}`);

/** What the person sent, newest first, to walk with the arrow keys: no repeats in a row, nothing long and nothing with files. */
export const sentBefore = (events: TranscriptEvent[]): string[] =>
  events
    .flatMap((event) => (event.kind === 'user' && event.from === undefined && event.text.length <= 4000 && event.text.includes('Attached files:\n- /') === false ? [event.text] : []))
    .filter((text, at, all) => text !== all[at - 1])
    .slice(-50)
    .reverse();
