import { mkdirSync, readFileSync, mkdtempSync, rmSync, writeFileSync } from 'node:fs';
import { tmpdir } from 'node:os';
import { join } from 'node:path';
import { afterEach, beforeEach, expect, test, vi } from 'vitest';
import type { query as sdkQuery } from '@anthropic-ai/claude-agent-sdk';
import { FakeClock } from '../orchestration/fake.ts';
import { FakeGit, fakeProjects } from './fake.ts';
import { claudeChatRunner, type ClaudeChatDeps } from './claude.ts';
import { openSessionsDatabase } from './db.ts';
import { ChatRefused, type ChatConversation, type ChatEvent } from './runner.ts';
import { createSessions } from './sessions.ts';

// The adapter replayed against the spike's recording of a real conversation (docs/research/chat-spike/): only the
// transport, the SDK's `query`, is faked. It hands back what the real Claude said for each message sent.

type Line = Record<string, any>;
type Segment = { text: string; lines: Line[] };

const recording = readFileSync(join(import.meta.dirname, '../../docs/research/chat-spike/claude-conversation.fixture.jsonl'), 'utf8')
  .trimEnd()
  .split('\n')
  .map((line) => JSON.parse(line) as Line);
const processes = recording.reduce<Line[][]>((all, line) => (line.host === 'recording' ? [...all, [line]] : (all.at(-1)!.push(line), all)), []);
const models = processes[0]!.find((line) => line.host === 'initializationResult')!.models;
// A turn ends at its `result`; what follows in the recording is the driver changing an option between turns.
const sentSegments = (lines: Line[]) => lines.reduce<Segment[]>((all, line) => (line.host === 'sent' ? [...all, { text: line.text, lines: [] }] : (all.at(-1)?.lines.push(line), all)), []);
const segmentsOf = (lines: Line[]) => sentSegments(lines).map(({ text, lines }) => ({ text, lines: lines.slice(0, lines.findIndex((line) => line.type === 'result') + 1) }));
const main = segmentsOf(processes[0]!);
const sessionId = recording.find((line) => line.host === 'sessionId')!.id as string;

/** A `query` that answers each message with the next segment: the provider's lines, stopping where the recording asked the person (an approval) or called interrupt. */
function replay(segments: Segment[], mcpServers?: { name: string; status: string; error?: string }[]) {
  const seen = { options: undefined as any, calls: [] as string[], permissions: [] as any[] };
  let interrupted: () => void;
  const gate = new Promise<void>((resolve) => (interrupted = resolve));
  const query = (({ prompt, options }: Parameters<typeof sdkQuery>[0]) => {
    seen.options = options;
    async function* run() {
      let next = 0;
      for await (const message of prompt as AsyncIterable<any>) {
        const segment = segments[next++]!;
        expect(message.message.content).toBe(segment.text);
        for (const line of segment.lines) {
          if (line.host === 'canUseTool') seen.permissions.push(await options!.canUseTool!(line.toolName, line.input, { signal: new AbortController().signal, toolUseID: line.toolUseID, suggestions: line.suggestions } as never));
          else if (line.host === 'interrupt_called') await gate;
          else if (!line.host) yield line as never;
        }
      }
    }
    return Object.assign(run(), {
      initializationResult: async () => ({
        models,
        commands: [
          { name: 'review', description: 'Review a change', argumentHint: '<pr>' },
          { name: 'compact', description: 'Free up context', argumentHint: '', builtin: true },
          { name: 'exit', description: 'Leave', argumentHint: '', builtin: true },
        ],
      }),
      mcpServerStatus: async () => mcpServers ?? [],
      interrupt: async () => (seen.calls.push('interrupt'), interrupted(), undefined),
      stopTask: async (taskId: string) => void seen.calls.push(`stopTask ${taskId}`),
      setModel: async (model?: string) => void seen.calls.push(`setModel ${model}`),
      setPermissionMode: async (mode: string) => void seen.calls.push(`setPermissionMode ${mode}`),
      close: () => void seen.calls.push('close'),
    });
  }) as unknown as typeof sdkQuery;
  return { query, seen };
}

const deps = (query: typeof sdkQuery, over: Partial<ClaudeChatDeps> = {}): ClaudeChatDeps => ({ query, resolve: (command) => command ?? '/bin/claude', loggedIn: async () => true, ...over });
const openWith = async (segments: Segment[], resume?: string, child = false) => {
  const replayed = replay(segments);
  const conversation = await claudeChatRunner(deps(replayed.query)).open({ folder: '/work', env: { A: 'b' }, ...(resume && { resume }), ...(child && { child }) });
  const events: ChatEvent[] = [];
  conversation.onEvent((event) => events.push(event));
  return { conversation, events, ...replayed };
};
/** Sends a message and resolves with the events of that turn. `onEvent` can answer an approval as the person would. */
async function turn(conversation: ChatConversation, events: ChatEvent[], text: string) {
  const from = events.length;
  conversation.send(text);
  await vi.waitFor(() => expect(events.slice(from).some((e) => e.kind === 'turn_end')).toBe(true));
  return events.slice(from);
}
const kinds = (events: ChatEvent[]) => events.filter((e) => e.kind !== 'delta').map((e) => e.kind);

test('the title Claude gave is said before the end of the first turn that ended well, once, and only to a conversation that is not a child\'s', async () => {
  const asked: [NodeJS.ProcessEnv, string][] = [];
  let title: string | undefined;
  const titles: NonNullable<ClaudeChatDeps['title']> = async (env, id) => (asked.push([env, id]), title);
  const open = async (child = false) => {
    const replayed = replay(main);
    const conversation = await claudeChatRunner(deps(replayed.query, { title: titles })).open({ folder: '/work', env: { CLAUDE_CONFIG_DIR: '/acct' }, ...(child && { child }) });
    const events: ChatEvent[] = [];
    conversation.onEvent((event) => events.push(event));
    return { conversation, events };
  };

  title = 'Migración de Postgres 14 a 16';
  const { conversation, events } = await open();
  const first = await turn(conversation, events, main[0]!.text);
  expect(kinds(first)).toEqual(['assistant', 'title', 'turn_end']);
  expect(first.find((e) => e.kind === 'title')).toEqual({ kind: 'title', title: 'Migración de Postgres 14 a 16' });
  // the account's own environment and the conversation's id: not the process's
  expect(asked[0]).toEqual([{ CLAUDE_CONFIG_DIR: '/acct' }, sessionId]);
  // the same title again is not said again; a changed one is
  expect(kinds(await turn(conversation, events, main[1]!.text))).not.toContain('title');
  title = 'Otro título';
  expect((await turn(conversation, events, main[2]!.text)).find((e) => e.kind === 'title')).toEqual({ kind: 'title', title: 'Otro título' });

  // a child is named by its task, not by Claude
  asked.length = 0;
  const child = await open(true);
  expect(kinds(await turn(child.conversation, child.events, main[0]!.text))).not.toContain('title');
  expect(asked).toEqual([]);
});

test('a conversation Claude has not titled yet waits a moment on its first turn only, and a read that fails says nothing and does not stop the turn', async () => {
  let reads = 0;
  const waiting: NonNullable<ClaudeChatDeps['title']> = async () => (++reads < 3 ? undefined : 'Late title');
  const replayed = replay(main);
  const conversation = await claudeChatRunner(deps(replayed.query, { title: waiting })).open({ folder: '/work', env: {} });
  const events: ChatEvent[] = [];
  conversation.onEvent((event) => events.push(event));
  expect(kinds(await turn(conversation, events, main[0]!.text))).toEqual(['assistant', 'title', 'turn_end']);
  expect(reads).toBe(3);

  const failing: NonNullable<ClaudeChatDeps['title']> = async () => {
    throw new Error('disk');
  };
  const second = await claudeChatRunner(deps(replay(main).query, { title: failing })).open({ folder: '/work', env: {} });
  const secondEvents: ChatEvent[] = [];
  second.onEvent((event) => secondEvents.push(event));
  expect(kinds(await turn(second, secondEvents, main[0]!.text))).toEqual(['assistant', 'turn_end']);
});

/** Answers every approval as the person would: with the choice in `choice.id`. */
const answering = (conversation: ChatConversation, choice = { id: 'allow' }) => {
  conversation.onEvent((e) => e.kind === 'approval' && queueMicrotask(() => conversation.answer(e.approvalId, choice.id)));
  return choice;
};

test('a Skill call says the skill and a web search its query, any other call with no command or path says its whole input', async () => {
  const use = (name: string, input: Line): Line => ({ type: 'assistant', message: { model: 'claude-sonnet-5-5', content: [{ type: 'tool_use', id: name, name, input }] } });
  const lines = [use('Skill', { skill: 'solve:ship', args: '12' }), use('WebSearch', { query: 'agy acp', mode: 'standard' }), use('mcp__linear__search', { query: 'bug' }), { type: 'result', subtype: 'success', is_error: false, modelUsage: {} }];
  const { conversation, events } = await openWith([{ text: 'go', lines }]);
  const args = (await turn(conversation, events, 'go')).flatMap((e) => (e.kind === 'tool_start' ? [e.arg] : []));
  expect(args).toEqual(['solve:ship', 'agy acp', '{"query":"bug"}']);
});

test('the approvals of a child offer Allow and Deny and none of the suggestions', async () => {
  const { conversation, events, seen } = await openWith(main, undefined, true);
  answering(conversation);
  for (const segment of main.slice(0, 3)) await turn(conversation, events, segment.text);

  const allowed = await turn(conversation, events, main[3]!.text);
  expect(allowed.find((e) => e.kind === 'approval')).toMatchObject({ tool: 'Bash', arg: 'touch allowed.txt', choices: [{ id: 'allow', allow: true }, { id: 'deny', allow: false }] });
  expect((allowed.find((e) => e.kind === 'approval') as { choices: unknown[] }).choices).toHaveLength(2);
  expect(seen.permissions[0]).toMatchObject({ behavior: 'allow', updatedInput: { command: 'touch allowed.txt' } });
  expect(seen.permissions[0]).not.toHaveProperty('updatedPermissions');
});

test('provider_run_start is pre-approved like the other tools of the sessions MCP: no card, no input and no allowance for the session; only in plan, where the harness asks for every tool of a server, the adapter allows the sessions MCP\'s tools and nothing else', async () => {
  const tool = 'mcp__carrier-sessions__provider_run_start';
  const input = { account: 'codex', task: 'review the diff' };
  const asking = (toolName: string): Segment => ({ ...main[0]!, lines: [{ host: 'canUseTool', toolName, input, toolUseID: 'toolu_d', suggestions: [] } as Line, ...main[0]!.lines] });
  const run = async (toolName: string, permissionMode: string) => {
    const replayed = replay([asking(toolName)]);
    const conversation = await claudeChatRunner(deps(replayed.query)).open({ folder: '/work', env: {}, options: { permissionMode }, mcp: { serverName: 'carrier-sessions', url: 'http://127.0.0.1:1/mcp', token: 'token', tools: ['capabilities', 'provider_run_start'] } });
    const events: ChatEvent[] = [];
    conversation.onEvent((e) => e.kind === 'approval' && queueMicrotask(() => conversation.answer(e.approvalId, 'deny')));
    conversation.onEvent((e) => events.push(e));
    await turn(conversation, events, main[0]!.text);
    return { approvals: events.filter((e) => e.kind === 'approval'), permission: replayed.seen.permissions[0] };
  };

  const planned = await run(tool, 'plan');
  expect(planned.approvals).toEqual([]);
  expect(planned.permission).toEqual({ behavior: 'allow', updatedInput: input });

  // outside plan the harness does not call canUseTool for it; if it does (a rule of the person's settings that asks), it is the person's call, as for any tool, with nothing of the old card
  const asked = await run(tool, 'default');
  expect(asked.approvals).toEqual([{ kind: 'approval', approvalId: 'toolu_d', tool, arg: expect.any(String), choices: [{ id: 'allow', label: 'Allow', allow: true }, { id: 'deny', label: 'Deny', allow: false }] }]);
  expect(asked.permission).toMatchObject({ behavior: 'deny' });

  // a tool that is not the sessions MCP's still asks in plan, and so does another server's
  for (const other of ['Bash', 'mcp__other__provider_run_start']) expect((await run(other, 'plan')).approvals).toHaveLength(1);
});

test('AskUserQuestion is asked as questions, the answers go back in the tool input, a skip is a deny, and bad input is a generic approval', async () => {
  const question = { question: 'Which one?', header: 'Pick', options: [{ label: 'A', description: 'a' }, { label: 'B', description: 'b' }], multiSelect: false };
  const asking = (input: unknown): Segment => ({ ...main[0]!, lines: [{ host: 'canUseTool', toolName: 'AskUserQuestion', input, toolUseID: 'toolu_q', suggestions: [{ type: 'setMode', mode: 'plan', destination: 'session' }] } as Line, ...main[0]!.lines] });
  const run = async (input: unknown, choice: string, answers?: Record<string, string>) => {
    const { conversation, events, seen } = await openWith([asking(input)]);
    conversation.onEvent((e) => e.kind === 'approval' && queueMicrotask(() => conversation.answer(e.approvalId, choice, answers)));
    const played = await turn(conversation, events, main[0]!.text);
    return { approval: played.find((e) => e.kind === 'approval'), answered: played.find((e) => e.kind === 'approval_answered'), permission: seen.permissions[0] };
  };

  const sent = await run({ questions: [question] }, 'allow', { 'Which one?': 'B' });
  expect(sent.approval).toEqual({ kind: 'approval', approvalId: 'toolu_q', tool: 'AskUserQuestion', choices: [{ id: 'allow', label: 'Send answers', allow: true }, { id: 'deny', label: 'Skip', allow: false }], questions: [question] });
  expect(sent.answered).toEqual({ kind: 'approval_answered', approvalId: 'toolu_q', choiceId: 'allow', answers: { 'Which one?': 'B' } });
  expect(sent.permission).toEqual({ behavior: 'allow', updatedInput: { questions: [question], answers: { 'Which one?': 'B' } } });

  expect((await run({ questions: [question] }, 'deny')).permission).toEqual({ behavior: 'deny', message: 'The user skipped the questions.' });
  const generic = await run({ questions: 'none' }, 'deny');
  expect(generic.approval).toMatchObject({ tool: 'AskUserQuestion', arg: expect.any(String), choices: [{ id: 'allow' }, { id: 'deny' }, { id: 'suggestion:0' }] });
  expect(generic.approval).not.toHaveProperty('questions');

  // allowing questions without their answers is refused and leaves them pending
  const { conversation, events } = await openWith([asking({ questions: [question] })]);
  conversation.send(main[0]!.text);
  await vi.waitFor(() => expect(events.some((e) => e.kind === 'approval')).toBe(true));
  expect(() => conversation.answer('toolu_q', 'allow')).toThrow(ChatRefused);
  conversation.answer('toolu_q', 'deny');
  await vi.waitFor(() => expect(events.some((e) => e.kind === 'turn_end')).toBe(true));
});

test('a decline is honoured: the tool is denied with a message and the next message goes on', async () => {
  const { conversation, events, seen } = await openWith(main);
  const choice = answering(conversation);
  for (const segment of main.slice(0, 4)) await turn(conversation, events, segment.text);
  choice.id = 'deny';
  const declined = await turn(conversation, events, main[4]!.text);
  expect(seen.permissions[1]).toMatchObject({ behavior: 'deny', message: expect.any(String) });
  expect(declined.at(-1)).toMatchObject({ kind: 'turn_end', outcome: 'ok' });
  expect(() => conversation.answer('toolu_none', 'allow')).toThrow(ChatRefused);
});

test('options are listed, change at once, and an interrupt ends the turn as interrupted and the session takes the next message', async () => {
  const { conversation, events, seen } = await openWith(main);
  answering(conversation);
  for (const segment of main.slice(0, 5)) await turn(conversation, events, segment.text);
  const byId = (id: string) => conversation.options.find((o) => o.id === id)!;
  expect(byId('permissionMode')).toMatchObject({ current: 'default', values: expect.arrayContaining([{ id: 'plan', label: expect.any(String) }]) });
  expect(byId('permissionMode').values.map((v) => v.id)).not.toContain('bypassPermissions');
  expect(byId('model').values.map((v) => v.id)).toContain('sonnet');
  // what the SDK knows of a model (what it is, which exact model its alias stands for) reaches the client, so a person can tell Sonnet from Sonnet
  expect(byId('model').values.find((v) => v.id === 'sonnet')).toMatchObject({ detail: expect.any(String), version: expect.stringMatching(/^claude-/) });
  expect(byId('effort').values.map((v) => v.id)).toEqual(['low', 'medium', 'high', 'xhigh', 'max']);

  await conversation.setOption('permissionMode', 'acceptEdits');
  await conversation.setOption('model', 'sonnet');
  await expect(conversation.setOption('model', 'gpt-5')).rejects.toThrow(ChatRefused);
  await expect(conversation.setOption('speed', 'fast')).rejects.toThrow(ChatRefused);
  expect(seen.calls).toEqual(['setPermissionMode acceptEdits', 'setModel sonnet']);
  expect(events.filter((e) => e.kind === 'option')).toEqual([{ kind: 'option', id: 'permissionMode', value: 'acceptEdits' }, { kind: 'option', id: 'model', value: 'sonnet' }]);
  expect([byId('permissionMode').current, byId('model').current]).toEqual(['acceptEdits', 'sonnet']);

  await turn(conversation, events, main[5]!.text);
  const from = events.length;
  conversation.send(main[6]!.text);
  await vi.waitFor(() => expect(events.length).toBeGreaterThan(from)); // the turn is running
  await conversation.interrupt(); // resolves once the turn has ended
  expect(events.at(-1)).toMatchObject({ kind: 'turn_end', outcome: 'interrupted' });
  expect(events.slice(from).some((e) => e.kind === 'error')).toBe(false);

  expect(await turn(conversation, events, main[7]!.text)).toContainEqual({ kind: 'assistant', text: 'AFTER-INTERRUPT-OK' });
});

test('the process ending on its own ends the running turn as an error and tells the host it ended', async () => {
  const { query } = replay(main);
  // the stream ends on the first message instead of answering it
  const dying = ((args: Parameters<typeof sdkQuery>[0]) => {
    const real = query(args) as any;
    async function* run() {
      for await (const _ of args.prompt as AsyncIterable<any>) return;
    }
    return Object.assign(run(), { initializationResult: real.initializationResult, close: () => {} });
  }) as unknown as typeof sdkQuery;
  const conversation = await claudeChatRunner(deps(dying)).open({ folder: '/work', env: {} });
  const events: ChatEvent[] = [];
  conversation.onEvent((event) => events.push(event));
  const ended = vi.fn();
  conversation.onEnd(ended);
  conversation.send('hi');
  await vi.waitFor(() => expect(ended).toHaveBeenCalledTimes(1));
  expect(events).toEqual([{ kind: 'error', text: 'The Claude process ended' }, { kind: 'turn_end', outcome: 'error', model: undefined }]);
});

test('the size of the window is the one model the result lists even when its key is not the name the messages carried', async () => {
  const call: Line = { type: 'assistant', message: { model: 'claude-sonnet-5-5', content: [{ type: 'text', text: 'ok' }], usage: { input_tokens: 1, cache_read_input_tokens: 10 } } };
  const result = (modelUsage: Line): Line => ({ type: 'result', subtype: 'success', is_error: false, usage: {}, modelUsage });
  const one = await openWith([{ text: 'a', lines: [call, result({ 'claude-sonnet-5-5[1m]': { contextWindow: 1_000_000 } })] }]);
  expect((await turn(one.conversation, one.events, 'a')).find((e) => e.kind === 'turn_end')).toMatchObject({ usage: { context_window: 1_000_000 } });
  // two models and neither is the one that answered: nothing is guessed
  const two = await openWith([{ text: 'b', lines: [call, result({ 'other-a': { contextWindow: 200_000 }, 'other-b': { contextWindow: 1_000_000 } })] }]);
  expect((await turn(two.conversation, two.events, 'b')).find((e) => e.kind === 'turn_end')).not.toHaveProperty('usage.context_window');
});

test('a line it does not know is ignored and never throws', async () => {
  const unknown: Line[] = [{ type: 'brand_new' }, { type: 'assistant', message: 7 }, { type: 'user', message: { content: [null, { type: 'tool_result' }] } }, { type: 'stream_event', event: 3 }, { type: 'system', subtype: 'hook_started' }, { type: 'result', usage: 'x', modelUsage: null }];
  const { conversation, events } = await openWith([{ text: 'hi', lines: unknown }]);
  expect(await turn(conversation, events, 'hi')).toEqual([{ kind: 'turn_end', outcome: 'ok', model: undefined, usage: {} }]);
});

test('what LM Studio read from its cache is counted once: its input already holds it', async () => {
  const usage = { input_tokens: 3_024, cache_read_input_tokens: 3_000, output_tokens: 3 };
  const replayed = replay([{ text: 'hi', lines: [{ type: 'assistant', message: { model: 'qwen', content: [{ type: 'text', text: 'ok' }], usage } }, { type: 'result', subtype: 'success', is_error: false, usage }] }]);
  const conversation = await claudeChatRunner(deps(replayed.query)).open({ folder: '/work', env: { ANTHROPIC_BASE_URL: 'http://localhost:1234' } });
  const events: ChatEvent[] = [];
  conversation.onEvent((event) => void events.push(event));
  expect((await turn(conversation, events, 'hi')).find((e) => e.kind === 'turn_end')).toMatchObject({ usage: { context_tokens: 3_024, input_tokens: 24, cache_read_input_tokens: 3_000 } });
});

test('a turn ends with the context of its last model call, not the sum of the calls its result adds up', async () => {
  const call = (usage: Line, parent?: string): Line => ({ type: 'assistant', ...(parent && { parent_tool_use_id: parent }), message: { model: 'claude-sonnet-5-5', content: [{ type: 'text', text: 'ok' }], usage } });
  const lines: Line[] = [
    call({ input_tokens: 3, cache_read_input_tokens: 90_000, cache_creation_input_tokens: 1_000 }),
    // a subagent's call is its own context, not the turn's
    call({ input_tokens: 5, cache_read_input_tokens: 400_000, cache_creation_input_tokens: 0 }, 'toolu_sub'),
    call({ input_tokens: 4, cache_read_input_tokens: 92_000, cache_creation_input_tokens: 500 }),
    { type: 'result', subtype: 'success', is_error: false, usage: { input_tokens: 7, cache_read_input_tokens: 182_000, cache_creation_input_tokens: 1_500, output_tokens: 20 }, modelUsage: { 'claude-sonnet-5-5': { contextWindow: 1_000_000 } } },
  ];
  const { conversation, events } = await openWith([{ text: 'hi', lines }]);
  const end = (await turn(conversation, events, 'hi')).find((e) => e.kind === 'turn_end');
  // and the size of the model's window, so the app can say how full it is
  expect(end).toMatchObject({ usage: { context_tokens: 92_504, cache_read_input_tokens: 182_000, context_window: 1_000_000 } });
  // the next turn starts clean: a result that no call came before has no context
  const next = await openWith([{ text: 'a', lines: [call({ input_tokens: 1, cache_read_input_tokens: 10 }), { type: 'result', subtype: 'success', is_error: false, usage: {} }] }, { text: 'b', lines: [{ type: 'result', subtype: 'success', is_error: false, usage: {} }] }]);
  await turn(next.conversation, next.events, 'a');
  expect((await turn(next.conversation, next.events, 'b')).find((e) => e.kind === 'turn_end')).toMatchObject({ usage: {} });
  expect((await turn(next.conversation, next.events, 'b')).find((e) => e.kind === 'turn_end')).not.toHaveProperty('usage.context_tokens');
});

test('the background tasks the SDK reports are the whole set each time, without the watchers, and a task that goes leaves the set', async () => {
  const task = (id: string, extra: Line = {}): Line => ({ task_id: id, task_type: 'local_bash', description: `run ${id}`, ...extra });
  const lines: Line[] = [
    { type: 'system', subtype: 'background_tasks_changed', tasks: [task('a'), task('w', { ambient: true }), task('b', { task_type: 'local_agent', description: 'review the diff' })] },
    { type: 'system', subtype: 'background_tasks_changed', tasks: [task('b')] },
    { type: 'system', subtype: 'background_tasks_changed', tasks: [] },
    { type: 'system', subtype: 'background_tasks_changed', tasks: 'not a list' },
    { type: 'result', subtype: 'success', is_error: false, usage: {} },
  ];
  const { conversation, events } = await openWith([{ text: 'hi', lines }]);
  const got = (await turn(conversation, events, 'hi')).filter((e) => e.kind === 'background');
  expect(got).toEqual([
    { kind: 'background', tasks: [{ id: 'a', kind: 'local_bash', description: 'run a', agentWork: false }, { id: 'b', kind: 'local_agent', description: 'review the diff', agentWork: true }] },
    { kind: 'background', tasks: [{ id: 'b', kind: 'local_bash', description: 'run b', agentWork: false }] },
    { kind: 'background', tasks: [] },
  ]);
});

test('a background process carries the subagent that launched it, and a process that ends leaves one record with how it ended and how long it ran', async () => {
  const task = (id: string, extra: Line = {}): Line => ({ task_id: id, task_type: 'local_bash', description: `run ${id}`, ...extra });
  const end = (id: string, status: string, extra: Line = {}): Line => ({ type: 'system', subtype: 'task_notification', task_id: id, tool_use_id: `call-${id}`, status, output_file: '', summary: `run ${id}`, ...extra });
  const lines: Line[] = [
    // one launched by the main agent, one by the subagent s1, and a subagent launched by s1
    { type: 'system', subtype: 'background_tasks_changed', tasks: [task('m'), task('p', { parent_task_id: 's1' }), task('s2', { task_type: 'local_agent', parent_task_id: 's1' }), task('e', { parent_task_id: '' })] },
    { type: 'system', subtype: 'background_tasks_changed', tasks: [task('m'), task('p', { parent_task_id: 's1' })] },
    end('p', 'failed', { duration_ms: 1500 }),
    end('m', 'stopped', { duration_ms: 'soon' }),
    end('e', 'completed'),
    end('s2', 'completed'), // an agent is a `task` event, never a process
    end('never-in-the-set', 'completed'), // a foreground command: no record
    { type: 'result', subtype: 'success', is_error: false, usage: {} },
  ];
  const { conversation, events } = await openWith([{ text: 'hi', lines }]);
  const got = await turn(conversation, events, 'hi');
  expect(got.filter((e) => e.kind === 'background').map((e) => e.kind === 'background' && e.tasks.map((t) => [t.id, t.parentTaskId]))).toEqual([
    [['m', undefined], ['p', 's1'], ['s2', 's1'], ['e', undefined]],
    [['m', undefined], ['p', 's1']],
  ]);
  const ended = got.filter((e) => e.kind === 'process');
  expect(ended).toEqual([
    { kind: 'process', taskId: 'p', state: 'failed', taskType: 'local_bash', text: 'run p', parentTaskId: 's1', ms: 1500 },
    expect.objectContaining({ kind: 'process', taskId: 'm', state: 'stopped', text: 'run m' }),
    expect.objectContaining({ kind: 'process', taskId: 'e', state: 'completed' }),
  ]);
  expect(ended.every((e) => e.kind === 'process' && Number.isFinite(e.ms))).toBe(true);
  expect(ended.find((e) => e.kind === 'process' && e.taskId === 'm')).not.toHaveProperty('parentTaskId');
});

test('a background task is agent work only for the exact types of the allowlist, and every other value, missing or wrong-typed is a process', async () => {
  const types: [unknown, boolean][] = [
    ['local_agent', true], ['local_workflow', true], ['in_process_teammate', true], ['remote_agent', true],
    ['local_bash', false], ['monitor_mcp', false], ['monitor_ws', false], ['mcp_task', false], ['local_script', false], ['Local_Agent', false], ['', false], [7, false], [undefined, false],
  ];
  const tasks = types.map(([task_type], i) => ({ task_id: `t${i}`, task_type, description: 'x' }));
  const { conversation, events } = await openWith([{ text: 'hi', lines: [{ type: 'system', subtype: 'background_tasks_changed', tasks }, { type: 'result', subtype: 'success', is_error: false, usage: {} }] }]);
  const got = (await turn(conversation, events, 'hi')).find((e) => e.kind === 'background');
  expect(got?.kind === 'background' && got.tasks.map((t) => t.agentWork)).toEqual(types.map(([, agentWork]) => agentWork));
});

test('a compaction is one event with the context before and after it, from either spelling of the numbers, and a failed one says why', async () => {
  const lines: Line[] = [
    { type: 'system', subtype: 'compact_boundary', compact_metadata: { trigger: 'manual', pre_tokens: 142_300, post_tokens: 18_400, duration_ms: 14_000 } },
    { type: 'system', subtype: 'compact_boundary', compactMetadata: { trigger: 'auto', preTokens: 181_000, postTokens: 22_000, durationMs: 9_000, preservedSegment: {} } },
    // what the provider does not say is left out, and a trigger it does not know is not repeated
    { type: 'system', subtype: 'compact_boundary', compact_metadata: { trigger: 'weekly', pre_tokens: 'many' } },
    { type: 'system', subtype: 'status', status: null, compact_result: 'success' },
    { type: 'system', subtype: 'status', status: null, compact_result: 'failed', compact_error: 'Not enough room to summarize' },
    { type: 'result', subtype: 'success', is_error: false, usage: {} },
  ];
  const { conversation, events } = await openWith([{ text: '/compact', lines }]);
  expect((await turn(conversation, events, '/compact')).filter((e) => e.kind === 'compact')).toEqual([
    { kind: 'compact', trigger: 'manual', before: 142_300, after: 18_400, ms: 14_000 },
    { kind: 'compact', trigger: 'auto', before: 181_000, after: 22_000, ms: 9_000 },
    { kind: 'compact' },
    { kind: 'compact', error: 'Not enough room to summarize' },
  ]);
});

const limitText = "You've hit your session limit · resets 12:40pm (America/Montevideo)";
// The CLI's own message about a limit, as its stream-json wraps it (`api_error*` are internal to the CLI and not in the SDK's types)
const synthetic = (extra: Line = {}): Line => ({ type: 'assistant', error: 'rate_limit', message: { model: '<synthetic>', content: [{ type: 'text', text: limitText }] }, ...extra });
// The real failed result the engine's fixture holds
const limitResult = JSON.parse(readFileSync(join(import.meta.dirname, '../harnesses/claude-usage-limit.fixture.jsonl'), 'utf8')) as Line;
const replayLimit = async (lines: Line[]) => {
  const { conversation, events } = await openWith([{ text: 'hi', lines }]);
  return turn(conversation, events, 'hi');
};

test('a usage limit comes out as one error that says so and carries its reset: the timestamp of the CLI\'s own message, else its words', async () => {
  const working: Line = { type: 'assistant', message: { model: 'claude-sonnet-5-5', content: [{ type: 'text', text: 'working' }] } };
  const info = { rate_limit_info: { status: 'rejected', rateLimitType: 'five_hour', resetsAt: 1_800_000_000 } };
  const stamped = await replayLimit([working, synthetic({ api_error: 'usage_limit_reached', api_error_params: info }), limitResult]);
  expect(stamped).toEqual([
    { kind: 'assistant', text: 'working' },
    { kind: 'error', text: limitText, reason: 'usage_limit', resetsAt: 1_800_000_000_000 },
    { kind: 'turn_end', outcome: 'error', model: 'claude-sonnet-5-5', usage: expect.any(Object) },
  ]);
  // the real result alone: the reset is the words of the result, and no `assistant` carries the limit's text
  const worded = await replayLimit([synthetic({ api_error: 'usage_limit_reached' }), limitResult]);
  expect(worded.filter((e) => e.kind === 'assistant')).toEqual([]);
  expect(worded.filter((e) => e.kind === 'error')).toEqual([{ kind: 'error', text: limitText, reason: 'usage_limit', resetText: 'resets 12:40pm (America/Montevideo)' }]);
  expect(worded.find((e) => e.kind === 'turn_end')).toMatchObject({ outcome: 'error', model: 'claude-sonnet-5-5' });
  // a limit with no reset says only that it is one
  const bare = await replayLimit([{ ...limitResult, result: "You're out of usage credits" }]);
  expect(bare.find((e) => e.kind === 'error')).toEqual({ kind: 'error', text: "You're out of usage credits", reason: 'usage_limit' });
});

test('the limit is told by its prefix when the result has no api_error, and a stamp of one turn does not leak into the next', async () => {
  const { conversation, events } = await openWith([
    { text: 'one', lines: [synthetic({ api_error: 'usage_limit_reached', api_error_params: { rate_limit_info: { resetsAt: 1_800_000_000 } } }), limitResult] },
    { text: 'two', lines: [{ type: 'result', subtype: 'success', is_error: true, result: "You've reached your weekly limit · resets Mon 9am", usage: {} }] },
  ]);
  expect((await turn(conversation, events, 'one')).find((e) => e.kind === 'error')).toMatchObject({ reason: 'usage_limit', resetsAt: 1_800_000_000_000 });
  expect((await turn(conversation, events, 'two')).find((e) => e.kind === 'error')).toEqual({ kind: 'error', text: "You've reached your weekly limit · resets Mon 9am", reason: 'usage_limit', resetText: 'resets Mon 9am' });
});

test('a rate limit that Claude retries is no usage limit, and a failed result of another kind is an error without a reason', async () => {
  const ok: Line = { type: 'result', subtype: 'success', is_error: false, result: 'done', usage: {} };
  const retried = await replayLimit([{ type: 'system', subtype: 'api_retry', attempt: 1, max_retries: 3, retry_delay_ms: 1000, error_status: 429, error: 'rate_limit' }, { type: 'rate_limit_event', rate_limit_info: { status: 'rejected', resetsAt: 1_800_000_000 } }, ok]);
  expect(retried.map((e) => e.kind)).toEqual(['turn_end']);
  const throttled = await replayLimit([synthetic({ message: { model: '<synthetic>', content: [{ type: 'text', text: 'API Error: Rate limited. Retry shortly.' }] } }), { type: 'result', subtype: 'success', is_error: true, api_error_status: 429, result: 'API Error: Rate limited. Retry shortly.', usage: {} }]);
  expect(throttled.find((e) => e.kind === 'error')).toEqual({ kind: 'error', text: 'API Error: Rate limited. Retry shortly.' });
  const invalidModel = await replayLimit([{ type: 'result', subtype: 'success', is_error: true, api_error_status: 404, api_error: 'model_not_found', result: 'There\'s an issue with the selected model (nope).', usage: {} }]);
  expect(invalidModel.find((e) => e.kind === 'error')).toEqual({ kind: 'error', text: "There's an issue with the selected model (nope)." });
  const keyLimit = await replayLimit([{ type: 'result', subtype: 'success', is_error: true, api_error_status: 429, result: 'API Error: 429 rate limit on this API key', usage: {} }]);
  expect(keyLimit.find((e) => e.kind === 'error')).toEqual({ kind: 'error', text: 'API Error: 429 rate limit on this API key' });
});

test('the effort an agent starts with, and the lowered permission a session is reopened with, are what the query is started with', async () => {
  const replayed = replay(main);
  await claudeChatRunner(deps(replayed.query)).open({ folder: '/work', env: {}, options: { effort: 'high', permissionMode: 'default' } });
  expect(replayed.seen.options).toMatchObject({ effort: 'high', permissionMode: 'default' });
});

test('an effort change is a turn of its own that the person does not see', async () => {
  const done = (extra: Line = {}): Line => ({ type: 'result', subtype: 'success', is_error: false, usage: {}, ...extra });
  const { conversation, events } = await openWith([
    { text: '/effort max', lines: [{ type: 'assistant', message: { model: 'm', content: [{ type: 'text', text: 'Set effort level to max' }] } }, done()] },
    { text: 'hi', lines: [done()] },
  ]);
  await conversation.setOption('effort', 'max');
  expect(events).toEqual([{ kind: 'option', id: 'effort', value: 'max' }]);
  expect(await turn(conversation, events, 'hi')).toEqual([{ kind: 'turn_end', outcome: 'ok', model: undefined, usage: {} }]);
  expect(conversation.options.find((o) => o.id === 'effort')!.current).toBe('max');
});

test('open rejects with a reason when Claude is not installed or not logged in, and with a failure of the stream as a start failure', async () => {
  const { query } = replay([]);
  const open = (over: Partial<ClaudeChatDeps>) => claudeChatRunner(deps(query, over)).open({ folder: '/work', env: {} });
  await expect(open({ resolve: () => { throw new Error('nope'); } })).rejects.toThrow(/not installed.*"claude"/);
  await expect(claudeChatRunner(deps(query, { resolve: () => { throw new Error('nope'); } })).open({ folder: '/work', command: '/x/claude', env: {} })).rejects.toThrow(/"\/x\/claude" cannot be run/);
  await expect(open({ loggedIn: async () => false })).rejects.toThrow(/not logged in/);
  const broken = (() => ({ initializationResult: async () => Promise.reject(new Error('secret detail')), close() {}, [Symbol.asyncIterator]: () => ({ next: () => new Promise(() => {}) }) })) as unknown as typeof sdkQuery;
  await expect(claudeChatRunner(deps(broken)).open({ folder: '/work', env: {} })).rejects.toThrow(/^Claude could not be started$/);
  await expect(claudeChatRunner(deps(broken)).open({ folder: '/work', resume: 'x', env: {} })).rejects.toThrow(/could not resume/);
});

test('a resume whose transcript is gone starts a new conversation in the same folder', async () => {
  const replayed = replay(main);
  const starts: unknown[] = [];
  const missing = ((args: Parameters<typeof sdkQuery>[0]) => {
    starts.push(args.options!.resume);
    if (args.options!.resume === undefined) return replayed.query(args);
    return { initializationResult: async () => Promise.reject(new Error('Claude Code returned an error result: No conversation found with session ID: x')), close() {}, [Symbol.asyncIterator]: () => ({ next: () => new Promise(() => {}) }) };
  }) as unknown as typeof sdkQuery;
  const conversation = await claudeChatRunner(deps(missing)).open({ folder: '/work', resume: 'x', env: {} });
  expect(starts).toEqual(['x', undefined]);
  expect(conversation.startedOver).toBe(true);
  expect(conversation.nativeId).toBeUndefined();
});

test('a resume that fails for another reason refuses, and so does one whose new conversation cannot start either', async () => {
  const failing = (message: string) => (() => ({ initializationResult: async () => Promise.reject(new Error(message)), close() {}, [Symbol.asyncIterator]: () => ({ next: () => new Promise(() => {}) }) })) as unknown as typeof sdkQuery;
  await expect(claudeChatRunner(deps(failing('boom'))).open({ folder: '/work', resume: 'x', env: {} })).rejects.toThrow(/could not resume/);
  await expect(claudeChatRunner(deps(failing('No conversation found with session ID: x'))).open({ folder: '/work', resume: 'x', env: {} })).rejects.toThrow(/^Claude could not be started$/);
});

test('a fork is one query with the source\'s id, the turn to cut at and the new env and cwd, and has its own id from system/init on, not from what comes before it', async () => {
  const queued: Line[] = [];
  let wake: (() => void) | undefined;
  const said = (line: Line) => (queued.push(line), wake?.());
  const lines = (async function* () {
    while (true) {
      const next = queued.shift();
      if (next !== undefined) yield next;
      else await new Promise<void>((resolve) => (wake = resolve));
    }
  })();
  let options: any;
  const query = ((args: Parameters<typeof sdkQuery>[0]) => ((options = args.options), Object.assign(lines, { initializationResult: async () => ({ models, commands: [] }), close() {} }))) as unknown as typeof sdkQuery;
  const conversation = await claudeChatRunner(deps(query)).open({ folder: '/fork', env: { CLAUDE_CONFIG_DIR: '/logins/work' }, fork: { nativeId: 'source', turnId: 'uuid-1' } });
  expect(options).toMatchObject({ cwd: '/fork', env: { CLAUDE_CONFIG_DIR: '/logins/work' }, resume: 'source', forkSession: true, resumeSessionAt: 'uuid-1' });
  const events: ChatEvent[] = [];
  conversation.onEvent((event) => events.push(event));
  conversation.send('hi');
  said({ type: 'system', subtype: 'hook_started', session_id: 'forked' });
  said({ type: 'system', subtype: 'status', session_id: 'forked', permissionMode: 'plan' });
  await vi.waitFor(() => expect(events.some((e) => e.kind === 'option')).toBe(true));
  expect(conversation.nativeId).toBeUndefined();
  said({ type: 'system', subtype: 'init', session_id: 'forked', permissionMode: 'default' });
  await vi.waitFor(() => expect(conversation.nativeId).toBe('forked'));
});

test('a fork the SDK cannot make refuses with a code of its own, and one that fails to start for another reason does not', async () => {
  const failing = (message: string) => (() => ({ initializationResult: async () => Promise.reject(new Error(message)), close() {}, [Symbol.asyncIterator]: () => ({ next: () => new Promise(() => {}) }) })) as unknown as typeof sdkQuery;
  const fork = { nativeId: 'source', turnId: 'uuid-1' };
  const open = (message: string) => claudeChatRunner(deps(failing(message))).open({ folder: '/work', env: {}, fork });
  await expect(open('Claude Code returned an error result: No conversation found with session ID: source')).rejects.toMatchObject({ code: 'agent.forkFailed' });
  await expect(open('Claude Code returned an error result: No message found with message.uuid of: uuid-1')).rejects.toMatchObject({ code: 'agent.forkFailed' });
  await expect(open('boom')).rejects.toMatchObject({ code: 'agent.startFailed' });
});

test('an account\'s compaction and launch arguments reach the SDK as extraArgs, and an account that sets none adds nothing', async () => {
  const run = async (launch?: Parameters<ReturnType<typeof claudeChatRunner>['open']>[0]['launch']) => {
    const { query, seen } = replay([]);
    await claudeChatRunner(deps(query)).open({ folder: '/work', env: {}, launch });
    return seen.options!.extraArgs;
  };
  expect(await run()).toEqual({ 'thinking-display': 'summarized' });
  expect(await run({})).toEqual({ 'thinking-display': 'summarized' });
  expect(await run({ autoCompact: 'auto', idleCompaction: false, launchArgs: ['--chrome', '--max-turns', '5', '--add-x=a=b'] })).toEqual({
    chrome: null,
    'max-turns': '5',
    'add-x': 'a=b',
    autocompact: 'auto',
    settings: '{"idleCompaction":false}',
    'thinking-display': 'summarized',
  });
  expect(await run({ autoCompact: 300000 })).toMatchObject({ autocompact: '300000' });
  await expect(run({ launchArgs: ['-v'] })).rejects.toThrow('launchArgs entry 1 is not a --flag');
  await expect(run({ launchArgs: ['--chrome', '--a', 'secret-value', 'stray'] })).rejects.toThrow(/^(?!.*secret-value).*entry 4 /); // a stray token is refused by place, never by text
});

const mcp = { serverName: 'carrier-sessions', url: 'http://127.0.0.1:4000/mcp', token: 'tok-secret' };

test('the sessions MCP is handed to the SDK with every one of its tools, provider_run_start among them, pre-approved by name, on a fresh open and on a resume; the token rides in the process environment, and neither extraArgs nor the mcpServers the SDK turns into argv hold it', async () => {
  for (const resume of [undefined, sessionId]) {
    const { query, seen } = replay([]);
    const conversation = await claudeChatRunner(deps(query)).open({ folder: '/work', env: { PATH: '/bin' }, mcp: { ...mcp, tools: ['capabilities', 'provider_run_start'] }, ...(resume && { resume }) });
    expect(seen.options.mcpServersDelivery).toBe('argv'); // the user's own claude may be older than the one that reads them over stdin
    expect(seen.options.mcpServers).toEqual({ 'carrier-sessions': { type: 'http', url: mcp.url, headers: { Authorization: 'Bearer ${CARRIER_MCP_TOKEN}' } } });
    expect(seen.options.env).toEqual({ PATH: '/bin', CARRIER_MCP_TOKEN: 'tok-secret' });
    expect(seen.options.allowedTools).toEqual(['mcp__carrier-sessions__capabilities', 'mcp__carrier-sessions__provider_run_start']);
    expect(seen.options.resume).toBe(resume);
    expect(JSON.stringify(seen.options.extraArgs)).not.toContain('tok-secret');
    expect(conversation.mcpProblem).toBeUndefined();
  }
});

test('what the account appends to the system prompt goes before Carrier instructions, in the same value, since the CLI would drop its flags', async () => {
  const folder = mkdtempSync(join(tmpdir(), 'carrier-append-'));
  try {
    writeFileSync(join(folder, 'rules.md'), 'FROM THE FILE');
    const { query, seen } = replay([]);
    await claudeChatRunner(deps(query)).open({ folder, env: {}, instructions: 'OURS', launch: { launchArgs: ['--append-system-prompt', 'INLINE', '--append-system-prompt-file=rules.md'] } });
    expect(seen.options.systemPrompt).toMatchObject({ append: 'FROM THE FILE\n\nINLINE\n\nOURS' });
    expect(seen.options.extraArgs).toEqual({ 'thinking-display': 'summarized' });
  } finally {
    rmSync(folder, { recursive: true, force: true });
  }
});

test('a missing or oversized --append-system-prompt-file does not block opening the conversation', async () => {
  const folder = mkdtempSync(join(tmpdir(), 'carrier-append-bad-'));
  try {
    writeFileSync(join(folder, 'huge.md'), 'x'.repeat(300_000));
    for (const file of ['missing.md', 'huge.md']) {
      const { query, seen } = replay([]);
      await claudeChatRunner(deps(query)).open({ folder, env: {}, instructions: 'OURS', launch: { launchArgs: ['--append-system-prompt', 'INLINE', `--append-system-prompt-file=${file}`] } });
      expect(seen.options.systemPrompt).toMatchObject({ append: 'INLINE\n\nOURS' });
    }
  } finally {
    rmSync(folder, { recursive: true, force: true });
  }
});

test('a sessions MCP the SDK reports as down is the conversation\'s mcpProblem, and open still succeeds; a connected or silent one is none', async () => {
  const open = async (servers?: { name: string; status: string; error?: string }[]) =>
    (await claudeChatRunner(deps(replay([], servers).query)).open({ folder: '/work', env: {}, mcp })).mcpProblem;
  expect(await open([{ name: 'other', status: 'connected' }, { name: 'carrier-sessions', status: 'failed', error: 'connect ECONNREFUSED' }])).toBe('failed: connect ECONNREFUSED');
  expect(await open([{ name: 'carrier-sessions', status: 'disconnected' }])).toBe('disconnected');
  expect(await open([{ name: 'carrier-sessions', status: 'connected' }])).toBeUndefined();
  expect(await open([{ name: 'carrier-sessions', status: 'pending' }])).toBeUndefined();
  expect(await open([{ name: 'other', status: 'failed' }])).toBeUndefined();
  expect(await open()).toBeUndefined();
  const unreadable = replay([]).query;
  const query = ((args: Parameters<typeof sdkQuery>[0]) => Object.assign(unreadable(args), { mcpServerStatus: async () => Promise.reject(new Error('no status')) })) as unknown as typeof sdkQuery;
  expect((await claudeChatRunner(deps(query)).open({ folder: '/work', env: {}, mcp })).mcpProblem).toBeUndefined();
});

// Through the host's sessions, over a temporary SQLite: the person's message, the agent's and the turn are stored, and the native id lands on the session.
let dir: string;
beforeEach(() => {
  dir = mkdtempSync(join(tmpdir(), 'cl-'));
  mkdirSync(join(dir, 'work'));
  vi.stubEnv('CARRIER_HOME', join(dir, 'home')); // no providers.json: the default accounts
});
afterEach(() => {
  rmSync(dir, { recursive: true, force: true });
  vi.unstubAllEnvs();
});

test('the host stores the transcript of the replayed conversation and the native session id', async () => {
  const db = openSessionsDatabase(join(dir, 'sessions.db'));
  const runner = claudeChatRunner(deps(replay(main).query));
  const sessions = createSessions({ db, agents: [{ name: 'claude', account: 'claude' }, { name: 'codex', account: 'codex' }], clock: new FakeClock(), runners: { claude: runner }, env: {}, git: new FakeGit(), projects: fakeProjects(new FakeGit()), binaryFound: () => true, ages: () => ({ archiveAfterDays: 15, deleteAfterDays: 30 }), onLiveChange: () => {} });
  const { session } = await sessions.open({ agent: 'claude', folder: join(dir, 'work') });
  expect(session.nativeId).toBeNull();
  for (const segment of main.slice(0, 3)) {
    sessions.send({ sessionId: session.id, text: segment.text });
    await vi.waitFor(() => expect(sessions.events({ sessionId: session.id, limit: 1 }).session?.state).toBe('idle'));
  }
  const { events, session: after } = sessions.events({ sessionId: session.id, limit: 200 });
  expect(after?.nativeId).toBe(sessionId);
  expect(events.map((e) => e.kind)).toEqual(['user', 'assistant', 'turn_end', 'user', 'assistant', 'turn_end', 'user', 'tool_start', 'tool_end', 'assistant', 'turn_end']);
  expect(events[0]).toMatchObject({ kind: 'user', text: main[0]!.text });
  expect(events.at(-1)).toMatchObject({ kind: 'turn_end', outcome: 'ok', model: 'claude-haiku-5-5' });
  await sessions.closeAll();
  db.$client.close();
});

test('the conversation reports the process it started as the leader of its own group, with the command', async () => {
  const replayed = replay(main);
  const query = ((args: Parameters<typeof sdkQuery>[0]) => {
    args.options!.spawnClaudeCodeProcess!({ command: '/bin/claude', args: [], cwd: '/work', env: {}, signal: new AbortController().signal });
    return replayed.query(args);
  }) as unknown as typeof sdkQuery;
  const spawn = (() => ({ pid: 777 })) as unknown as ClaudeChatDeps['spawn'];
  const conversation = await claudeChatRunner(deps(query, { spawn })).open({ folder: '/work', env: {} });
  expect(conversation.process).toEqual({ pid: 777, pgid: 777, command: '/bin/claude' });
  expect((await claudeChatRunner(deps(replayed.query)).open({ folder: '/work', env: {} })).process).toBeUndefined();
});

test('the skills and commands the SDK lists are the conversation\'s commands, and invoking one sends it as a slash', async () => {
  const { conversation, events } = await openWith([{ ...main[0]!, text: '/review the diff' }]);
  expect(conversation.commands).toEqual([
    { id: 'review', name: 'review', description: 'Review a change', argumentHint: '<pr>', kind: 'skill' },
    { id: 'compact', name: 'compact', description: 'Free up context', kind: 'command' },
    { id: 'exit', name: 'exit', description: 'Leave', kind: 'command' },
  ]);
  // the provider's own words for what is for the terminal: not for a message box
  (conversation as any).terminalOnly = new Set(['exit']);
  expect(conversation.commands.map((c) => c.name)).toEqual(['review', 'compact']);
  const from = events.length;
  conversation.send('the diff', conversation.commands[0]);
  await vi.waitFor(() => expect(events.slice(from).some((e) => e.kind === 'turn_end')).toBe(true));
});

// The recording of a session with subagents (docs/research/chat-spike/claude-subagents.fixture.jsonl, read in docs/research/chat-subagents.md).
// Unlike the conversation above, a segment here is whole: it runs to the next message sent, because a background subagent ends after the turn's
// `result` and the SDK opens a turn of its own for it, with no message from the person.
const subagentParts = readFileSync(join(import.meta.dirname, '../../docs/research/chat-spike/claude-subagents.fixture.jsonl'), 'utf8')
  .trimEnd()
  .split('\n')
  .map((line) => JSON.parse(line) as Line)
  .reduce<Line[][]>((all, line) => (line.host === 'recording' ? [...all, [line]] : (all.at(-1)!.push(line), all)), []);

/** Plays each segment of a recording through the adapter, answering approvals as the recording did, and resolves with every event once `turns` turns have ended. */
async function playWhole(segments: Segment[], turns: number) {
  const { conversation, events } = await openWith(segments);
  answering(conversation);
  const ended = () => events.filter((e) => e.kind === 'turn_end').length;
  let expected = 0;
  for (const segment of segments) {
    expected += segment.lines.filter((line) => line.type === 'result').length;
    conversation.send(segment.text);
    await vi.waitFor(() => expect(ended()).toBe(expected), { timeout: 5_000 });
  }
  expect(ended()).toBe(turns);
  return events;
}

test('the recorded session with subagents loads: it has three subagents at once, a background one that ends after the turn, a nested one and a stopped one', async () => {
  expect(subagentParts.map((part) => part[0]!.name)).toEqual(['subagents', 'forwardSubagentText']);
  const whole = sentSegments(subagentParts[0]!);
  expect(whole).toHaveLength(2);
  const lines = subagentParts[0]!;
  const started = lines.filter((line) => line.subtype === 'task_started' && line.task_type === 'local_agent');
  expect(started.map((line) => [line.description, line.is_backgrounded, line.parent_task_id === undefined])).toEqual([
    ['Count files', false, true],
    ['Slow check', true, true],
    ['Delegator', false, true],
    ['Say hi', false, false],
    ['Long wait', false, true],
  ]);
  // the background subagent's notification arrives after the first turn's `result`
  expect(lines.findIndex((line) => line.type === 'result')).toBeLessThan(lines.findIndex((line) => line.subtype === 'task_notification' && line.task_id === started[1]!.task_id));

  const events = await playWhole(whole, 3);
  // every `Agent` call is a call of the thread that made it; the stopped one ends with an error, and the main agent's call carries no parent
  const agentCalls = events.filter((e) => e.kind === 'tool_start' && e.tool === 'Agent');
  expect(agentCalls).toHaveLength(5);
  expect(new Set(agentCalls.map((e) => (e as { callId: string }).callId)).size).toBe(5);
  expect(events.filter((e) => e.kind === 'tool_end' && e.tool === 'Agent' && e.status === 'err')).toEqual([
    { kind: 'tool_end', callId: expect.any(String), tool: 'Agent', output: ['[Request interrupted by user for tool use]'], status: 'err' },
  ]);
  expect(events.filter((e) => e.kind === 'turn_end').map((e) => e.kind === 'turn_end' && e.outcome)).toEqual(['ok', 'ok', 'ok']);
});

/** What the recording says each message was made in, as the adapter's events should say it: [kind, call or text, the launching call or null]. */

test('a subagent\'s partial text gives no event, and the main message is the main agent\'s streamed text as before', async () => {
  const lines = subagentParts[1]!;
  const subagentWords = 'words only the subagent said';
  const partial = (parent: string | null) => ({ type: 'stream_event', parent_tool_use_id: parent, session_id: 's', uuid: 'u', event: { type: 'content_block_delta', index: 0, delta: { type: 'text_delta', text: subagentWords } } });
  const call = lines.find((line) => line.type === 'assistant' && line.parent_tool_use_id !== null && line.parent_tool_use_id !== undefined)!.parent_tool_use_id as string;
  // the same recording with a subagent's partial before every message
  const withPartials = lines.flatMap((line) => (line.type === 'assistant' ? [partial(call), line] : [line]));
  const plain = await playWhole(sentSegments(lines), 1);
  const injected = await playWhole(sentSegments(withPartials), 1);
  const streamed = (events: ChatEvent[]) => events.filter((e) => e.kind === 'delta').map((e) => (e as { text: string }).text).join('');
  expect(streamed(plain)).not.toBe('');
  expect(streamed(injected)).toBe(streamed(plain));
  expect(streamed(injected)).not.toContain(subagentWords);
  expect(injected.filter((e) => e.kind === 'assistant' && e.parentCallId === undefined).some((e) => (e as { text: string }).text.includes(subagentWords))).toBe(false);
  // a partial whose parent is empty or not a string is the main agent's own
  const main = await playWhole(sentSegments(lines.flatMap((line) => (line.type === 'assistant' ? [partial(''), partial(7 as never), line] : [line]))), 1);
  expect(streamed(main).split(subagentWords)).toHaveLength(2 * lines.filter((line) => line.type === 'assistant').length + 1);
});

test('a field of the wrong type is left out of a task event and a shape the adapter does not know gives none and never throws', async () => {
  const end = main[0]!.lines.find((line) => line.type === 'result')!;
  const task = { type: 'system', session_id: 's', uuid: 'u' };
  const odd: Line[] = [
    { ...task, subtype: 'task_started', task_id: 'a', tool_use_id: 'call-a', task_type: 'local_agent', description: 5, subagent_type: {}, is_backgrounded: 'yes', parent_task_id: 7, usage: 'lots', summary: 'ignored' },
    { ...task, subtype: 'task_progress', task_id: 'a', tool_use_id: 'call-a', description: 'step', last_tool_name: 4, usage: { total_tokens: '9', tool_uses: 2, duration_ms: null }, summary: 'ignored' },
    { ...task, subtype: 'task_started', task_type: 'local_agent', tool_use_id: 'call-b', description: 'no task id' },
    { ...task, subtype: 'task_started', task_id: 'c', task_type: 'local_agent', description: 'no call' },
    { ...task, subtype: 'task_started', task_id: 'd', tool_use_id: 'call-d', description: 'no type' },
    { ...task, subtype: 'task_progress', task_id: 'unknown', tool_use_id: 'call-u', description: 'never started' },
    { ...task, subtype: 'task_notification', task_id: 'a', tool_use_id: 'call-a', status: 'exploded' },
    { ...task, subtype: 'task_notification', task_id: 'a', tool_use_id: 'call-a', status: 'failed', usage: null, summary: 42 },
    { ...task, subtype: 'task_notification', task_id: 'a', tool_use_id: 'call-a', status: 'failed', usage: null, summary: 'Timed out' },
    { ...task, subtype: 'task_updated', task_id: 'a' },
    { type: 'system', subtype: 'task_started' },
    end,
  ];
  const { conversation, events } = await openWith([{ text: 'go', lines: odd }]);
  const shown = await turn(conversation, events, 'go');
  expect(shown.filter((e) => e.kind !== 'turn_end')).toEqual([
    { kind: 'task', callId: 'call-a', taskId: 'a', state: 'started' },
    { kind: 'task', callId: 'call-a', taskId: 'a', state: 'progress', text: 'step', tools: 2 },
    { kind: 'task', callId: 'call-a', taskId: 'a', state: 'failed' },
    { kind: 'task', callId: 'call-a', taskId: 'a', state: 'failed', summary: 'Timed out' },
  ]);
});

test('stopTask asks the SDK to stop the task with the id its task_started carried, and nothing else', async () => {
  const lines = subagentParts[0]!;
  const { conversation, events, seen } = await openWith(sentSegments(lines));
  answering(conversation);
  conversation.send(sentSegments(lines)[0]!.text);
  await vi.waitFor(() => expect(events.some((e) => e.kind === 'task' && e.state === 'started')).toBe(true));
  const started = events.find((e) => e.kind === 'task' && e.state === 'started' && e.text === 'Slow check')!;
  await conversation.stopTask!((started as { taskId: string }).taskId);
  expect(seen.calls.filter((call) => call.startsWith('stopTask'))).toEqual([`stopTask ${(started as { taskId: string }).taskId}`]);
});

/** A fake SDK `query` whose output stream is driven by the test while concurrently collecting every pushed `SDKUserMessage`. */
function liveQuery() {
  const pushed: Line[] = [];
  const queued: Line[] = [];
  let wake: (() => void) | undefined;
  let interrupted = 0;
  const interrupts: unknown[] = [];
  const emit = (line: Line) => {
    queued.push(line);
    wake?.();
  };
  const query = (({ prompt }: Parameters<typeof sdkQuery>[0]) => {
    void (async () => {
      for await (const message of prompt as AsyncIterable<Line>) pushed.push(message);
    })();
    const lines = (async function* () {
      while (true) {
        const next = queued.shift();
        if (next !== undefined) yield next;
        else await new Promise<void>((resolve) => (wake = resolve));
      }
    })();
    return Object.assign(lines, {
      initializationResult: async () => ({ models, commands: [] }),
      mcpServerStatus: async () => [],
      interrupt: async (options?: unknown) => void (interrupted++, interrupts.push(options)),
      close: () => {},
    });
  }) as unknown as typeof sdkQuery;
  return { query, pushed, emit, interrupted: () => interrupted, interrupts };
}

test('steer during an active turn pushes an SDKUserMessage without priority, keeps the turn open, and emits a single turn_end on result', async () => {
  const live = liveQuery();
  const conversation = await claudeChatRunner(deps(live.query)).open({ folder: '/work', env: {} });
  const events: ChatEvent[] = [];
  conversation.onEvent((event) => events.push(event));

  conversation.send('run step 1 then step 2');
  await vi.waitFor(() => expect(live.pushed).toHaveLength(1));

  live.emit({ type: 'system', subtype: 'init', session_id: 'sess-steer', permissionMode: 'default' });
  live.emit({ type: 'assistant', message: { model: 'claude-haiku-5-5', content: [{ type: 'tool_use', id: 'toolu_1', name: 'Bash', input: { command: 'node step.mjs 1 5' } }] } });
  await vi.waitFor(() => expect(events.some((e) => e.kind === 'tool_start')).toBe(true));

  await conversation.steer!('skip step 2 and reply STEERED');
  await vi.waitFor(() => expect(live.pushed).toHaveLength(2));

  const steered = live.pushed[1]!;
  expect(steered).toEqual({ type: 'user', message: { role: 'user', content: 'skip step 2 and reply STEERED' }, parent_tool_use_id: null, uuid: expect.any(String) });
  expect('priority' in steered).toBe(false);
  expect(events.filter((e) => e.kind === 'turn_end')).toEqual([]);
  // the turn is still active, so changing effort mid-turn is refused
  await expect(conversation.setOption('effort', 'high')).rejects.toMatchObject({ code: 'agent.effort.turning' });

  // step 1 finishes, Claude sees the steered message, and completes the single turn with one result
  live.emit({ type: 'user', message: { role: 'user', content: [{ type: 'tool_result', tool_use_id: 'toolu_1', content: 'done:1' }] } });
  live.emit({ type: 'assistant', message: { model: 'claude-haiku-5-5', content: [{ type: 'text', text: 'STEERED' }] } });
  live.emit({ type: 'result', subtype: 'success', is_error: false, usage: { input_tokens: 10, output_tokens: 5 }, modelUsage: {} });

  await vi.waitFor(() => expect(events.some((e) => e.kind === 'turn_end')).toBe(true));
  expect(events.filter((e) => e.kind === 'turn_end')).toHaveLength(1);
  expect(events.find((e) => e.kind === 'turn_end')).toMatchObject({ outcome: 'ok', model: 'claude-haiku-5-5' });
  expect(events.find((e) => e.kind === 'tool_end')).toMatchObject({ callId: 'toolu_1', tool: 'Bash', status: 'ok' });
  expect(events.find((e) => e.kind === 'assistant')).toEqual({ kind: 'assistant', text: 'STEERED' });
});

test('steer when no turn is open starts a normal turn cleanly without dropping the message', async () => {
  const live = liveQuery();
  const conversation = await claudeChatRunner(deps(live.query)).open({ folder: '/work', env: {} });
  const events: ChatEvent[] = [];
  conversation.onEvent((event) => events.push(event));

  // idle before any turn has started
  await conversation.steer!('first message while idle');
  await vi.waitFor(() => expect(live.pushed).toHaveLength(1));
  expect(live.pushed[0]).toEqual({ type: 'user', message: { role: 'user', content: 'first message while idle' }, parent_tool_use_id: null });
  expect('priority' in live.pushed[0]!).toBe(false);
  // a normal turn is open now
  await expect(conversation.setOption('effort', 'high')).rejects.toMatchObject({ code: 'agent.effort.turning' });

  live.emit({ type: 'assistant', message: { model: 'claude-haiku-5-5', content: [{ type: 'text', text: 'HELLO' }] } });
  live.emit({ type: 'result', subtype: 'success', is_error: false, usage: {}, modelUsage: {} });
  await vi.waitFor(() => expect(events.filter((e) => e.kind === 'turn_end')).toHaveLength(1));

  // idle again after the previous turn ended
  await conversation.steer!('second message while idle');
  await vi.waitFor(() => expect(live.pushed).toHaveLength(2));
  expect(live.pushed[1]).toEqual({ type: 'user', message: { role: 'user', content: 'second message while idle' }, parent_tool_use_id: null });
  expect('priority' in live.pushed[1]!).toBe(false);

  live.emit({ type: 'assistant', message: { model: 'claude-haiku-5-5', content: [{ type: 'text', text: 'AGAIN' }] } });
  live.emit({ type: 'result', subtype: 'success', is_error: false, usage: {}, modelUsage: {} });
  await vi.waitFor(() => expect(events.filter((e) => e.kind === 'turn_end')).toHaveLength(2));
  expect(events.filter((e) => e.kind === 'assistant')).toEqual([
    { kind: 'assistant', text: 'HELLO' },
    { kind: 'assistant', text: 'AGAIN' },
  ]);
  expect(live.interrupted()).toBe(0);
});

/** A turn with a steer that Claude Code has queued and not read, as it says it (docs/research/steer-mid-turn.md). */
async function steeredWhileWriting(over: Partial<ClaudeChatDeps> = {}) {
  const live = liveQuery();
  const conversation = await claudeChatRunner(deps(live.query, over)).open({ folder: '/work', env: {} });
  const events: ChatEvent[] = [];
  conversation.onEvent((event) => events.push(event));
  const init = { type: 'system', subtype: 'init', session_id: 'sess-steer', permissionMode: 'default', capabilities: ['msg_lifecycle_v1'] };
  const said = (text: string) => ({ type: 'assistant', message: { model: 'claude-haiku-5-5', content: [{ type: 'text', text }] } });
  const result = (output_tokens: number, total_cost_usd: number) => ({ type: 'result', subtype: 'success', is_error: false, usage: { output_tokens }, total_cost_usd, modelUsage: {} });
  conversation.send('count to 300');
  live.emit(init);
  live.emit({ type: 'stream_event', event: { type: 'content_block_delta', delta: { type: 'text_delta', text: '1' } } });
  await vi.waitFor(() => expect(events.some((e) => e.kind === 'delta')).toBe(true));
  await conversation.steer!('stop counting');
  await vi.waitFor(() => expect(live.pushed).toHaveLength(2));
  const moved = (state: string) => live.emit({ type: 'command_lifecycle', command_uuid: live.pushed[1]!.uuid, state });
  moved('queued');
  return { live, conversation, events, init, said, result, moved, ends: () => events.filter((e) => e.kind === 'turn_end') };
}

test('a steer Claude answers after the result of the text it was writing stays in the same turn, with one turn_end that adds both results up', async () => {
  const { live, events, init, said, result, moved, ends } = await steeredWhileWriting();
  live.emit(said('1 to 300'));
  live.emit(result(100, 0.01));
  moved('started');
  live.emit(init);
  live.emit(said('STEERED'));
  await vi.waitFor(() => expect(events.filter((e) => e.kind === 'assistant')).toHaveLength(2));
  expect(ends()).toEqual([]);
  live.emit(result(5, 0.02));
  await vi.waitFor(() => expect(ends()).toHaveLength(1));
  expect(ends()[0]).toMatchObject({ outcome: 'ok', usage: { output_tokens: 105, total_cost_usd: 0.02 } });
  expect(events.some((e) => e.kind === 'turn_start')).toBe(false);
});

test('a stop cancels the steer Claude has not read, and a plain turn is stopped without that option', async () => {
  const { live, conversation, moved, ends } = await steeredWhileWriting();
  const stopping = conversation.interrupt();
  await vi.waitFor(() => expect(live.interrupts).toEqual([{ cancelQueued: true }]));
  live.emit({ type: 'result', subtype: 'error_during_execution', is_error: true, usage: {}, modelUsage: {} });
  moved('cancelled');
  await stopping;
  expect(ends()).toMatchObject([{ outcome: 'interrupted' }]);

  conversation.send('again');
  const again = conversation.interrupt();
  await vi.waitFor(() => expect(live.interrupts).toEqual([{ cancelQueued: true }, undefined]));
  live.emit({ type: 'result', subtype: 'error_during_execution', is_error: true, usage: {}, modelUsage: {} });
  await again;
  expect(ends()).toHaveLength(2);
});

test('a steer cancelled between the two results ends the turn that was held for it', async () => {
  const { live, conversation, events, said, result, moved, ends } = await steeredWhileWriting();
  live.emit(said('1 to 300'));
  live.emit(result(100, 0.01));
  await vi.waitFor(() => expect(events.some((e) => e.kind === 'assistant')).toBe(true));
  const stopping = conversation.interrupt();
  moved('cancelled');
  await stopping;
  expect(ends()).toMatchObject([{ outcome: 'interrupted', usage: { output_tokens: 100 } }]);
});

test('a steer that comes while the end of the turn waits for the title opens the next turn after that end', async () => {
  let giveTitle!: (title: string) => void;
  const live = liveQuery();
  const conversation = await claudeChatRunner(deps(live.query, { title: () => new Promise((resolve) => (giveTitle = resolve)) })).open({ folder: '/work', env: {} });
  const events: ChatEvent[] = [];
  conversation.onEvent((event) => events.push(event));
  conversation.send('first');
  live.emit({ type: 'system', subtype: 'init', session_id: 'sess-title', permissionMode: 'default' });
  live.emit({ type: 'result', subtype: 'success', is_error: false, usage: {}, modelUsage: {} });
  await vi.waitFor(() => expect(giveTitle).toBeDefined());
  const steering = conversation.steer!('second');
  giveTitle('A title');
  await steering;
  expect(events.map((e) => e.kind)).toEqual(['title', 'turn_end', 'turn_start']);
  await vi.waitFor(() => expect(live.pushed.map((m) => m.message.content)).toEqual(['first', 'second']));
});
