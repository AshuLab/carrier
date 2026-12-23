import { chmodSync, mkdirSync, mkdtempSync, readFileSync, rmSync, writeFileSync } from 'node:fs';
import { execFileSync } from 'node:child_process';
import { tmpdir } from 'node:os';
import { join } from 'node:path';
import { afterEach, beforeEach, expect, test, vi } from 'vitest';
import { FakeClock } from '../orchestration/fake.ts';
import { FakeGit, fakeProjects } from './fake.ts';
import { codexChatRunner, realCodexDeps, type CodexChatDeps, type CodexTransport } from './codex.ts';
import { openSessionsDatabase } from './db.ts';
import { endGroup } from './group.ts';
import { ChatRefused, type ChatConversation, type ChatEvent } from './runner.ts';
import { createSessions } from './sessions.ts';

// The adapter replayed against the spike's recording of a real conversation (docs/research/chat-spike/): only the
// transport, the lines of `codex app-server`, is faked. The recording plays what the real Codex said each time the
// adapter writes what the recording shows it wrote; a write that is not in the recording is collected in `unexpected`.

type Line = Record<string, any>;

const recording = readFileSync(join(import.meta.dirname, '../../docs/research/chat-spike/codex-conversation.fixture.jsonl'), 'utf8')
  .trimEnd()
  .split('\n')
  .map((line) => JSON.parse(line) as Line);
const processes = recording.reduce<Line[][]>((all, line) => (line.host === 'recording' ? [...all, [line]] : (all.at(-1)!.push(line), all)), []);
const [main, resumed, cancelled] = processes as [Line[], Line[], Line[]];
const textsOf = (lines: Line[]) => lines.filter((line) => line.host === 'turnStarted').map((line) => line.text as string);
const mainTexts = textsOf(main);
const threadId = main.find((line) => line.host === 'threadId')!.id as string;
const recordedOut = (lines: Line[], method: string) => lines.find((line) => line.dir === 'out' && line.method === method)!;

function replay(lines: Line[]) {
  let cursor = 0;
  const ids = new Map<number, number>(); // the recording's request id -> the adapter's
  const seen = { written: [] as Line[], unexpected: [] as string[] };
  /** What the server answers to a request the recording has no line for, by method: the result it gives. */
  const answers: Record<string, (params: any) => unknown> = { 'thread/read': () => ({ thread: { agentNickname: null } }) };
  let listener: (line: string) => void = () => {};
  let exited: () => void = () => {};
  const play = (message: Line) => listener(JSON.stringify(message));
  /** Plays what the server said until the recording shows the adapter writing again. */
  const advance = () => {
    while (cursor < lines.length && lines[cursor]!.dir !== 'out') {
      const line = lines[cursor++]!;
      if (line.dir !== 'in') continue;
      const { dir: _dir, emittedAtMs: _at, ...message } = line;
      play(message.method === undefined && message.id !== undefined ? { ...message, id: ids.get(message.id) ?? message.id } : message);
    }
  };
  const transport: CodexTransport & { play: typeof play; raw: (line: string) => void; exit: () => void } = {
    pid: undefined,
    play,
    raw: (line) => listener(line),
    exit: () => exited(),
    onLine: (l) => void (listener = l),
    onExit: (l) => void (exited = l),
    write(text) {
      const message = JSON.parse(text) as Line;
      seen.written.push(message);
      const next = lines[cursor];
      if (message.method === undefined && next?.dir === 'out' && next.method === undefined) {
        if (JSON.stringify(next.result) === JSON.stringify(message.result)) cursor++;
        else seen.unexpected.push(`answer ${text}`);
      } else if (message.method === 'initialized') {
        cursor++;
      } else if (message.method !== undefined && next?.dir === 'out' && next.method === message.method && (message.method !== 'turn/start' || next.params.input[0].text === message.params.input[0].text)) {
        cursor++;
        ids.set(next.id, message.id);
      } else if (message.method === 'model/list') {
        // The lists were recorded in a process of their own.
        const asked = recordedOut(recording, 'model/list');
        const answer = recording.find((line) => line.dir === 'in' && line.id === asked.id && line.result?.data)!;
        play({ id: message.id, result: answer.result });
        return;
      } else if (message.method === 'skills/list') {
        // the skills of the folder, as app-server lists them (a disabled one is not offered)
        play({ id: message.id, result: { data: [{ cwd: '/work', errors: [], skills: [
          { name: 'pdf', description: 'Read and write PDFs in full', shortDescription: 'PDFs', path: '/skills/pdf/SKILL.md', scope: 'user', enabled: true, pluginId: null },
          { name: 'old', description: 'Gone', path: '/skills/old/SKILL.md', scope: 'user', enabled: false, pluginId: null },
        ] }] } });
        return;
      } else if (message.method === 'config/read') {
        // the person's config, with no instructions of their own unless a test gives them
        play({ id: message.id, result: answers['config/read']?.(message.params) ?? { config: { developer_instructions: null } } });
        return;
      } else if (message.method === 'thread/resume' && message.params.threadId === 'unknown') {
        play({ id: message.id, error: { code: -32600, message: 'no rollout found' } });
        return;
      } else if (message.method !== undefined && answers[message.method] !== undefined) {
        play({ id: message.id, result: answers[message.method]!(message.params) });
        return;
      } else {
        seen.unexpected.push(text);
        return;
      }
      advance();
    },
  };
  advance();
  return { transport, seen, answers };
}

const deps = (transport: CodexTransport, over: Partial<CodexChatDeps> = {}): CodexChatDeps => ({ resolve: (command) => command ?? '/bin/codex', loggedIn: async () => true, spawn: () => transport, mcpWaitMs: 0, ...over });
const mcp = { serverName: 'carrier-sessions', url: 'http://127.0.0.1:1/mcp', token: 'secret-token' };
const openWith = async (lines: Line[], args: { resume?: string; options?: Record<string, string>; mcp?: typeof mcp & { tools?: string[] }; instructions?: string; child?: boolean } = {}) => {
  const { transport, seen, answers } = replay(lines);
  const conversation = await codexChatRunner(deps(transport)).open({ folder: '/work', env: { A: 'b' }, ...args });
  const events: ChatEvent[] = [];
  conversation.onEvent((event) => events.push(event));
  return { conversation, events, seen, transport, answers };
};
/** Sends a message and resolves with the events of that turn. */
async function turn(conversation: ChatConversation, events: ChatEvent[], text: string) {
  const from = events.length;
  conversation.send(text);
  await vi.waitFor(() => expect(events.slice(from).some((e) => e.kind === 'turn_end')).toBe(true));
  return events.slice(from);
}
/** The recording as a fork's: the same server, the thread it gives made by `thread/fork`. */
const forked = main.map((line) => (line.dir === 'out' && line.method === 'thread/start' ? { ...line, method: 'thread/fork' } : line));
const fork = { nativeId: 'source-thread', turnId: 'turn-a' };

test('a fork is thread/fork of the source through the turn, in the folder, with what thread/start takes; the first message goes on the new thread with no resume', async () => {
  const every = { ...mcp, tools: ['agents'] };
  const { transport, seen } = replay(forked);
  const conversation = await codexChatRunner(deps(transport)).open({ folder: '/work', env: {}, fork, mcp: every, instructions: 'BE BRIEF', options: { model: 'gpt-5.6-luna' } });
  const events: ChatEvent[] = [];
  conversation.onEvent((event) => events.push(event));
  const started = (await openWith(main, { mcp: every, instructions: 'BE BRIEF', options: { model: 'gpt-5.6-luna' } })).seen.written.find((m) => m.method === 'thread/start')!;
  expect(seen.written.find((m) => m.method === 'thread/fork')!.params).toEqual({ threadId: 'source-thread', lastTurnId: 'turn-a', ...started.params });
  expect(started.params).toMatchObject({ cwd: '/work', developerInstructions: 'BE BRIEF', config: { 'mcp_servers.carrier-sessions': { http_headers: { Authorization: 'Bearer secret-token' } } } });
  expect(conversation.nativeId).toBe(threadId); // the new thread's, as the reply names it

  expect((await turn(conversation, events, mainTexts[0]!)).at(-1)).toMatchObject({ kind: 'turn_end', outcome: 'ok' });
  expect(seen.written.find((m) => m.method === 'turn/start')!.params.threadId).toBe(threadId);
  expect(seen.written.map((m) => m.method)).not.toContain('thread/resume');
  expect(seen.written.map((m) => m.method)).not.toContain('thread/start');
  expect(seen.unexpected).toEqual([]);
});

/** A server that answers `thread/fork` with that error, or ends at it. */
const refusing = (error: { code: number; message: string } | undefined) => {
  const { transport } = replay(main);
  const write = transport.write;
  transport.write = (line) => {
    const message = JSON.parse(line) as Line;
    if (message.method !== 'thread/fork') write(line);
    else if (error === undefined) transport.exit();
    else transport.play({ id: message.id, error });
  };
  return codexChatRunner(deps(transport)).open({ folder: '/work', env: {}, fork });
};

test.each([
  ['a thread that is gone', 'no rollout found for thread id source-thread'],
])('thread/fork refusing %s is the code the host falls back to handoff on', async (_, message) => {
  await expect(refusing({ code: -32600, message })).rejects.toMatchObject({ code: 'agent.forkFailed', params: { agent: 'Codex' } });
});

test('a server that fails or ends at thread/fork is a failed start, not a fork it cannot make', async () => {
  await expect(refusing({ code: -32603, message: 'internal error' })).rejects.toMatchObject({ code: 'agent.startFailed' });
  await expect(refusing(undefined)).rejects.toMatchObject({ code: 'agent.startFailed' });
});

test('a reasoning item of the recording is a reasoning event before the answer; one with nothing in it yields none', async () => {
  // the recording kept the reasoning items empty: the summary (else the content) is put into them here
  const reasoning = (patch: Line) => main.map((line) => (line.method === 'item/completed' && line.params.item.type === 'reasoning' ? { ...line, params: { ...line.params, item: { ...line.params.item, ...patch } } } : line));
  const shown = await openWith(reasoning({ summary: ['First thought', '', 'Second thought'], content: ['raw'] }), { options: { model: 'gpt-5.6-luna' } });
  await turn(shown.conversation, shown.events, mainTexts[0]!);
  const first = await turn(shown.conversation, shown.events, mainTexts[1]!); // the first turn of the recording has no reasoning item
  expect(first.filter((e) => e.kind === 'reasoning')).toEqual([{ kind: 'reasoning', text: 'First thought\n\nSecond thought' }]);
  expect(first.map((e) => e.kind).indexOf('reasoning')).toBeLessThan(first.map((e) => e.kind).indexOf('assistant'));

  const raw = await openWith(reasoning({ content: ['raw thought'] }), { options: { model: 'gpt-5.6-luna' } });
  await turn(raw.conversation, raw.events, mainTexts[0]!);
  expect((await turn(raw.conversation, raw.events, mainTexts[1]!)).filter((e) => e.kind === 'reasoning')).toEqual([{ kind: 'reasoning', text: 'raw thought' }]);

  const none = await openWith(main, { options: { model: 'gpt-5.6-luna' } });
  await turn(none.conversation, none.events, mainTexts[0]!);
  await turn(none.conversation, none.events, mainTexts[1]!);
  expect(none.events.some((e) => e.kind === 'reasoning')).toBe(false); // the recorded items are empty
});

/** Answers every approval as the person would: with the choice in `choice.id`. */
const answering = (conversation: ChatConversation, choice = { id: 'accept' }) => {
  conversation.onEvent((e) => e.kind === 'approval' && queueMicrotask(() => conversation.answer(e.approvalId, choice.id)));
  return choice;
};
const texts = (events: ChatEvent[]) => events.filter((e) => e.kind === 'assistant').map((e) => (e as { text: string }).text);

test('a decline is honoured and the next message goes on; an approval that is not pending cannot be answered', async () => {
  const { conversation, events, seen } = await openWith(main);
  const choice = answering(conversation);
  for (const text of mainTexts.slice(0, 3)) await turn(conversation, events, text);
  choice.id = 'decline';
  const declined = await turn(conversation, events, mainTexts[3]!);
  expect(declined.filter((e) => e.kind === 'tool_end')).toMatchObject([{ status: 'err' }]);
  expect(texts(declined)).toContain('REFUSED');
  expect(declined.at(-1)).toMatchObject({ kind: 'turn_end', outcome: 'ok' });
  expect(() => conversation.answer('9', 'accept')).toThrow(ChatRefused);
  expect(seen.unexpected).toEqual([]);
});

test('options are listed, change from the next turn, an interrupt ends the turn as interrupted and the session takes the next message', async () => {
  const { conversation, events, seen } = await openWith(main);
  const choice = answering(conversation);
  for (const text of mainTexts.slice(0, 4)) {
    if (text === mainTexts[3]) choice.id = 'decline';
    await turn(conversation, events, text);
  }
  const byId = (id: string) => conversation.options.find((o) => o.id === id)!;
  expect(byId('approvalPolicy')).toMatchObject({ current: 'untrusted', values: [{ id: 'untrusted' }, { id: 'on-request' }, { id: 'never' }] });
  expect(byId('sandbox')).toMatchObject({ current: 'workspace-write', values: [{ id: 'read-only' }, { id: 'workspace-write' }] });
  expect(byId('model').values.map((v) => v.id)).toEqual(['gpt-5.6-terra', 'gpt-5.6-luna']);
  expect(byId('model').current).toBe('gpt-5.6-luna');
  expect(byId('effort').values.map((v) => v.id)).toEqual(['low', 'medium', 'high', 'xhigh', 'max']);

  await conversation.setOption('model', 'gpt-5.6-terra');
  await conversation.setOption('approvalPolicy', 'on-request');
  await conversation.setOption('sandbox', 'read-only');
  await expect(conversation.setOption('model', 'gpt-5')).rejects.toThrow(ChatRefused);
  await expect(conversation.setOption('speed', 'fast')).rejects.toThrow(ChatRefused);
  expect(seen.written.filter((m) => m.method === 'turn/start')).toHaveLength(4); // nothing was sent yet
  expect(events.filter((e) => e.kind === 'option')).toEqual([
    { kind: 'option', id: 'model', value: 'gpt-5.6-terra' },
    { kind: 'option', id: 'approvalPolicy', value: 'on-request' },
    { kind: 'option', id: 'sandbox', value: 'read-only' },
  ]);

  await turn(conversation, events, mainTexts[4]!);
  expect(seen.written.filter((m) => m.method === 'turn/start').at(-1)!.params).toMatchObject({ model: 'gpt-5.6-terra', approvalPolicy: 'on-request', sandboxPolicy: { type: 'readOnly' } });
  await conversation.setOption('model', 'gpt-5.6-luna');
  const from = events.length;
  conversation.send(mainTexts[5]!);
  await vi.waitFor(() => expect(events.slice(from).some((e) => e.kind === 'delta')).toBe(true)); // the turn is running
  expect(seen.written.filter((m) => m.method === 'turn/start').at(-1)!.params).toMatchObject({ model: 'gpt-5.6-luna' });
  await conversation.interrupt(); // resolves once the turn has ended
  expect(events.at(-1)).toMatchObject({ kind: 'turn_end', outcome: 'interrupted' });
  expect(events.slice(from).some((e) => e.kind === 'error')).toBe(false);
  expect(seen.written.find((m) => m.method === 'turn/interrupt')!.params).toEqual(recordedOut(main, 'turn/interrupt').params);

  expect(texts(await turn(conversation, events, mainTexts[6]!))).toEqual(['AFTER-INTERRUPT-OK']);
  expect(seen.unexpected).toEqual([]);
});

test('a model that does not list the current reasoning effort brings its own default', async () => {
  const { conversation, events } = await openWith(main);
  await conversation.setOption('model', 'gpt-5.6-terra');
  await conversation.setOption('effort', 'ultra');
  events.length = 0;
  await conversation.setOption('model', 'gpt-5.6-luna');
  expect(events).toEqual([
    { kind: 'option', id: 'model', value: 'gpt-5.6-luna' },
    { kind: 'option', id: 'effort', value: 'medium' },
  ]);
  expect(conversation.options.find((o) => o.id === 'effort')).toMatchObject({ current: 'medium' });
});

test('a turn ends with the size of the model\'s window that the token updates carry, and the next one starts without it', async () => {
  const { events, transport } = await openWith(main);
  const update = (window?: number) => ({ method: 'thread/tokenUsage/updated', params: { tokenUsage: { last: { inputTokens: 1_000 }, ...(window !== undefined && { modelContextWindow: window }) } } });
  transport.play(update(258_400));
  transport.play({ method: 'turn/completed', params: { turn: { status: 'completed' } } });
  expect(events.at(-1)).toMatchObject({ kind: 'turn_end', outcome: 'ok', usage: { contextTokens: 1_000, contextWindow: 258_400 } });
  // a window that is not a positive number is not one
  transport.play(update(0));
  transport.play({ method: 'turn/completed', params: { turn: { status: 'completed' } } });
  expect(events.at(-1)).not.toHaveProperty('usage.contextWindow');
});

test('the notifications of another thread (a subagent) neither end the turn nor add to it; the thread\'s own, and ones with no threadId, do', async () => {
  const { events, transport } = await openWith(main);
  const from = events.length;
  const child = 'child-thread';
  transport.play({ method: 'turn/started', params: { threadId: child, turn: { id: 'child-turn' } } });
  transport.play({ method: 'item/agentMessage/delta', params: { threadId: child, turnId: 'child-turn', itemId: 'i', delta: 'child text' } });
  transport.play({ method: 'item/completed', params: { threadId: child, turnId: 'child-turn', item: { type: 'agentMessage', id: 'i', text: 'child answer' } } });
  transport.play({ method: 'thread/tokenUsage/updated', params: { threadId: child, turnId: 'child-turn', tokenUsage: { last: { inputTokens: 5 } } } });
  transport.play({ method: 'error', params: { threadId: child, turnId: 'child-turn', willRetry: false, error: { message: 'boom' } } });
  transport.play({ method: 'turn/completed', params: { threadId: child, turn: { id: 'child-turn', status: 'completed' } } });
  expect(events.slice(from)).toEqual([]);
  // the main thread's own go through
  transport.play({ method: 'item/agentMessage/delta', params: { threadId, turnId: 't', itemId: 'm', delta: 'main text' } });
  transport.play({ method: 'turn/completed', params: { threadId, turn: { id: 't', status: 'completed' } } });
  expect(events.slice(from)).toMatchObject([{ kind: 'delta', text: 'main text' }, { kind: 'turn_end', outcome: 'ok', usage: {} }]);
});

// Subagents and background terminals, as Codex 0.175.0 sends them (recorded by hand from a real run: a `subAgentActivity` item for a spawn, the child's own thread
// beside the main one, `thread/backgroundTerminals/list` after a turn that left a command running).
const child = 'child-thread';
const call = 'call-spawn';
const spawned = (kind = 'started', over: Line = {}) => ({ method: 'item/started', params: { threadId, item: { type: 'subAgentActivity', id: call, kind, agentThreadId: child, agentPath: '/root/list_directory', ...over } } });
const said = (events: ChatEvent[], from: number) => events.slice(from);

test('a subagent: the spawn is a call that returns and a task that runs; its thread\'s items carry the call, and its turn ends the task with what it last said', async () => {
  const { events, transport } = await openWith(main);
  const from = events.length;
  transport.play(spawned());
  transport.play(spawned()); // the same activity comes again as `item/completed`
  expect(said(events, from)).toEqual([
    { kind: 'tool_start', callId: call, tool: 'Agent', arg: '{"description":"list directory"}' },
    { kind: 'tool_end', callId: call, tool: 'Agent', status: 'ok' },
    { kind: 'task', callId: call, taskId: child, state: 'started', text: 'list directory', background: true },
    { kind: 'background', tasks: [{ id: child, kind: 'subagent', description: 'list directory', agentWork: true }] },
  ]);
  const mark = events.length;
  transport.play({ method: 'turn/started', params: { threadId: child, turn: { id: 'child-turn' } } });
  transport.play({ method: 'item/started', params: { threadId: child, item: { type: 'commandExecution', id: 'c1', command: 'ls', status: 'inProgress', processId: null } } });
  transport.play({ method: 'item/agentMessage/delta', params: { threadId: child, itemId: 'm', delta: 'not shown' } });
  transport.play({ method: 'item/completed', params: { threadId: child, item: { type: 'commandExecution', id: 'c1', command: 'ls', status: 'completed', exitCode: 0, aggregatedOutput: 'a\nb' } } });
  transport.play({ method: 'item/completed', params: { threadId: child, item: { type: 'agentMessage', id: 'm', text: 'two files' } } });
  transport.play({ method: 'thread/tokenUsage/updated', params: { threadId: child, tokenUsage: { last: { totalTokens: 50, inputTokens: 40 } } } });
  transport.play({ method: 'turn/completed', params: { threadId: child, turn: { id: 'child-turn', status: 'completed' } } });
  expect(said(events, mark)).toMatchObject([
    { kind: 'tool_start', callId: 'c1', tool: 'command', arg: 'ls', parentCallId: call },
    { kind: 'task', callId: call, taskId: child, state: 'progress', lastTool: 'command', tools: 1 },
    { kind: 'tool_end', callId: 'c1', status: 'ok', output: ['a', 'b'], parentCallId: call },
    { kind: 'assistant', text: 'two files', parentCallId: call },
    { kind: 'task', callId: call, taskId: child, state: 'completed', tools: 1, tokens: 50, summary: 'two files' },
    { kind: 'background', tasks: [] },
  ]);
  // a late `completed` of the same child says nothing more
  const after = events.length;
  transport.play({ method: 'item/started', params: { threadId, item: { type: 'subAgentActivity', id: 'subagent-completed-x', kind: 'completed', agentThreadId: child, agentPath: '/root/list_directory' } } });
  expect(said(events, after)).toEqual([]);
});

test('a subagent\'s turn ending does not end the main turn, and its tokens are not the main turn\'s', async () => {
  const { events, transport } = await openWith(main);
  transport.play(spawned());
  transport.play({ method: 'thread/tokenUsage/updated', params: { threadId: child, tokenUsage: { last: { totalTokens: 50, inputTokens: 40 } } } });
  transport.play({ method: 'turn/completed', params: { threadId: child, turn: { id: 'child-turn', status: 'completed' } } });
  expect(events.some((e) => e.kind === 'turn_end')).toBe(false);
  transport.play({ method: 'turn/completed', params: { threadId, turn: { id: 't', status: 'completed' } } });
  expect(events.at(-1)).toMatchObject({ kind: 'turn_end', usage: {} });
  expect(events.at(-1)).not.toHaveProperty('usage.inputTokens');
});

test('what a thread says before the call that spawned it is held and told once the spawn names it; a thread that no spawn names says nothing', async () => {
  const { events, transport } = await openWith(main);
  const from = events.length;
  transport.play({ method: 'item/completed', params: { threadId: child, item: { type: 'agentMessage', id: 'm', text: 'early words' } } });
  transport.play({ method: 'item/completed', params: { threadId: 'stranger', item: { type: 'agentMessage', id: 'x', text: 'not ours' } } });
  expect(said(events, from)).toEqual([]);
  transport.play(spawned());
  expect(said(events, from).map((e) => e.kind)).toEqual(['tool_start', 'tool_end', 'task', 'assistant', 'background']);
  expect(said(events, from).find((e) => e.kind === 'assistant')).toMatchObject({ text: 'early words', parentCallId: call });
});

test('a subagent that a collab call names (older servers) is a subagent too, with its prompt as the brief, and `agentsStates` ends it', async () => {
  const { events, transport } = await openWith(main);
  const from = events.length;
  const collab = (type: 'item/started' | 'item/completed', tool: string, over: Line = {}) => ({ method: type, params: { threadId, item: { type: 'collabAgentToolCall', id: 'spawn-1', tool, status: type === 'item/started' ? 'inProgress' : 'completed', senderThreadId: threadId, receiverThreadIds: [], prompt: 'Read the logs\nand summarise', agentsStates: {}, ...over } } });
  transport.play(collab('item/started', 'spawnAgent'));
  transport.play(collab('item/completed', 'spawnAgent', { receiverThreadIds: [child], agentsStates: { [child]: { status: 'running' } } }));
  expect(said(events, from)).toMatchObject([
    { kind: 'tool_start', callId: 'spawn-1', tool: 'Agent', arg: '{"prompt":"Read the logs\\nand summarise"}' },
    { kind: 'task', callId: 'spawn-1', taskId: child, state: 'started', text: 'Read the logs' },
    { kind: 'tool_end', callId: 'spawn-1', tool: 'Agent', status: 'ok' },
    { kind: 'background', tasks: [{ id: child, agentWork: true }] },
  ]);
  const mark = events.length;
  transport.play(collab('item/completed', 'wait', { id: 'wait-1', agentsStates: { [child]: { status: 'errored', message: 'it broke' } } }));
  expect(said(events, mark)).toMatchObject([{ kind: 'tool_end', callId: 'wait-1', tool: 'wait' }, { kind: 'task', taskId: child, state: 'failed', summary: 'it broke' }, { kind: 'background', tasks: [] }]);
});

test('a subagent that takes a new turn after it ended runs again', async () => {
  const { events, transport } = await openWith(main);
  transport.play(spawned());
  transport.play({ method: 'turn/completed', params: { threadId: child, turn: { id: 'one', status: 'completed' } } });
  const from = events.length;
  transport.play({ method: 'turn/started', params: { threadId: child, turn: { id: 'two' } } });
  expect(said(events, from)).toMatchObject([{ kind: 'task', taskId: child, state: 'started' }, { kind: 'background', tasks: [{ id: child }] }]);
});

test('stopTask interrupts the subagent\'s own turn; its end is the `stopped` of its task', async () => {
  const { conversation, events, seen, transport, answers } = await openWith(main);
  answers['turn/interrupt'] = () => ({});
  transport.play(spawned());
  transport.play({ method: 'turn/started', params: { threadId: child, turn: { id: 'child-turn' } } });
  await conversation.stopTask!(child);
  expect(seen.written.find((m) => m.method === 'turn/interrupt' && m.params.threadId === child)!.params).toEqual({ threadId: child, turnId: 'child-turn' });
  transport.play({ method: 'turn/completed', params: { threadId: child, turn: { id: 'child-turn', status: 'interrupted' } } });
  expect(events.find((e) => e.kind === 'task' && e.state === 'stopped')).toMatchObject({ taskId: child });
});

const running = (id: string, over: Line = {}) => ({ type: 'commandExecution', id, command: 'sleep 300', status: 'inProgress', processId: '4242', ...over });

test('a background terminal that ends on its own is a `process` record, and leaves the background', async () => {
  const { events, transport, answers } = await openWith(main);
  answers['thread/backgroundTerminals/list'] = () => ({ data: [{ itemId: 'cmd', processId: '4242', command: 'sleep 300', cwd: '/work' }] });
  transport.play({ method: 'item/started', params: { threadId, item: running('cmd') } });
  transport.play({ method: 'turn/completed', params: { threadId, turn: { id: 't', status: 'completed' } } });
  await vi.waitFor(() => expect(events.at(-1)).toMatchObject({ kind: 'background' }));
  const from = events.length;
  transport.play({ method: 'item/completed', params: { threadId, item: running('cmd', { status: 'completed', exitCode: 0, durationMs: 1500 }) } });
  expect(said(events, from)).toMatchObject([{ kind: 'tool_end', callId: 'cmd', status: 'ok' }, { kind: 'process', taskId: '4242', state: 'completed', taskType: 'unified_exec', text: 'sleep 300', ms: 1500 }, { kind: 'background', tasks: [] }]);
  const failed = events.length;
  transport.play({ method: 'item/started', params: { threadId, item: running('cmd2', { processId: '77' }) } });
  answers['thread/backgroundTerminals/list'] = () => ({ data: [{ itemId: 'cmd2', processId: '77', command: 'sleep 300', cwd: '/work' }] });
  transport.play({ method: 'turn/completed', params: { threadId, turn: { id: 't2', status: 'completed' } } });
  await vi.waitFor(() => expect(events.at(-1)).toMatchObject({ kind: 'background', tasks: [{ id: '77' }] }));
  transport.play({ method: 'item/completed', params: { threadId, item: running('cmd2', { processId: '77', status: 'failed', exitCode: 1 }) } });
  expect(said(events, failed).find((e) => e.kind === 'process')).toMatchObject({ taskId: '77', state: 'failed' });
});

const unapproved = (id: string, over: Line = {}) => running(id, { processId: null, source: 'agent', ...over });

test('a command that was waiting for approval when it started (no processId) is the terminal the list names by its item id, and is terminated by the processId of the list', async () => {
  const { conversation, events, seen, transport, answers } = await openWith(main);
  answers['thread/backgroundTerminals/list'] = () => ({ data: [{ itemId: 'cmd', processId: '4242', command: 'sleep 300', cwd: '/work', osPid: null }] });
  answers['thread/backgroundTerminals/terminate'] = () => ({ terminated: true });
  transport.play({ method: 'item/started', params: { threadId, item: unapproved('cmd') } });
  transport.play({ method: 'turn/completed', params: { threadId, turn: { id: 't', status: 'interrupted' } } });
  await vi.waitFor(() => expect(events.at(-1)).toEqual({ kind: 'background', tasks: [{ id: '4242', kind: 'unified_exec', description: 'sleep 300', agentWork: false }] }));
  await conversation.stopTask!('4242');
  expect(seen.written.find((m) => m.method === 'thread/backgroundTerminals/terminate')!.params).toEqual({ threadId, processId: '4242' });
  expect(events.at(-1)).toEqual({ kind: 'background', tasks: [] });
});

test('a turn whose commands all completed asks for no list', async () => {
  const { events, seen, transport } = await openWith(main);
  transport.play({ method: 'item/started', params: { threadId, item: unapproved('cmd') } });
  transport.play({ method: 'item/completed', params: { threadId, item: running('cmd', { status: 'completed', exitCode: 0 }) } });
  transport.play({ method: 'turn/completed', params: { threadId, turn: { id: 't', status: 'completed' } } });
  expect(events.at(-1)).toMatchObject({ kind: 'turn_end' });
  expect(seen.written.some((m) => m.method === 'thread/backgroundTerminals/list')).toBe(false);
});

test('a command that completes while the list is being asked is not a background terminal', async () => {
  const { events, transport, answers } = await openWith(main);
  answers['thread/backgroundTerminals/list'] = () => ({ data: [{ itemId: 'cmd', processId: '4242', command: 'sleep 300', cwd: '/work' }] });
  transport.play({ method: 'item/started', params: { threadId, item: unapproved('cmd') } });
  transport.play({ method: 'turn/completed', params: { threadId, turn: { id: 't', status: 'completed' } } });
  transport.play({ method: 'item/completed', params: { threadId, item: running('cmd', { status: 'completed', exitCode: 0 }) } });
  await new Promise((resolve) => setTimeout(resolve, 20));
  expect(events.some((e) => e.kind === 'background')).toBe(false);
});

test('a command the list no longer names ended with no `item/completed`: it is not a background terminal, and one that was is a stopped record', async () => {
  const { events, transport, answers } = await openWith(main);
  answers['thread/backgroundTerminals/list'] = () => ({ data: [{ itemId: 'a', processId: '1', command: 'one', cwd: '/' }] });
  transport.play({ method: 'item/started', params: { threadId, item: running('a', { processId: '1', command: 'one' }) } });
  transport.play({ method: 'item/started', params: { threadId, item: running('b', { processId: '2', command: 'two' }) } });
  transport.play({ method: 'turn/completed', params: { threadId, turn: { id: 't', status: 'completed' } } });
  await vi.waitFor(() => expect(events.at(-1)).toMatchObject({ kind: 'background', tasks: [{ id: '1' }] }));
  expect((events.at(-1) as { tasks: unknown[] }).tasks).toHaveLength(1);
  // the next turn: nothing is listed any more
  answers['thread/backgroundTerminals/list'] = () => ({ data: [] });
  transport.play({ method: 'turn/completed', params: { threadId, turn: { id: 't2', status: 'completed' } } });
  await vi.waitFor(() => expect(events.at(-1)).toEqual({ kind: 'background', tasks: [] }));
  expect(events.find((e) => e.kind === 'process')).toMatchObject({ taskId: '1', state: 'stopped' });
});

test('stopTask terminates a terminal with its thread and process id, and its record is `stopped`', async () => {
  const { conversation, events, seen, transport, answers } = await openWith(main);
  answers['thread/backgroundTerminals/list'] = () => ({ data: [{ itemId: 'cmd', processId: '4242', command: 'sleep 300', cwd: '/work' }] });
  answers['thread/backgroundTerminals/terminate'] = () => ({ terminated: true });
  transport.play({ method: 'item/started', params: { threadId, item: running('cmd') } });
  transport.play({ method: 'turn/completed', params: { threadId, turn: { id: 't', status: 'completed' } } });
  await vi.waitFor(() => expect(events.at(-1)).toMatchObject({ kind: 'background' }));
  await conversation.stopTask!('4242');
  expect(seen.written.find((m) => m.method === 'thread/backgroundTerminals/terminate')!.params).toEqual({ threadId, processId: '4242' });
  expect(events.slice(-2)).toMatchObject([{ kind: 'process', taskId: '4242', state: 'stopped' }, { kind: 'background', tasks: [] }]);
  // the item Codex then completes says nothing more of it
  const from = events.length;
  transport.play({ method: 'item/completed', params: { threadId, item: running('cmd', { status: 'failed', exitCode: 143 }) } });
  expect(said(events, from).map((e) => e.kind)).toEqual(['tool_end']);
});

test('a terminal started by a subagent names the subagent as the task that launched it; unloading a thread ends its terminals', async () => {
  const { events, transport, answers } = await openWith(main);
  answers['thread/backgroundTerminals/list'] = () => ({ data: [{ itemId: 'cmd', processId: '4242', command: 'sleep 300', cwd: '/work' }] });
  transport.play(spawned());
  transport.play({ method: 'item/started', params: { threadId: child, item: running('cmd') } });
  transport.play({ method: 'turn/completed', params: { threadId: child, turn: { id: 'child-turn', status: 'completed' } } });
  await vi.waitFor(() => expect(events.at(-1)).toMatchObject({ kind: 'background', tasks: [{ id: '4242' }] })); // the subagent's own end comes first, with none
  expect(events.at(-1)).toEqual({ kind: 'background', tasks: [{ id: '4242', kind: 'unified_exec', description: 'sleep 300', agentWork: false, parentTaskId: child }] });
  const from = events.length;
  transport.play({ method: 'thread/closed', params: { threadId: child } });
  expect(said(events, from)).toMatchObject([{ kind: 'process', taskId: '4242', state: 'stopped', parentTaskId: child }, { kind: 'background', tasks: [] }]);
});


const call1 = { threadId, turnId: 't' };
const edit = (over: Line = {}) => ({ type: 'fileChange', id: 'patch-1', status: 'inProgress', changes: [{ path: '/work/a.txt', kind: { type: 'add' }, diff: 'one\ntwo\n' }], ...over });

test('a file change is an `apply_patch` call for each file: its start names the file, its end has the diff the app reads, an added or deleted file as all plus or minus lines', async () => {
  const { events, transport } = await openWith(main);
  const from = events.length;
  transport.play({ method: 'item/started', params: { threadId, item: edit() } });
  transport.play({ method: 'item/completed', params: { threadId, item: edit({ status: 'completed' }) } });
  const changes = [
    { path: '/work/a.txt', kind: { type: 'update', move_path: null }, diff: '@@ -1,2 +1,2 @@\n-one\n+uno\n two\n' },
    { path: '/work/b.txt', kind: { type: 'delete' }, diff: 'bye\n' },
    { path: '/work/c.txt', kind: { type: 'update', move_path: '/work/d.txt' }, diff: '' },
  ];
  transport.play({ method: 'item/started', params: { threadId, item: edit({ id: 'patch-2', changes }) } });
  transport.play({ method: 'item/completed', params: { threadId, item: edit({ id: 'patch-2', status: 'completed', changes }) } });
  expect(said(events, from)).toEqual([
    { kind: 'tool_start', callId: 'patch-1', tool: 'apply_patch', arg: '/work/a.txt' },
    { kind: 'tool_end', callId: 'patch-1', tool: 'apply_patch', output: ['+one', '+two'], status: 'ok' },
    { kind: 'tool_start', callId: 'patch-2:0', tool: 'apply_patch', arg: '/work/a.txt' },
    { kind: 'tool_start', callId: 'patch-2:1', tool: 'apply_patch', arg: '/work/b.txt' },
    { kind: 'tool_start', callId: 'patch-2:2', tool: 'apply_patch', arg: '/work/c.txt → /work/d.txt' },
    { kind: 'tool_end', callId: 'patch-2:0', tool: 'apply_patch', output: ['@@ -1,2 +1,2 @@', '-one', '+uno', ' two'], status: 'ok' },
    { kind: 'tool_end', callId: 'patch-2:1', tool: 'apply_patch', output: ['-bye'], status: 'ok' },
    { kind: 'tool_end', callId: 'patch-2:2', tool: 'apply_patch', output: [], status: 'ok' },
  ]);
  // declined: the call failed; one whose start had no changes starts with its end
  const mark = events.length;
  transport.play({ method: 'item/started', params: { threadId, item: edit({ id: 'patch-3', changes: [] }) } });
  transport.play({ method: 'item/completed', params: { threadId, item: edit({ id: 'patch-3', status: 'declined' }) } });
  expect(said(events, mark)).toMatchObject([{ kind: 'tool_start', callId: 'patch-3' }, { kind: 'tool_end', callId: 'patch-3', status: 'err' }]);
});

test('a file change approval offers Allow, Deny, the session and the end of the turn, names the file, and answers with Codex\'s decisions; a child is not offered the session', async () => {
  const { conversation, events, seen, transport } = await openWith(main);
  transport.play({ method: 'item/started', params: { threadId, item: edit() } });
  transport.play({ id: 31, method: 'item/fileChange/requestApproval', params: { ...call1, itemId: 'patch-1', reason: null, grantRoot: null } });
  expect(events.at(-1)).toMatchObject({ kind: 'approval', approvalId: '31', tool: 'apply_patch', arg: '/work/a.txt', choices: [{ id: 'accept', allow: true }, { id: 'decline', allow: false }, { id: 'session', allow: true }, { id: 'cancel', allow: false }] });
  conversation.answer('31', 'session');
  expect(seen.written.at(-1)).toEqual({ id: 31, result: { decision: 'acceptForSession' } });
  transport.play({ id: 32, method: 'item/fileChange/requestApproval', params: { ...call1, itemId: 'x', reason: 'write outside the folder' } });
  expect(events.at(-1)).toMatchObject({ arg: 'write outside the folder' });
  conversation.answer('32', 'decline');
  expect(seen.written.at(-1)).toEqual({ id: 32, result: { decision: 'decline' } });
  const kid = await openWith(main, { child: true });
  kid.transport.play({ id: 33, method: 'item/fileChange/requestApproval', params: { ...call1, itemId: 'x' } });
  expect((kid.events.at(-1) as { choices: { id: string }[] }).choices.map((c) => c.id)).toEqual(['accept', 'decline', 'cancel']);
});

test('a command approval that reaches for the network says where', async () => {
  const { events, transport } = await openWith(main);
  transport.play({ id: 34, method: 'item/commandExecution/requestApproval', params: { ...call1, command: 'curl x', networkApprovalContext: { host: 'example.com', protocol: 'https' } } });
  expect(events.at(-1)).toMatchObject({ kind: 'approval', arg: 'curl x (network: https example.com)' });
});

test('a permissions request grants what it names for the turn or the session, and nothing when denied', async () => {
  const { conversation, events, seen, transport } = await openWith(main);
  const permissions = { fileSystem: { write: ['/data'], read: null }, network: { enabled: true } };
  const ask = (id: number) => transport.play({ id, method: 'item/permissions/requestApproval', params: { ...call1, itemId: 'i', reason: 'sync', permissions } });
  ask(41);
  expect(events.at(-1)).toMatchObject({ kind: 'approval', tool: 'permissions', arg: 'sync: network access; write /data', choices: [{ id: 'allow' }, { id: 'deny' }, { id: 'session' }] });
  conversation.answer('41', 'allow');
  expect(seen.written.at(-1)).toEqual({ id: 41, result: { permissions: { fileSystem: { write: ['/data'], read: null }, network: { enabled: true } }, scope: 'turn' } });
  ask(42);
  conversation.answer('42', 'session');
  expect(seen.written.at(-1)).toMatchObject({ id: 42, result: { scope: 'session', permissions: { network: { enabled: true } } } });
  ask(43);
  conversation.answer('43', 'deny');
  expect(seen.written.at(-1)).toEqual({ id: 43, result: { permissions: {}, scope: 'turn' } });
});

test('the questions Codex asks are questions: the answers go back under the ids Codex gave, and skipping answers none', async () => {
  const { conversation, events, seen, transport } = await openWith(main);
  const questions = [
    { id: 'q-db', header: 'Database', question: 'Which database?', options: [{ label: 'Postgres', description: 'the default' }, { label: 'SQLite', description: 'a file' }] },
    { id: 'q-name', header: 'Name', question: 'What do we call it?', options: null, isOther: true },
  ];
  transport.play({ id: 51, method: 'item/tool/requestUserInput', params: { ...call1, itemId: 'i', isBlocking: true, questions } });
  expect(events.at(-1)).toMatchObject({ kind: 'approval', approvalId: '51', tool: 'AskUserQuestion', choices: [{ id: 'allow' }, { id: 'deny' }], questions: [{ question: 'Which database?', header: 'Database', options: [{ label: 'Postgres', description: 'the default' }, { label: 'SQLite' }], multiSelect: false }, { question: 'What do we call it?', options: [] }] });
  expect(() => conversation.answer('51', 'allow')).toThrow(expect.objectContaining({ code: 'agent.approval.answersNeeded' }));
  conversation.answer('51', 'allow', { 'Which database?': 'SQLite', 'What do we call it?': 'Orbit' });
  expect(seen.written.at(-1)).toEqual({ id: 51, result: { answers: { 'q-db': { answers: ['SQLite'] }, 'q-name': { answers: ['Orbit'] } } } });
  expect(events.at(-1)).toMatchObject({ kind: 'approval_answered', choiceId: 'allow', answers: { 'Which database?': 'SQLite' } });
  transport.play({ id: 52, method: 'item/tool/requestUserInput', params: { ...call1, itemId: 'i', isBlocking: true, questions } });
  conversation.answer('52', 'deny');
  expect(seen.written.at(-1)).toEqual({ id: 52, result: { answers: {} } });
});

test('an MCP server\'s elicitation is an approval when it can be answered here: a form is filled with the option that allows once, and one it cannot fill is cancelled, not declined', async () => {
  const { conversation, events, seen, transport } = await openWith(main, { mcp });
  const form = { type: 'object', required: ['decision'], properties: { decision: { type: 'string', enum: ['Allow for this session', 'Allow once', 'Deny'] }, remember: { type: 'boolean', title: 'Always allow' } } };
  transport.play({ id: 61, method: 'mcpServer/elicitation/request', params: { ...call1, serverName: 'linear', mode: 'form', message: 'Allow Linear to create an issue?', requestedSchema: form, _meta: { persist: ['session', 'always'] } } });
  expect(events.at(-1)).toMatchObject({ kind: 'approval', tool: 'mcp__linear', arg: 'Allow Linear to create an issue?', choices: [{ id: 'allow' }, { id: 'deny' }, { id: 'session' }] });
  conversation.answer('61', 'allow');
  expect(seen.written.at(-1)).toEqual({ id: 61, result: { action: 'accept', content: { decision: 'Allow once', remember: false } } });
  transport.play({ id: 62, method: 'mcpServer/elicitation/request', params: { ...call1, serverName: 'linear', mode: 'form', message: 'm', requestedSchema: form } });
  conversation.answer('62', 'deny');
  expect(seen.written.at(-1)).toEqual({ id: 62, result: { action: 'decline' } });
  const before = events.length;
  transport.play({ id: 63, method: 'mcpServer/elicitation/request', params: { ...call1, serverName: 'linear', mode: 'url', message: 'Sign in', url: 'https://x' } });
  transport.play({ id: 64, method: 'mcpServer/elicitation/request', params: { ...call1, serverName: 'linear', mode: 'form', message: 'm', requestedSchema: { type: 'object', required: ['email'], properties: { email: { type: 'string' } } } } });
  expect(said(events, before)).toEqual([]);
  expect(seen.written.slice(-2)).toEqual([{ id: 63, result: { action: 'cancel' } }, { id: 64, result: { action: 'cancel' } }]);
});

test('a web search, an image, a plan and a compaction are shown: the search with what it found, the plan as the agent\'s answer, the compaction with how long it took', async () => {
  const { events, transport } = await openWith(main);
  const from = events.length;
  const play = (method: string, item: Line) => transport.play({ method, params: { threadId, item } });
  play('item/started', { type: 'webSearch', id: 'w', query: '', action: null, results: [] });
  play('item/completed', { type: 'webSearch', id: 'w', query: 'node lts', results: [{ title: 'Node.js', domain: 'nodejs.org' }, { title: 'No domain' }, { domain: 'x.org' }] });
  play('item/started', { type: 'imageView', id: 'v', path: '/work/a.png' });
  play('item/completed', { type: 'imageView', id: 'v', path: '/work/a.png' });
  play('item/started', { type: 'imageGeneration', id: 'g', revisedPrompt: 'a red fox', status: 'inProgress' });
  play('item/completed', { type: 'imageGeneration', id: 'g', status: 'completed', savedPath: '/work/fox.png' });
  play('item/completed', { type: 'imageGeneration', id: 'g2', status: 'failed', failure: 'blocked' });
  play('item/started', { type: 'dynamicToolCall', id: 'd', namespace: 'ns', tool: 'lookup', arguments: { q: 1 } });
  play('item/completed', { type: 'dynamicToolCall', id: 'd', namespace: 'ns', tool: 'lookup', success: true, contentItems: [{ type: 'inputText', text: 'found it' }] });
  play('item/completed', { type: 'plan', id: 'p', text: '1. Do it\n2. Test it' });
  play('item/started', { type: 'contextCompaction', id: 'c' });
  play('item/completed', { type: 'contextCompaction', id: 'c' });
  expect(said(events, from)).toMatchObject([
    { kind: 'tool_start', callId: 'w', tool: 'WebSearch' },
    { kind: 'tool_end', callId: 'w', tool: 'WebSearch', output: ['Node.js (nodejs.org)', 'No domain'], status: 'ok' },
    { kind: 'tool_start', callId: 'v', tool: 'ImageView', arg: '/work/a.png' },
    { kind: 'tool_end', callId: 'v', tool: 'ImageView', status: 'ok' },
    { kind: 'tool_start', callId: 'g', tool: 'ImageGeneration', arg: 'a red fox' },
    { kind: 'tool_end', callId: 'g', tool: 'ImageGeneration', output: ['/work/fox.png'], status: 'ok' },
    { kind: 'tool_end', callId: 'g2', status: 'err', output: ['blocked'] },
    { kind: 'tool_start', callId: 'd', tool: 'ns__lookup', arg: '{"q":1}' },
    { kind: 'tool_end', callId: 'd', tool: 'ns__lookup', output: ['found it'], status: 'ok' },
    { kind: 'assistant', text: '1. Do it\n2. Test it' },
    { kind: 'compact', ms: expect.any(Number) },
  ]);
  expect(events.filter((e) => e.kind === 'compact')).toHaveLength(1);
});

test('a subagent\'s name, which only `thread/read` of its thread tells, is its type once the read answers', async () => {
  const { events, transport, answers } = await openWith(main);
  answers['thread/read'] = (params) => ({ thread: { id: params.threadId, agentNickname: 'Popper', agentRole: null } });
  transport.play(spawned());
  await vi.waitFor(() => expect(events.at(-1)).toMatchObject({ kind: 'task', taskId: child, state: 'progress', agentType: 'Popper' }));
});


/** A conversation whose server starts the turns it is asked for; `wakes` are the turns the adapter opened itself. */
const wakeable = async () => {
  const opened = await openWith(main);
  opened.answers['turn/start'] = () => ({ turn: { id: 'wake-turn' } });
  const wakes = () => opened.seen.written.filter((m) => m.method === 'turn/start' && /^(Subagent|Background)/.test(String(m.params.input?.[0]?.text)));
  const settle = () => new Promise((resolve) => setTimeout(resolve, 5));
  return { ...opened, wakes, settle };
};

test('a subagent that ends while a turn runs, one the person stopped and a subagent of a subagent wake nobody', async () => {
  const running = await wakeable();
  running.conversation.send('go');
  running.transport.play(spawned());
  running.transport.play({ method: 'turn/completed', params: { threadId: child, turn: { id: 'c', status: 'completed' } } });
  await running.settle();
  expect(running.wakes()).toEqual([]);
  const stopped = await wakeable();
  stopped.transport.play(spawned());
  stopped.transport.play({ method: 'turn/completed', params: { threadId: child, turn: { id: 'c', status: 'interrupted' } } });
  await stopped.settle();
  expect(stopped.wakes()).toEqual([]);
  const nested = await wakeable();
  nested.transport.play(spawned());
  nested.transport.play({ method: 'item/started', params: { threadId: child, item: { type: 'subAgentActivity', id: 'call-nested', kind: 'started', agentThreadId: 'grandchild', agentPath: '/root/a/b' } } });
  nested.transport.play({ method: 'turn/completed', params: { threadId: 'grandchild', turn: { id: 'g', status: 'completed' } } });
  await nested.settle();
  expect(nested.wakes()).toEqual([]);
});

test('a subagent that reports back to the conversation\'s own thread does not make that thread a subagent', async () => {
  const { events, transport } = await openWith(main);
  transport.play(spawned());
  const from = events.length;
  transport.play({ method: 'item/started', params: { threadId: child, item: { type: 'subAgentActivity', id: 'call-report', kind: 'interacted', agentThreadId: threadId, agentPath: '/root' } } });
  expect(said(events, from)).toEqual([]);
});

const messaged = { method: 'item/started', params: { threadId, item: { type: 'subAgentActivity', id: 'call-message', kind: 'interacted', agentThreadId: child, agentPath: '/root/list_directory' } } };
const childTurn = { method: 'turn/started', params: { threadId: child, turn: { id: 'child-turn' } } };

test('a message to a subagent this conversation has not met is no task while that thread takes no turn', async () => {
  const { events, transport } = await openWith(main);
  const from = events.length;
  transport.play(messaged);
  expect(said(events, from)).toEqual([]);
});

test.each([['after', [messaged, childTurn]], ['before', [childTurn, messaged]]])('a subagent this conversation has not met, with its turn %s the message, is a task that its turn ends', async (_, lines) => {
  const { events, transport } = await openWith(main);
  const from = events.length;
  for (const line of lines) transport.play(line);
  transport.play({ method: 'turn/completed', params: { threadId: child, turn: { id: 'child-turn', status: 'completed' } } });
  expect(said(events, from).filter((e) => e.kind === 'task')).toMatchObject([{ state: 'started', taskId: child, text: 'list directory' }, { state: 'completed', taskId: child }]);
  expect(events.at(-1)).toEqual({ kind: 'background', tasks: [] });
});

/** A conversation with `cmd` running in the background after its turn. */
const withTerminal = async (command: string) => {
  const opened = await wakeable();
  opened.answers['thread/backgroundTerminals/list'] = () => ({ data: [{ itemId: 'cmd', processId: '4242', command, cwd: '/work' }] });
  opened.answers['thread/backgroundTerminals/terminate'] = () => ({ terminated: true });
  opened.transport.play({ method: 'item/started', params: { threadId, item: running('cmd', { command }) } });
  opened.transport.play({ method: 'turn/completed', params: { threadId, turn: { id: 't', status: 'completed' } } });
  await vi.waitFor(() => expect(opened.events.at(-1)).toMatchObject({ kind: 'background' }));
  return opened;
};

test('a background command that ends after the turn did wakes the agent with its exit and the end of its output', async () => {
  const { events, transport, wakes, settle } = await withTerminal('make build');
  transport.play({ method: 'item/completed', params: { threadId, item: running('cmd', { command: 'make build', status: 'failed', exitCode: 2, aggregatedOutput: 'error: x\n' }) } });
  await settle();
  expect(wakes().map((m) => m.params.input[0].text)).toEqual(['Background command failed (exit code 2): make build\n\nOutput:\nerror: x']);
  expect(events.at(-1)).not.toMatchObject({ kind: 'turn_end' });
  expect(events.map((e) => e.kind)).toContain('turn_start');
});

test('a line it does not know is ignored and never throws; a server request it does not know is answered', async () => {
  const { conversation, events, seen, transport } = await openWith(main);
  const before = seen.written.length;
  for (const line of ['not json', '[]', 'null', '{"method":7}', '{"id":99,"result":1}', '{"method":"brand/new","params":5}', '{"method":"item/completed","params":{"item":7}}', '{"method":"item/started","params":{"item":{"type":"commandExecution"}}}', '{"method":"thread/tokenUsage/updated","params":{"tokenUsage":"x"}}', '{"method":"turn/completed"}'])
    transport.raw(line); // the last one is a turn that ends with no status: the only line here that gives events
  expect(events).toEqual([{ kind: 'error', text: 'The turn failed' }, { kind: 'turn_end', outcome: 'error', model: 'gpt-5.6-luna', usage: {} }]);
  transport.play({ id: 77, method: 'item/tool/call', params: {} });
  transport.play({ id: 78, method: 'mcpServer/elicitation/request', params: null });
  expect(seen.written.slice(before)).toEqual([
    { id: 77, error: { code: -32601, message: expect.stringContaining('item/tool/call') } },
    { id: 78, error: { code: -32601, message: expect.any(String) } },
  ]);
  expect(conversation.options.length).toBeGreaterThan(0);
});

test('the developer_instructions of the person\'s config are not replaced: they go before ours', async () => {
  const { transport, seen, answers } = replay(main);
  answers['config/read'] = () => ({ config: { developer_instructions: 'THEIRS' } });
  await codexChatRunner(deps(transport)).open({ folder: '/work', env: {}, instructions: 'OURS' });
  expect(seen.written.find((m) => m.method === 'config/read')!.params).toMatchObject({ cwd: '/work' });
  expect(seen.written.find((m) => m.method === 'thread/start')!.params.developerInstructions).toBe('THEIRS\n\nOURS');
});

test('an MCP call is a tool_start and a tool_end: arguments and output when there are, err when it failed', async () => {
  const { events, transport } = await openWith(main, { mcp });
  const item = (patch: Line) => ({ type: 'mcpToolCall', id: 'call-1', server: 'carrier-sessions', tool: 'capabilities', ...patch });
  const play = (method: string, patch: Line) => transport.play({ method, params: { item: item(patch) } });
  play('item/started', { arguments: { a: 1 }, status: 'inProgress' });
  play('item/completed', { arguments: { a: 1 }, status: 'completed', result: { content: [{ type: 'text', text: 'one\ntwo' }] } });
  play('item/started', { id: 'call-2' });
  play('item/completed', { id: 'call-2', status: 'failed', error: { message: 'boom' } });
  expect(events).toEqual([
    { kind: 'tool_start', callId: 'call-1', tool: 'mcp__carrier-sessions__capabilities', arg: '{"a":1}' },
    { kind: 'tool_end', callId: 'call-1', tool: 'mcp__carrier-sessions__capabilities', output: ['one', 'two'], status: 'ok' },
    { kind: 'tool_start', callId: 'call-2', tool: 'mcp__carrier-sessions__capabilities' },
    { kind: 'tool_end', callId: 'call-2', tool: 'mcp__carrier-sessions__capabilities', status: 'err' },
  ]);
});

test('a startup failure of the sessions MCP is its mcpProblem and open still succeeds; another server failing is not', async () => {
  const failing = (name: string, status: string) => {
    const at = main.findIndex((line) => line.dir === 'out' && line.method === 'thread/start');
    return [...main.slice(0, at + 1), { dir: 'in', method: 'mcpServer/startupStatus/updated', params: { name, status, error: status === 'failed' ? 'connection refused' : null } }, ...main.slice(at + 1)];
  };
  expect((await openWith(failing('carrier-sessions', 'failed'), { mcp })).conversation.mcpProblem).toBe('connection refused');
  expect((await openWith(failing('carrier-sessions', 'cancelled'), { mcp })).conversation.mcpProblem).toBe('its start was cancelled');
  expect((await openWith(failing('carrier-sessions', 'ready'), { mcp })).conversation.mcpProblem).toBeUndefined();
  expect((await openWith(failing('other', 'failed'), { mcp })).conversation.mcpProblem).toBeUndefined();
  // a Codex that never says how the MCP started does not hold the conversation: open waits for the bound and goes on
  const { transport } = replay(main);
  expect((await codexChatRunner(deps(transport, { mcpWaitMs: 30 })).open({ folder: '/work', env: {}, mcp })).mcpProblem).toBeUndefined();
});

test('open rejects with a reason when Codex is not installed, not logged in, or does not start or resume', async () => {
  const { transport } = replay(main);
  const open = (over: Partial<CodexChatDeps>, args: { command?: string; resume?: string } = {}) => codexChatRunner(deps(transport, over)).open({ folder: '/work', env: {}, ...args });
  const notThere = () => {
    throw new Error('nope');
  };
  await expect(open({ resolve: notThere })).rejects.toThrow(/not installed.*"codex"/);
  await expect(open({ resolve: notThere }, { command: '/x/codex' })).rejects.toThrow(/"\/x\/codex" cannot be run/);
  await expect(open({ loggedIn: async () => false })).rejects.toThrow(/not logged in/);
  const dies = { onLine() {}, write: () => dies.end(), end: () => {}, onExit: (l: () => void) => void (dies.end = l) } as CodexTransport & { end: () => void };
  await expect(open({ spawn: () => dies })).rejects.toThrow(/^Codex could not be started$/);
  await expect(open({ spawn: () => replay(main).transport }, { resume: 'unknown' })).rejects.toThrow(/could not resume/);
  const refused = await open({ resolve: notThere }).catch((error: unknown) => error);
  expect(refused).toBeInstanceOf(ChatRefused);
});

test('app-server starts alone for an account that sets nothing, and with the -c pair and the launch arguments for one that does', async () => {
  const started: string[][] = [];
  const run = async (launch?: Parameters<ReturnType<typeof codexChatRunner>['open']>[0]['launch']) => {
    await codexChatRunner(deps(replay(main).transport, { spawn: (_binary, options) => (started.push(options.args), replay(main).transport) })).open({ folder: '/work', env: {}, launch });
    return started.at(-1);
  };
  expect(await run()).toEqual([]);
  expect(await run({})).toEqual([]);
  expect(await run({ autoCompact: 200000, launchArgs: ['--search', '-c', 'x=1'] })).toEqual(['-c', 'model_auto_compact_token_limit=200000', '--search', '-c', 'x=1']);
  expect(await run({ launchArgs: ['--search'] })).toEqual(['--search']);
});

test('the process ending on its own ends the running turn as an error', async () => {
  const { conversation, events, transport } = await openWith(main);
  const from = events.length;
  const ended = vi.fn();
  conversation.onEnd(ended);
  conversation.send('hi'); // nothing in the recording answers it: the process dies instead
  transport.exit();
  expect(events.slice(from)).toEqual([{ kind: 'error', text: 'The Codex process ended' }, { kind: 'turn_end', outcome: 'error', model: 'gpt-5.6-luna' }]);
  expect(ended).toHaveBeenCalledTimes(1);
});

test('the conversation reports the process it started as the leader of its own group, with the command', async () => {
  const { transport } = replay(main);
  const conversation = await codexChatRunner(deps(Object.assign(transport, { pid: 777 }))).open({ folder: '/work', env: {} });
  expect(conversation.process).toEqual({ pid: 777, pgid: 777, command: '/bin/codex' });
  expect((await openWith(main)).conversation.process).toBeUndefined();
});

// Through the host's sessions, over a temporary SQLite: the person's message, the agent's and the turn are stored, and the native id lands on the session.
let dir: string;
beforeEach(() => {
  dir = mkdtempSync(join(tmpdir(), 'cx-'));
  mkdirSync(join(dir, 'work'));
  vi.stubEnv('CARRIER_HOME', join(dir, 'home')); // no providers.json: the default accounts
});
afterEach(() => {
  rmSync(dir, { recursive: true, force: true });
  vi.unstubAllEnvs();
});

test('the host stores the transcript of the replayed conversation and the native thread id', async () => {
  const db = openSessionsDatabase(join(dir, 'sessions.db'));
  const runner = codexChatRunner(deps(replay(main).transport));
  const sessions = createSessions({ db, agents: [{ name: 'claude', account: 'claude' }, { name: 'codex', account: 'codex' }], clock: new FakeClock(), runners: { codex: runner }, env: {}, git: new FakeGit(), projects: fakeProjects(new FakeGit()), binaryFound: () => true, ages: () => ({ archiveAfterDays: 15, deleteAfterDays: 30 }), onLiveChange: () => {} });
  const { session } = await sessions.open({ agent: 'codex', folder: join(dir, 'work') });
  for (const text of mainTexts.slice(0, 2)) {
    sessions.send({ sessionId: session.id, text });
    await vi.waitFor(() => expect(sessions.events({ sessionId: session.id, limit: 1 }).session?.state).toBe('idle'));
  }
  const { events, session: after } = sessions.events({ sessionId: session.id, limit: 200 });
  expect(after?.nativeId).toBe(threadId);
  expect(events.map((e) => e.kind)).toEqual(['user', 'assistant', 'turn_end', 'user', 'assistant', 'turn_end']);
  await sessions.closeAll();
  db.$client.close();
});

test('the real transport starts "<binary> app-server" as the leader of its own group, and reports its lines and its end', async () => {
  const binary = join(dir, 'fake-codex');
  writeFileSync(binary, '#!/bin/sh\necho "{\\"args\\":\\"$*\\"}"\nsleep 30\n');
  chmodSync(binary, 0o755);
  const transport = realCodexDeps.spawn(binary, { cwd: dir, env: process.env, args: ['-c', 'k=1'] });
  const lines: string[] = [];
  transport.onLine((line) => lines.push(line));
  await vi.waitFor(() => expect(lines).toEqual(['{"args":"app-server -c k=1"}']));
  expect(execFileSync('ps', ['-o', 'pgid=', '-p', String(transport.pid)], { encoding: 'utf8' }).trim()).toBe(String(transport.pid));
  const ended = new Promise<void>((resolve) => transport.onExit(resolve));
  await endGroup(transport.pid!);
  await ended;

  const missing = realCodexDeps.spawn(join(dir, 'nothing-here'), { cwd: dir, env: process.env, args: [] });
  await new Promise<void>((resolve) => missing.onExit(resolve));
});

test('the skills of the folder are the conversation\'s commands, and invoking one is a skill item before what follows it', async () => {
  const { conversation, seen } = await openWith(main);
  expect(conversation.commands).toEqual([{ id: '/skills/pdf/SKILL.md', name: 'pdf', description: 'PDFs', kind: 'skill' }]);
  conversation.send('the invoice', conversation.commands[0]);
  const input = () => seen.written.filter((m) => m.method === 'turn/start').at(-1)!.params.input;
  expect(input()).toEqual([{ type: 'skill', name: 'pdf', path: '/skills/pdf/SKILL.md' }, { type: 'text', text: 'the invoice', text_elements: [] }]);
  // a skill with nothing after it is only the item
  conversation.send('', conversation.commands[0]);
  expect(input()).toEqual([{ type: 'skill', name: 'pdf', path: '/skills/pdf/SKILL.md' }]);
});

// A usage limit, replayed from the spike's real capture (docs/research/spike-switch-and-delegate/codex/logs/b4.jsonl): its `error` notification and its failed `turn/completed`.
// The recording has no `account/rateLimits/read`, so the transport answers it as the test says.
const realLimit = readFileSync(join(import.meta.dirname, '../../docs/research/spike-switch-and-delegate/codex/logs/b4.jsonl'), 'utf8')
  .trimEnd()
  .split('\n')
  .map((line) => JSON.parse(line) as { kind: string; data: Line })
  .filter((line) => line.kind === '<-' && (line.data.params?.error?.codexErrorInfo === 'usageLimitExceeded' || line.data.params?.turn?.error?.codexErrorInfo === 'usageLimitExceeded'))
  .map((line) => line.data);
if (realLimit.length !== 2) throw new Error('the recording of the real limit has changed');
const realText = realLimit[0]!.params.error.message as string;
const window = (usedPercent: number, resetsAt: number | null) => ({ usedPercent, windowDurationMins: 300, resetsAt });

/** A server that answers the handshake, and each turn with `notifications`; `limits` is what `account/rateLimits/read` does (`null`: it never answers). */
async function limitTurn(notifications: Line[], limits: { result: Line } | { error: string } | null, dieAfterMs?: number) {
  let listener: (line: string) => void = () => {};
  let exited: () => void = () => {};
  const play = (message: Line) => listener(JSON.stringify(message));
  const transport: CodexTransport = {
    onLine: (l) => void (listener = l),
    onExit: (l) => void (exited = l),
    write(text) {
      const m = JSON.parse(text) as Line;
      if (m.id === undefined) return;
      const results: Record<string, unknown> = {
        initialize: { userAgent: 'carrier/0.169.0' },
        'thread/start': { thread: { id: 'thread-1' }, model: 'gpt-fake' },
        'model/list': { data: [] },
        'skills/list': { data: [] },
        'turn/start': { turn: { id: 'turn-1' } },
      };
      if (m.method === 'account/rateLimits/read') {
        if (limits !== null) play({ id: m.id, ...('result' in limits ? { result: limits.result } : { error: { message: limits.error } }) });
        return;
      }
      play({ id: m.id, result: results[m.method] });
      if (m.method === 'turn/start') {
        // the capture carries the thread of its own run: here it is the fake's thread
        queueMicrotask(() => notifications.forEach((n) => play(n.params?.threadId === undefined ? n : { ...n, params: { ...n.params, threadId: 'thread-1' } })));
        if (dieAfterMs !== undefined) setTimeout(() => exited(), dieAfterMs); // the process ends while the limits are being read
      }
    },
  };
  const conversation = await codexChatRunner(deps(transport, { limitWaitMs: 50 })).open({ folder: '/work', env: {} });
  const events: ChatEvent[] = [];
  conversation.onEvent((event) => events.push(event));
  return { events: (await turn(conversation, events, 'hi')).filter((e) => e.kind !== 'option'), conversation, all: events };
}

test('the real usage limit is one error with its reason and the reset of the limits read, before the end of the turn', async () => {
  const primary = window(100, 1795212671);
  const { events } = await limitTurn(realLimit, {
    result: { rateLimits: { primary, secondary: window(100, 1795212671 + 86_400) }, rateLimitsByLimitId: { other: { primary: window(100, 1795212671 + 60), secondary: window(40, 1795212671 + 999_999) } } },
  });
  // the window at 100% that resets last, from seconds to milliseconds; a window that is not full does not count
  expect(events).toEqual([
    { kind: 'error', text: realText, reason: 'usage_limit', resetsAt: (1795212671 + 86_400) * 1000 },
    { kind: 'turn_end', outcome: 'error', model: 'gpt-fake', usage: {}, providerTurnId: expect.any(String) },
  ]);
  expect(realText.startsWith('You’ve hit your usage limit')).toBe(true);
});

test('a usage limit that only the failed turn carries is the same error', async () => {
  const { events } = await limitTurn(realLimit.slice(1), { result: { rateLimits: { primary: window(100, 1795212671), secondary: null } } });
  expect(events.map((e) => e.kind)).toEqual(['error', 'turn_end']);
  expect(events[0]).toEqual({ kind: 'error', text: realText, reason: 'usage_limit', resetsAt: 1795212671_000 });
});

test('a usage limit whose reset cannot be read says it with the error\'s own words, still before the end of the turn', async () => {
  const text = 'try again at Nov 20th, 2026 7:11 PM';
  for (const limits of [{ error: 'not logged in' }, null, { result: { rateLimits: { primary: window(60, 1795212671), secondary: null } } }, { result: { rateLimits: { primary: window(100, null), secondary: null } } }]) {
    const { events } = await limitTurn(realLimit, limits);
    expect(events).toEqual([
      { kind: 'error', text: realText, reason: 'usage_limit', resetText: text },
      { kind: 'turn_end', outcome: 'error', model: 'gpt-fake', usage: {}, providerTurnId: expect.any(String) },
    ]);
  }
});

test('a process that ends while the limits are being read ends the turn once: no late usage limit and no second end of turn', async () => {
  const { events, all } = await limitTurn(realLimit, null, 10);
  expect(events).toEqual([{ kind: 'error', text: 'The Codex process ended' }, { kind: 'turn_end', outcome: 'error', model: 'gpt-fake' }]);
  await new Promise((resolve) => setTimeout(resolve, 120)); // past the wait for the limits
  expect(all.filter((e) => e.kind === 'error' || e.kind === 'turn_end')).toHaveLength(2);
});

test('a rate limit Codex retries is no usage limit, and the failed turn that ran out of retries is not one either', async () => {
  const note = (message: string, codexErrorInfo: unknown, willRetry: boolean) => ({ method: 'error', params: { error: { message, codexErrorInfo }, willRetry, threadId: 'thread-1', turnId: 'turn-1' } });
  const done = { method: 'turn/completed', params: { turn: { id: 'turn-1', status: 'completed', error: null } } };
  const retried = await limitTurn([note('Reconnecting... 1/5 (rate limit exceeded)', 'rateLimitExceeded', true), done], null);
  expect(retried.events).toEqual([{ kind: 'turn_end', outcome: 'ok', model: 'gpt-fake', usage: {}, providerTurnId: 'turn-1' }]);

  // a limit that says it will be retried is not one even when it is named so
  const retriedUsage = await limitTurn([note(realText, 'usageLimitExceeded', true), done], null);
  expect(retriedUsage.events.map((e) => e.kind)).toEqual(['turn_end']);

  const exhausted = { message: 'exceeded retry limit, last status: 429 Too Many Requests', codexErrorInfo: { responseTooManyFailedAttempts: { httpStatusCode: 429 } } };
  const failed = await limitTurn([note(exhausted.message, exhausted.codexErrorInfo, false), { method: 'turn/completed', params: { turn: { id: 'turn-1', status: 'failed', error: exhausted } } }], null);
  expect(failed.events).toEqual([
    { kind: 'error', text: exhausted.message },
    { kind: 'turn_end', outcome: 'error', model: 'gpt-fake', usage: {}, providerTurnId: expect.any(String) },
  ]);
});

/** Scripted Codex app-server transport for testing mid-turn steering without the recorded fixture. */
function scriptedCodex(handlers: Record<string, (message: Line, play: (msg: Line) => void) => void> = {}) {
  let listener: (line: string) => void = () => {};
  let exited: () => void = () => {};
  const written: Line[] = [];
  let turnSeq = 0;
  const play = (message: Line) => listener(JSON.stringify(message));
  const transport: CodexTransport & { play: typeof play; exit: () => void } = {
    play,
    exit: () => exited(),
    onLine: (l) => void (listener = l),
    onExit: (l) => void (exited = l),
    write(text) {
      const m = JSON.parse(text) as Line;
      written.push(m);
      if (m.id === undefined) return;
      if (handlers[m.method] !== undefined) {
        handlers[m.method]!(m, play);
        return;
      }
      const results: Record<string, () => unknown> = {
        initialize: () => ({ userAgent: 'carrier/0.179.0' }),
        'config/read': () => ({ config: { developer_instructions: null } }),
        'thread/start': () => ({ thread: { id: 'thread-steer' }, model: 'gpt-fake' }),
        'model/list': () => ({ data: [] }),
        'skills/list': () => ({ data: [] }),
        'turn/start': () => ({ turn: { id: `turn-${++turnSeq}` } }),
        'turn/steer': () => ({ turnId: m.params?.expectedTurnId }),
      };
      if (results[m.method] !== undefined) play({ id: m.id, result: results[m.method]!() });
    },
  };
  return { transport, written };
}

test('steer sends turn/steer with expectedTurnId while a turn is open and emits a single turn_end on turn/completed', async () => {
  const { transport, written } = scriptedCodex();
  const conversation = await codexChatRunner(deps(transport)).open({ folder: '/work', env: {} });
  const events: ChatEvent[] = [];
  conversation.onEvent((event) => events.push(event));

  conversation.send('run step 1 then step 2');
  await vi.waitFor(() => expect(written.some((m) => m.method === 'turn/start')).toBe(true));
  transport.play({ method: 'item/started', params: { threadId: 'thread-steer', item: { type: 'commandExecution', id: 'cmd-1', command: 'node step.mjs 1 5', status: 'inProgress' } } });

  await conversation.steer!('skip step 2 and say STEERED');
  expect(written.filter((m) => m.method === 'turn/steer')).toMatchObject([
    {
      method: 'turn/steer',
      params: {
        threadId: 'thread-steer',
        expectedTurnId: 'turn-1',
        input: [{ type: 'text', text: 'skip step 2 and say STEERED', text_elements: [] }],
      },
    },
  ]);
  expect(written.filter((m) => m.method === 'turn/start')).toHaveLength(1);

  // Real Codex emits userMessage items for the steer, finishes the in-flight tool, then completes the single turn once.
  transport.play({ method: 'item/started', params: { threadId: 'thread-steer', item: { type: 'userMessage', id: 'u-2' } } });
  transport.play({ method: 'item/completed', params: { threadId: 'thread-steer', item: { type: 'userMessage', id: 'u-2' } } });
  transport.play({ method: 'item/completed', params: { threadId: 'thread-steer', item: { type: 'commandExecution', id: 'cmd-1', command: 'node step.mjs 1 5', status: 'completed', exitCode: 0, aggregatedOutput: 'STEP 1 DONE' } } });
  transport.play({ method: 'item/completed', params: { threadId: 'thread-steer', item: { type: 'agentMessage', id: 'a-1', text: 'STEERED' } } });
  transport.play({ method: 'turn/completed', params: { threadId: 'thread-steer', turn: { id: 'turn-1', status: 'completed' } } });

  expect(events.filter((e) => e.kind === 'turn_end')).toEqual([{ kind: 'turn_end', outcome: 'ok', model: 'gpt-fake', usage: {}, providerTurnId: 'turn-1' }]);
  expect(events.map((e) => e.kind)).toEqual(['tool_start', 'tool_end', 'assistant', 'turn_end']);
});

test('steer waits briefly for turnId when turn/start has not answered yet', async () => {
  let replyStart: (() => void) | undefined;
  const { transport, written } = scriptedCodex({
    'turn/start': (m, play) => {
      replyStart = () => play({ id: m.id, result: { turn: { id: 'turn-delayed' } } });
    },
  });
  const conversation = await codexChatRunner(deps(transport)).open({ folder: '/work', env: {} });

  conversation.send('start slow');
  const steering = conversation.steer!('pivot early');
  await new Promise((resolve) => setTimeout(resolve, 60));
  expect(written.some((m) => m.method === 'turn/steer')).toBe(false);
  replyStart!();
  await steering;

  expect(written.find((m) => m.method === 'turn/steer')?.params).toEqual({
    threadId: 'thread-steer',
    expectedTurnId: 'turn-delayed',
    input: [{ type: 'text', text: 'pivot early', text_elements: [] }],
  });
});

test('steer falls back to turn/start when the turn just ended (no active turn to steer) or when idle, and steers the turn that runs when Codex names another', async () => {
  const { transport, written } = scriptedCodex({
    'turn/steer': (m, play) => {
      // Turn 1 finishes right before turn/steer rejects with -32600 "no active turn to steer".
      play({ method: 'turn/completed', params: { threadId: 'thread-steer', turn: { id: 'turn-1', status: 'completed' } } });
      play({ id: m.id, error: { code: -32600, message: 'no active turn to steer' } });
    },
  });
  const conversation = await codexChatRunner(deps(transport)).open({ folder: '/work', env: {} });
  const events: ChatEvent[] = [];
  conversation.onEvent((event) => events.push(event));

  conversation.send('first');
  await vi.waitFor(() => expect(written.filter((m) => m.method === 'turn/start')).toHaveLength(1));
  await conversation.steer!('second after race');

  const starts = written.filter((m) => m.method === 'turn/start');
  expect(starts).toHaveLength(2);
  expect(starts[1]!.params.input).toEqual([{ type: 'text', text: 'second after race', text_elements: [] }]);
  expect(events.map((e) => e.kind)).toEqual(['turn_end', 'turn_start']);

  transport.play({ method: 'turn/completed', params: { threadId: 'thread-steer', turn: { id: 'turn-2', status: 'completed' } } });
  expect(events.filter((e) => e.kind === 'turn_end')).toHaveLength(2);

  // When already idle, steer goes straight to turn/start without sending turn/steer.
  const steersBefore = written.filter((m) => m.method === 'turn/steer').length;
  await conversation.steer!('while idle');
  expect(written.filter((m) => m.method === 'turn/steer')).toHaveLength(steersBefore);
  expect(written.filter((m) => m.method === 'turn/start')).toHaveLength(3);
  expect(written.filter((m) => m.method === 'turn/start')[2]!.params.input).toEqual([{ type: 'text', text: 'while idle', text_elements: [] }]);

  // Codex names the turn that runs: the steer goes to it, and no second turn starts beside it.
  const mismatch = scriptedCodex({
    'turn/steer': (m, play) => {
      if (m.params.expectedTurnId === 'turn-9') play({ id: m.id, result: { turnId: 'turn-9' } });
      else play({ id: m.id, error: { code: -32600, message: 'expected active turn id `turn-1` but found `turn-9`' } });
    },
  });
  const conv2 = await codexChatRunner(deps(mismatch.transport)).open({ folder: '/work', env: {} });
  conv2.send('first');
  await vi.waitFor(() => expect(mismatch.written.filter((m) => m.method === 'turn/start')).toHaveLength(1));
  await conv2.steer!('fallback on mismatch');
  expect(mismatch.written.filter((m) => m.method === 'turn/start')).toHaveLength(1);
  expect(mismatch.written.filter((m) => m.method === 'turn/steer').map((m) => m.params.expectedTurnId)).toEqual(['turn-1', 'turn-9']);
});

test('a steer refused before the end of the turn arrives waits for that end, so it does not close the turn the steer opens', async () => {
  const { transport, written } = scriptedCodex({
    'turn/steer': (m, play) => play({ id: m.id, error: { code: -32600, message: 'no active turn to steer' } }),
  });
  const conversation = await codexChatRunner(deps(transport)).open({ folder: '/work', env: {} });
  const events: ChatEvent[] = [];
  conversation.onEvent((event) => events.push(event));
  conversation.send('first');
  const steering = conversation.steer!('second');
  await vi.waitFor(() => expect(written.some((m) => m.method === 'turn/steer')).toBe(true));
  await new Promise((resolve) => setTimeout(resolve, 20));
  expect(written.filter((m) => m.method === 'turn/start')).toHaveLength(1);
  transport.play({ method: 'turn/completed', params: { threadId: 'thread-steer', turn: { id: 'turn-1', status: 'completed' } } });
  await steering;
  expect(events.map((e) => e.kind)).toEqual(['turn_end', 'turn_start']);
  expect(written.filter((m) => m.method === 'turn/start')).toHaveLength(2);
});

test.each([
  ['data.codexErrorInfo object', { code: -32600, message: 'cannot steer', data: { codexErrorInfo: { activeTurnNotSteerable: { turnKind: 'compact' } } } }],
  ['codexErrorInfo on error', { code: -32600, message: 'cannot steer', codexErrorInfo: { activeTurnNotSteerable: { turnKind: 'review' } } }],
  ['error message', { code: -32600, message: 'activeTurnNotSteerable: /review turn cannot be steered' }],
])('steer refuses with session.notSteerable on activeTurnNotSteerable (%s) and leaves the running turn untouched', async (_, rpcError) => {
  const { transport, written } = scriptedCodex({
    'turn/steer': (m, play) => play({ id: m.id, error: rpcError }),
  });
  const conversation = await codexChatRunner(deps(transport)).open({ folder: '/work', env: {} });
  const events: ChatEvent[] = [];
  conversation.onEvent((event) => events.push(event));

  conversation.send('compact please');
  await vi.waitFor(() => expect(written.filter((m) => m.method === 'turn/start')).toHaveLength(1));

  const refused = await conversation.steer!('follow up').catch((error: unknown) => error);
  expect(refused).toBeInstanceOf(ChatRefused);
  expect(refused).toMatchObject({ code: 'session.notSteerable', message: 'This turn cannot be steered right now' });

  // No fallback turn/start, no turn/interrupt, and no turn_end while the active turn is still running.
  expect(written.filter((m) => m.method === 'turn/start')).toHaveLength(1);
  expect(written.some((m) => m.method === 'turn/interrupt')).toBe(false);
  expect(events).toEqual([]);

  // The active turn completes normally afterwards.
  transport.play({ method: 'item/completed', params: { threadId: 'thread-steer', item: { type: 'agentMessage', id: 'a-1', text: 'COMPACTED' } } });
  transport.play({ method: 'turn/completed', params: { threadId: 'thread-steer', turn: { id: 'turn-1', status: 'completed' } } });
  expect(events).toEqual([
    { kind: 'assistant', text: 'COMPACTED' },
    { kind: 'turn_end', outcome: 'ok', model: 'gpt-fake', usage: {}, providerTurnId: 'turn-1' },
  ]);
});

test('unexpected turn/steer errors reject without dropping the running turn, and a dead process does not fall back to turn/start', async () => {
  const { transport, written } = scriptedCodex({
    'turn/steer': (m, play) => play({ id: m.id, error: { code: -32603, message: 'internal error' } }),
  });
  const conversation = await codexChatRunner(deps(transport)).open({ folder: '/work', env: {} });
  const events: ChatEvent[] = [];
  conversation.onEvent((event) => events.push(event));

  conversation.send('working');
  await vi.waitFor(() => expect(written.filter((m) => m.method === 'turn/start')).toHaveLength(1));
  await expect(conversation.steer!('hello')).rejects.toThrow(/internal error/);
  expect(written.filter((m) => m.method === 'turn/start')).toHaveLength(1);
  expect(events).toEqual([]);
  transport.play({ method: 'turn/completed', params: { threadId: 'thread-steer', turn: { id: 'turn-1', status: 'completed' } } });
  expect(events).toEqual([{ kind: 'turn_end', outcome: 'ok', model: 'gpt-fake', usage: {}, providerTurnId: 'turn-1' }]);

  // If the process exits while turn/steer is in flight, steer rejects without starting a phantom turn.
  const dying = scriptedCodex({
    'turn/steer': () => dying.transport.exit(),
  });
  const conv2 = await codexChatRunner(deps(dying.transport)).open({ folder: '/work', env: {} });
  conv2.send('working');
  await vi.waitFor(() => expect(dying.written.filter((m) => m.method === 'turn/start')).toHaveLength(1));
  await expect(conv2.steer!('hello')).rejects.toThrow(/Codex process ended/);
  expect(dying.written.filter((m) => m.method === 'turn/start')).toHaveLength(1);
});

test('the host steers a Codex session mid-turn, refuses on activeTurnNotSteerable, and recovers cleanly when turn/steer races turn/completed', async () => {
  const db = openSessionsDatabase(join(dir, 'steer.db'));
  let steerMode: 'ok' | 'notSteerable' | 'race' = 'ok';
  const { transport, written } = scriptedCodex({
    'turn/steer': (m, play) => {
      if (steerMode === 'notSteerable') {
        play({ id: m.id, error: { code: -32600, message: 'activeTurnNotSteerable', data: { codexErrorInfo: { activeTurnNotSteerable: { turnKind: 'compact' } } } } });
        return;
      }
      if (steerMode === 'race') {
        play({ method: 'turn/completed', params: { threadId: 'thread-steer', turn: { id: m.params.expectedTurnId, status: 'completed' } } });
        play({ id: m.id, error: { code: -32600, message: 'no active turn to steer' } });
        return;
      }
      play({ id: m.id, result: { turnId: m.params.expectedTurnId } });
    },
  });
  const sessions = createSessions({ db, agents: [{ name: 'claude', account: 'claude' }, { name: 'codex', account: 'codex' }], clock: new FakeClock(), runners: { codex: codexChatRunner(deps(transport)) }, env: {}, git: new FakeGit(), projects: fakeProjects(new FakeGit()), binaryFound: () => true, ages: () => ({ archiveAfterDays: 15, deleteAfterDays: 30 }), onLiveChange: () => {} });
  try {
    const { session } = await sessions.open({ agent: 'codex', folder: join(dir, 'work') });
    await sessions.send({ sessionId: session.id, text: 'first' });
    await vi.waitFor(() => expect(written.filter((m) => m.method === 'turn/start')).toHaveLength(1));

    // Mid-turn steer succeeds inside the same turn.
    await sessions.send({ sessionId: session.id, text: 'steered', steer: true });
    // Non-steerable refusal does not store a user event or close the running turn.
    steerMode = 'notSteerable';
    await expect(sessions.send({ sessionId: session.id, text: 'blocked', steer: true })).rejects.toMatchObject({ code: 'session.notSteerable' });
    transport.play({ method: 'item/completed', params: { threadId: 'thread-steer', item: { type: 'agentMessage', id: 'a-1', text: 'DONE' } } });
    transport.play({ method: 'turn/completed', params: { threadId: 'thread-steer', turn: { id: 'turn-1', status: 'completed' } } });
    await vi.waitFor(() => expect(sessions.events({ sessionId: session.id, limit: 1 }).session?.state).toBe('idle'));
    expect(sessions.events({ sessionId: session.id, limit: 50 }).events.map((e) => e.kind)).toEqual(['user', 'user', 'assistant', 'turn_end']);

    // Race: turn ends right before turn/steer rejects with no active turn to steer -> fallback turn runs and closes cleanly.
    steerMode = 'race';
    await sessions.send({ sessionId: session.id, text: 'second' });
    await vi.waitFor(() => expect(written.filter((m) => m.method === 'turn/start')).toHaveLength(2));
    await sessions.send({ sessionId: session.id, text: 'after race', steer: true });
    expect(sessions.events({ sessionId: session.id, limit: 1 }).session?.state).toBe('working');
    transport.play({ method: 'item/completed', params: { threadId: 'thread-steer', item: { type: 'agentMessage', id: 'a-2', text: 'RECOVERED' } } });
    transport.play({ method: 'turn/completed', params: { threadId: 'thread-steer', turn: { id: 'turn-3', status: 'completed' } } });
    await vi.waitFor(() => expect(sessions.events({ sessionId: session.id, limit: 1 }).session?.state).toBe('idle'));
    expect(sessions.events({ sessionId: session.id, limit: 50 }).events.map((e) => e.kind)).toEqual(['user', 'user', 'assistant', 'turn_end', 'user', 'turn_end', 'user', 'assistant', 'turn_end']);
  } finally {
    await sessions.closeAll();
    db.$client.close();
  }
});
