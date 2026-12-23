import { expect, test, vi } from 'vitest';
import { AGY_ACP_VERSION, agyChatRunner, familiesOf, type AgyChatDeps, type AgyTransport } from './agy.ts';
import { ChatRefused, type ChatEvent } from './runner.ts';

// The adapter against a script that plays `agy acp` as agy 1.5.27 answered it (docs/research/antigravity-chat.md): only the transport is faked.

type Wire = Record<string, any>;

const session = {
  sessionId: 's-1',
  models: { availableModels: ['gemini-4-neon-high', 'gemini-4-neon-low', 'gemini-4-neon-medium', 'gemini-4-neon-xhigh', 'claude-sonnet-5-5-low', 'claude-sonnet-5-5-high', 'gemini-pro-orchestrator'].map((modelId) => ({ modelId, name: modelId })) },
  modes: { currentModeId: 'default', availableModes: [{ id: 'default', name: 'Default' }, { id: 'accept-edits', name: 'Accept edits' }, { id: 'auto', name: 'Auto' }, { id: 'plan', name: 'Plan' }] },
  configOptions: [
    { id: 'model', currentValue: 'gemini-4-neon', options: [{ value: 'gemini-4-neon', name: 'Gemini 4 Neon' }, { value: 'claude-sonnet-5-5', name: 'Claude Sonnet 5.5' }, { value: 'gemini-pro-orchestrator', name: 'Orchestrator' }] },
    { id: 'thought_level', currentValue: 'high' },
    { id: 'mode', currentValue: 'default' },
  ],
};

/** A fake `agy acp`: `answers` gives the result of a request by method, `after` what the server says when a request arrives. */
function server(options: { answers?: Record<string, (params: any) => unknown>; after?: Record<string, (params: any, say: (message: Wire) => void) => void>; hello?: Wire } = {}) {
  const written: Wire[] = [];
  let listener: (line: string) => void = () => {};
  let exited: () => void = () => {};
  const say = (message: Wire) => listener(JSON.stringify({ jsonrpc: '2.0', ...message }));
  const transport: AgyTransport & { say: typeof say; exit: () => void; raw: (line: string) => void } = {
    say,
    exit: () => exited(),
    raw: (line) => listener(line),
    onLine: (l) => void (listener = l),
    onExit: (l) => void (exited = l),
    write(line) {
      const message = JSON.parse(line) as Wire;
      written.push(message);
      if (message.id === undefined) return;
      const result = message.method === 'initialize' ? { agentInfo: { version: AGY_ACP_VERSION }, agentCapabilities: { _meta: { antigravity: { systemPrompt: { append: true } } } }, ...options.hello } : (options.answers?.[message.method] ?? (() => ({})))(message.params);
      queueMicrotask(() => {
        // a prompt is answered when the script says so, at the end of its turn
        if (message.method === 'session/prompt' && options.answers?.[message.method] === undefined) return options.after?.[message.method]?.(message.params, say);
        if (result instanceof Error) say({ id: message.id, error: { code: (result as Error & { code?: number }).code, message: result.message } });
        else say({ id: message.id, result: message.method === 'session/new' || message.method === 'session/resume' ? session : result });
        options.after?.[message.method]?.(message.params, say);
      });
    },
  };
  return { transport, written };
}

const forgotten: string[] = [];
const deps = (script: ReturnType<typeof server>, more: Partial<AgyChatDeps> = {}): AgyChatDeps => ({ resolve: () => 'agy', spawn: () => script.transport, forget: async (_binary, _env, id) => void forgotten.push(id), ...more });
const open = (script: ReturnType<typeof server>, args: Parameters<ReturnType<typeof agyChatRunner>['open']>[0] extends infer A ? Partial<A> : never = {}, more: Partial<AgyChatDeps> = {}) =>
  agyChatRunner(deps(script, more)).open({ folder: '/work', env: {}, ...args });

const collect = (conversation: Awaited<ReturnType<typeof open>>) => {
  const events: ChatEvent[] = [];
  conversation.onEvent((event) => events.push(event));
  return events;
};
const until = async (done: () => boolean) => {
  for (let i = 0; i < 100 && !done(); i++) await new Promise((resolve) => setTimeout(resolve, 5));
};
const update = (say: (message: Wire) => void, body: Wire) => say({ method: 'session/update', params: { sessionId: 's-1', update: body } });

test('the families of a session carry the levels they are listed with, in the order of a slider', () => {
  expect(familiesOf(session)).toEqual([
    { id: 'gemini-4-neon', label: 'Gemini 4 Neon', levels: ['low', 'medium', 'high', 'xhigh'] },
    { id: 'claude-sonnet-5-5', label: 'Claude Sonnet 5.5', levels: ['low', 'high'] },
    { id: 'gemini-pro-orchestrator', label: 'Orchestrator', levels: [] },
  ]);
});

test('the options the agent starts with are set on the session, and a model that lacks the level takes one it has', async () => {
  const script = server();
  const conversation = await open(script, { options: { model: 'gemini-4-neon', effort: 'xhigh', permissionMode: 'acceptEdits' } });
  const set = () => script.written.filter((m) => m.method === 'session/set_config_option').map((m) => [m.params.configId, m.params.value]);
  expect(set()).toEqual([['model', 'gemini-4-neon'], ['thought_level', 'xhigh'], ['mode', 'accept-edits']]);
  const events = collect(conversation);
  await conversation.setOption('model', 'claude-sonnet-5-5');
  expect(set().slice(3)).toEqual([['model', 'claude-sonnet-5-5'], ['thought_level', 'high']]);
  expect(events).toEqual([{ kind: 'option', id: 'model', value: 'claude-sonnet-5-5' }, { kind: 'option', id: 'effort', value: 'high' }]);
  await expect(conversation.setOption('effort', 'xhigh')).rejects.toMatchObject({ code: 'agent.option.valueUnknown' });
  await expect(conversation.setOption('nope', 'x')).rejects.toMatchObject({ code: 'agent.option.unknown' });
});

test('a turn: the thinking and the answer are finished messages, a call has its start and end, the end of the turn carries usage and the context', async () => {
  const script = server({
    after: {
      'session/prompt': (_params, say) => {
        update(say, { sessionUpdate: 'agent_thought_chunk', content: { type: 'text', text: 'hm' } });
        update(say, { sessionUpdate: 'tool_call', toolCallId: 'c1', name: 'run_command', kind: 'execute', rawInput: { CommandLine: 'echo hi' } });
        update(say, { sessionUpdate: 'tool_call_update', toolCallId: 'c1', status: 'in_progress', rawInput: { CommandLine: 'echo hi' } });
        update(say, { sessionUpdate: 'tool_call_update', toolCallId: 'c1', name: 'run_command', status: 'completed', rawOutput: { output: 'a\nb', exit_code: 0 } });
        update(say, { sessionUpdate: 'agent_message_chunk', content: { type: 'text', text: 'Done ' } });
        update(say, { sessionUpdate: 'agent_message_chunk', content: { type: 'text', text: 'it.' } });
        update(say, { sessionUpdate: 'usage_update', used: 500, size: 1000 });
        say({ id: script.written.find((m) => m.method === 'session/prompt')!.id, result: { stopReason: 'end_turn', usage: { inputTokens: 10, outputTokens: 5, cachedReadTokens: 7, thoughtTokens: 2 } } });
      },
    },
  });
  const conversation = await open(script);
  const events = collect(conversation);
  conversation.send('go');
  await until(() => events.some((e) => e.kind === 'turn_end'));
  expect(script.written.find((m) => m.method === 'session/prompt')!.params).toEqual({ sessionId: 's-1', prompt: [{ type: 'text', text: 'go' }] });
  expect(events.filter((e) => e.kind !== 'delta')).toEqual([
    { kind: 'reasoning', text: 'hm' },
    { kind: 'tool_start', callId: 'c1', tool: 'run_command', arg: 'echo hi' },
    { kind: 'tool_end', callId: 'c1', tool: 'run_command', status: 'ok', output: ['a', 'b'] },
    { kind: 'assistant', text: 'Done it.' },
    { kind: 'turn_end', outcome: 'ok', model: 'gemini-4-neon', usage: { inputTokens: 10, outputTokens: 5, cacheReadInputTokens: 7, thoughtTokens: 2, contextTokens: 500, contextWindow: 1000 } },
  ]);
});

test('the title agy writes in its session_info_update is a title event, and an update with no title says nothing', async () => {
  const script = server({
    after: {
      'session/prompt': (_params, say) => {
        update(say, { sessionUpdate: 'session_info_update', title: 'Migración de Postgres 14 a 16' });
        update(say, { sessionUpdate: 'session_info_update' });
        update(say, { sessionUpdate: 'session_info_update', title: '' });
        say({ id: script.written.find((m) => m.method === 'session/prompt')!.id, result: { stopReason: 'end_turn' } });
      },
    },
  });
  const conversation = await open(script);
  const events = collect(conversation);
  conversation.send('go');
  await until(() => events.some((e) => e.kind === 'turn_end'));
  expect(events.filter((e) => e.kind === 'title')).toEqual([{ kind: 'title', title: 'Migración de Postgres 14 a 16' }]);
});

test('a command that exited badly is an error even when agy says it completed, and a slash command goes as the text it is', async () => {
  const script = server({
    after: {
      'session/prompt': (_params, say) => {
        update(say, { sessionUpdate: 'available_commands_update', availableCommands: [{ name: 'compact', description: 'Compact' }, { name: 'a11y-debugging', description: 'Audit' }] });
        update(say, { sessionUpdate: 'tool_call', toolCallId: 'c1', name: 'run_command', rawInput: { CommandLine: 'false' } });
        update(say, { sessionUpdate: 'tool_call_update', toolCallId: 'c1', status: 'completed', rawOutput: { output: 'x', exit_code: 1 } });
        say({ id: script.written.find((m) => m.method === 'session/prompt')!.id, result: { stopReason: 'end_turn' } });
      },
    },
  });
  const conversation = await open(script);
  const events = collect(conversation);
  conversation.send('now', { id: 'compact', name: 'compact', description: '', kind: 'command' });
  await until(() => events.some((e) => e.kind === 'turn_end'));
  expect(script.written.find((m) => m.method === 'session/prompt')!.params.prompt).toEqual([{ type: 'text', text: '/compact now' }]);
  expect(events.find((e) => e.kind === 'tool_end')).toMatchObject({ status: 'err' });
  expect(conversation.commands.map((c) => [c.name, c.kind])).toEqual([['compact', 'command'], ['a11y-debugging', 'skill']]);
});

test('a permission request is an approval answered by the option the person picks, with the id as the server sent it', async () => {
  const script = server({
    after: {
      'session/prompt': (_params, say) =>
        say({ id: 'req-7', method: 'session/request_permission', params: { sessionId: 's-1', toolCall: { toolCallId: 'c1', name: 'run_command', rawInput: { CommandLine: 'rm x' } }, options: [{ optionId: 'allow', name: 'Allow', kind: 'allow_once' }, { optionId: 'always', name: 'Always', kind: 'allow_always' }, { optionId: 'deny', name: 'Deny', kind: 'reject_once' }] } }),
    },
  });
  const conversation = await open(script);
  const events = collect(conversation);
  conversation.send('go');
  await until(() => events.some((e) => e.kind === 'approval'));
  expect(events.find((e) => e.kind === 'approval')).toEqual({ kind: 'approval', approvalId: 'req-7', tool: 'run_command', arg: 'rm x', choices: [{ id: 'allow', label: 'Allow', allow: true }, { id: 'always', label: 'Always', allow: true }, { id: 'deny', label: 'Deny', allow: false }] });
  expect(() => conversation.answer('req-7', 'nope')).toThrow(ChatRefused);
  conversation.answer('req-7', 'deny');
  expect(script.written.at(-1)).toEqual({ jsonrpc: '2.0', id: 'req-7', result: { outcome: { outcome: 'selected', optionId: 'deny' } } });
  expect(events.at(-1)).toEqual({ kind: 'approval_answered', approvalId: 'req-7', choiceId: 'deny' });
});

test('a child is not offered what lasts, and the tools of the chat MCP run without asking', async () => {
  const request = (name: string) => ({ id: name, method: 'session/request_permission', params: { sessionId: 's-1', toolCall: { toolCallId: name, name }, options: [{ optionId: 'allow', name: 'Allow', kind: 'allow_once' }, { optionId: 'always', name: 'Always', kind: 'allow_always' }, { optionId: 'deny', name: 'Deny', kind: 'reject_once' }] } });
  const script = server({ after: { 'session/prompt': (_params, say) => (say(request('mcp_carrier-sessions_session_read')), say(request('update_steps')), say(request('run_command'))) } });
  const conversation = await open(script, { child: true, mcp: { serverName: 'carrier-sessions', url: 'http://127.0.0.1:1/mcp', token: 'tok', tools: ['session_read'] } });
  const events = collect(conversation);
  conversation.send('go');
  await until(() => events.some((e) => e.kind === 'approval'));
  expect(script.written.find((m) => m.id === 'mcp_carrier-sessions_session_read')).toEqual({ jsonrpc: '2.0', id: 'mcp_carrier-sessions_session_read', result: { outcome: { outcome: 'selected', optionId: 'allow' } } });
  expect(script.written.find((m) => m.id === 'update_steps')!.result).toEqual({ outcome: { outcome: 'selected', optionId: 'allow' } });
  expect(events.filter((e) => e.kind === 'approval')).toHaveLength(1);
  expect((events.find((e) => e.kind === 'approval') as Extract<ChatEvent, { kind: 'approval' }>).choices.map((c) => c.id)).toEqual(['allow', 'deny']);
  // the MCP is handed over in the session, its token in the header and not in the arguments
  expect(script.written.find((m) => m.method === 'session/new')!.params.mcpServers).toEqual([{ type: 'http', name: 'carrier-sessions', url: 'http://127.0.0.1:1/mcp', headers: [{ name: 'Authorization', value: 'Bearer tok' }] }]);
});

test('a request of the server the adapter does not serve is refused, so it never holds a turn', async () => {
  const script = server();
  await open(script);
  script.transport.say({ id: 9, method: 'fs/read_text_file', params: {} });
  expect(script.written.at(-1)).toMatchObject({ id: 9, error: { code: -32601 } });
});

test('a refusal and any other stop but the end of the turn are an error', async () => {
  for (const stopReason of ['refusal', 'max_tokens']) {
    const script = server({ after: { 'session/prompt': (_params, say) => say({ id: script.written.find((m) => m.method === 'session/prompt')!.id, result: { stopReason } }) } });
    const conversation = await open(script);
    const events = collect(conversation);
    conversation.send('go');
    await until(() => events.some((e) => e.kind === 'turn_end'));
    expect(events.find((e) => e.kind === 'error')).toBeDefined();
    expect(events.at(-1)).toMatchObject({ kind: 'turn_end', outcome: 'error' });
  }
});

test('it resumes with session/resume and says it could not when agy does not know the id', async () => {
  const known = server();
  const resumed = await open(known, { resume: 's-1' });
  expect(known.written.find((m) => m.method === 'session/resume')!.params).toMatchObject({ sessionId: 's-1', cwd: '/work' });
  expect(resumed.nativeId).toBe('s-1');
  const unknown = server({ answers: { 'session/resume': () => Object.assign(new Error('Failed to read session'), { code: -32603 }) } });
  await expect(open(unknown, { resume: 'nope' })).rejects.toMatchObject({ code: 'agent.resumeFailed' });
});

test('no login is a refusal in words, a missing binary too, and a fork is not offered', async () => {
  const out = server({ answers: { 'session/new': () => Object.assign(new Error('Authentication required'), { code: -32000 }) } });
  await expect(open(out)).rejects.toMatchObject({ code: 'agent.notLoggedIn' });
  await expect(agyChatRunner(deps(server(), { resolve: () => { throw new Error('none'); } })).open({ folder: '/work', env: {} })).rejects.toMatchObject({ code: 'agent.notInstalled' });
  await expect(open(server(), { fork: { nativeId: 's-1', turnId: 't' } })).rejects.toMatchObject({ code: 'agent.forkFailed' });
});

test('the handoff goes in the appended system prompt, and what is not JSON (the sign-in link) is ignored', async () => {
  const script = server();
  const conversation = await open(script, { instructions: 'earlier chat' });
  expect(script.written.find((m) => m.method === 'session/new')!.params._meta).toEqual({ antigravity: { systemPrompt: { append: 'earlier chat' } } });
  const events = collect(conversation);
  script.transport.raw('Open the following link to authenticate the ACP server: https://accounts.google.com/x');
  expect(events).toEqual([]);
});

test('a process that ends on its own ends the turn with an error and calls the end listeners', async () => {
  const script = server();
  const conversation = await open(script);
  const events = collect(conversation);
  let ended = 0;
  conversation.onEnd(() => ended++);
  conversation.send('go');
  script.transport.exit();
  // the rejection of the prompt comes a tick later and must not say it again
  await new Promise((resolve) => setTimeout(resolve, 10));
  expect(events.map((e) => e.kind)).toEqual(['error', 'turn_end']);
  expect(ended).toBe(1);
  await expect(conversation.setOption('model', 'gemini-4-neon')).rejects.toThrow('ended');
});

test('a session that kept an effort and moved to a model with no levels opens again', async () => {
  const script = server();
  const conversation = await open(script, { options: { model: 'gemini-pro-orchestrator', effort: 'high', permissionMode: 'default' } });
  expect(conversation.options.some((o) => o.id === 'effort')).toBe(false);
  expect(script.written.filter((m) => m.method === 'session/set_config_option').map((m) => m.params.configId)).toEqual(['model', 'mode']);
  // a level that the model does have but not this one is still a mistake of the config
  await expect(open(server(), { options: { model: 'claude-sonnet-5-5', effort: 'xhigh' } })).rejects.toMatchObject({ code: 'agent.option.valueUnknown' });
});

test('a choice that is not one of the offered is refused, whatever the object it is looked up in has', async () => {
  const script = server({ after: { 'session/prompt': (_p, say) => say({ id: 'r1', method: 'session/request_permission', params: { toolCall: { name: 'run_command' }, options: [{ optionId: 'allow', name: 'Allow', kind: 'allow_once' }] } }) } });
  const conversation = await open(script);
  const events = collect(conversation);
  conversation.send('go');
  await until(() => events.some((e) => e.kind === 'approval'));
  for (const bad of ['constructor', '__proto__', 'toString']) expect(() => conversation.answer('r1', bad)).toThrow(ChatRefused);
  expect(script.written.some((m) => m.id === 'r1')).toBe(false);
});

test('a cancel that agy does not answer ends the process and tells the person why, once', async () => {
  const script = server({ after: { 'session/prompt': (_p, say) => update(say, { sessionUpdate: 'agent_message_chunk', content: { type: 'text', text: 'a' } }) } });
  const conversation = await open(script, {}, { cancelLimitMs: 100 });
  const events = collect(conversation);
  let ended = 0;
  conversation.onEnd(() => ended++);
  conversation.send('go');
  await until(() => events.some((e) => e.kind === 'delta'));
  await Promise.all([conversation.interrupt(), conversation.interrupt()]);
  expect(events.filter((e) => e.kind === 'turn_end')).toEqual([{ kind: 'turn_end', outcome: 'interrupted', model: 'gemini-4-neon' }]);
  expect(events.filter((e) => e.kind === 'error')).toEqual([{ kind: 'error', text: 'Antigravity did not stop in time, so its process was ended' }]);
  expect(ended).toBe(1);
});

test('an agy that never answers the start is given up on, and the open fails in words', async () => {
  const script = server({ answers: { initialize: () => new Promise(() => {}) as never } });
  // the fake answers synchronously, so this one never says anything at all
  script.transport.write = () => {};
  await expect(open(script, {}, { startLimitMs: 30 })).rejects.toMatchObject({ code: 'agent.startFailed' });
});

test('a probe deletes the empty conversation it made, and a conversation that spoke or was resumed is never deleted', async () => {
  forgotten.length = 0;
  const probe = await open(server(), { probe: true });
  await probe.close();
  expect(forgotten).toEqual(['s-1']);

  forgotten.length = 0;
  const script = server({ after: { 'session/prompt': (_p, say) => say({ id: script.written.find((m) => m.method === 'session/prompt')!.id, result: { stopReason: 'end_turn' } }) } });
  const spoke = await open(script, { probe: true });
  spoke.send('hi');
  await spoke.close();
  await (await open(server(), { probe: true, resume: 's-1' })).close();
  await (await open(server())).close();
  expect(forgotten).toEqual([]);
});

test('a refusal is told as it is, with no limit claimed', async () => {
  const script = server({ after: { 'session/prompt': (_p, say) => say({ id: script.written.find((m) => m.method === 'session/prompt')!.id, result: { stopReason: 'refusal' } }) } });
  const conversation = await open(script);
  const events = collect(conversation);
  conversation.send('go');
  await until(() => events.some((e) => e.kind === 'turn_end'));
  expect(events.find((e) => e.kind === 'error')).not.toHaveProperty('reason');
});

test('an agy that does not answer the first option is given up on too', async () => {
  const script = server();
  const write = script.transport.write;
  script.transport.write = (line) => (JSON.parse(line).method === 'session/set_config_option' ? undefined : write(line));
  await expect(open(script, { options: { model: 'claude-sonnet-5-5' } }, { startLimitMs: 30 })).rejects.toMatchObject({ code: 'agent.startFailed' });
});

test('a close does not wait for an agy that does not answer session/close for ever', async () => {
  const script = server({ after: { 'session/prompt': (_p, say) => say({ id: script.written.find((m) => m.method === 'session/prompt')!.id, result: { stopReason: 'end_turn' } }) } });
  const write = script.transport.write;
  script.transport.write = (line) => (JSON.parse(line).method === 'session/close' ? undefined : write(line));
  const conversation = await open(script);
  conversation.send('hi');
  await new Promise((resolve) => setTimeout(resolve, 10));
  vi.useFakeTimers({ toFake: ['setTimeout', 'clearTimeout'] });
  try {
    const closing = conversation.close();
    await vi.advanceTimersByTimeAsync(5_000); // past the limit of three seconds
    await closing; // it ends: a close that waited for ever would hang here
  } finally {
    vi.useRealTimers();
  }
});

const promptId = (script: ReturnType<typeof server>) => script.written.find((m) => m.method === 'session/prompt')!.id;
const launched = { Prompt: 'List the files\nand report', Role: 'File Lister', TypeName: 'self' };
const child = 'aaaaaaaa-1111-2222-3333-444444444444';

test('subagents that start together are told apart by the id agy gives their calls, each bound to a launch in the order they started', async () => {
  const other = 'bbbbbbbb-1111-2222-3333-444444444444';
  const script = server({
    after: {
      'session/prompt': (_p, say) => {
        for (const [id, role] of [['call_1', 'One'], ['call_2', 'Two']]) update(say, { sessionUpdate: 'tool_call', toolCallId: id, name: 'invoke_subagent', rawInput: { Prompt: `do ${role}`, Role: role } });
        for (const [id, text] of [[child, 'first'], [other, 'second']]) {
          update(say, { sessionUpdate: 'tool_call', toolCallId: `${id}:call_1`, name: 'view_file', rawInput: { AbsolutePath: '/x' } });
          update(say, { sessionUpdate: 'tool_call', toolCallId: `${id}:call_2`, name: 'send_message', rawInput: { Message: text, Recipient: 's-1' } });
          update(say, { sessionUpdate: 'tool_call_update', toolCallId: `${id}:call_2`, name: 'send_message', status: 'completed', rawInput: { Message: text, Recipient: 's-1' } });
        }
        say({ id: promptId(script), result: { stopReason: 'end_turn' } });
      },
    },
  });
  const conversation = await open(script);
  const events = collect(conversation);
  conversation.send('go');
  await until(() => events.some((e) => e.kind === 'turn_end'));
  expect(events.filter((e) => e.kind === 'tool_start' && e.callId.includes(':')).map((e) => e.kind === 'tool_start' && [e.callId, e.parentCallId])).toEqual([
    [`${child}:call_1`, 'call_1'], [`${child}:call_2`, 'call_1'], [`${other}:call_1`, 'call_2'], [`${other}:call_2`, 'call_2'],
  ]);
  expect(events.filter((e) => e.kind === 'task' && e.state === 'completed').map((e) => e.kind === 'task' && [e.callId, e.agentType, e.summary])).toEqual([['call_1', 'One', 'first'], ['call_2', 'Two', 'second']]);
});

test('a message of a subagent to another one is not its report, and a launch that failed is a task that failed', async () => {
  const script = server({
    after: {
      'session/prompt': (_p, say) => {
        update(say, { sessionUpdate: 'tool_call', toolCallId: 'call_1', name: 'invoke_subagent', rawInput: launched });
        update(say, { sessionUpdate: 'tool_call', toolCallId: `${child}:call_2`, name: 'send_message', rawInput: { Message: 'psst', Recipient: 'someone-else' } });
        update(say, { sessionUpdate: 'tool_call_update', toolCallId: `${child}:call_2`, name: 'send_message', status: 'completed', rawInput: { Message: 'psst', Recipient: 'someone-else' } });
        update(say, { sessionUpdate: 'tool_call', toolCallId: 'call_3', name: 'invoke_subagent', rawInput: { Prompt: 'again', Role: 'Late' } });
        update(say, { sessionUpdate: 'tool_call_update', toolCallId: 'call_3', name: 'invoke_subagent', status: 'failed', rawInput: { Prompt: 'again' }, rawOutput: { output: 'no more subagents' } });
        say({ id: promptId(script), result: { stopReason: 'end_turn' } });
      },
    },
  });
  const conversation = await open(script);
  const events = collect(conversation);
  conversation.send('go');
  await until(() => events.some((e) => e.kind === 'turn_end'));
  const ends = events.filter((e) => e.kind === 'task' && e.state !== 'started' && e.state !== 'progress');
  expect(ends.map((e) => e.kind === 'task' && [e.callId, e.state, e.summary])).toEqual([['call_3', 'failed', 'no more subagents'], ['call_1', 'completed', undefined]]);
});

test('a command left running is a background process: it is listed, and it ends as a process when agy says so after the turn', async () => {
  const run = { CommandLine: 'python3 -m http.server', IsDaemon: true };
  const script = server({
    after: {
      'session/prompt': (_p, say) => {
        update(say, { sessionUpdate: 'tool_call', toolCallId: 'd1', name: 'run_command', rawInput: run });
        say({ id: promptId(script), result: { stopReason: 'end_turn' } });
      },
    },
  });
  const conversation = await open(script);
  const events = collect(conversation);
  conversation.send('serve');
  await until(() => events.some((e) => e.kind === 'turn_end'));
  expect(events.find((e) => e.kind === 'background')).toEqual({ kind: 'background', tasks: [{ id: 'd1', kind: 'run_command', description: 'python3 -m http.server', agentWork: false }] });
  const before = events.length;
  // the command ends on its own, later, with a code
  update(script.transport.say, { sessionUpdate: 'tool_call_update', toolCallId: 'd1', name: 'run_command', status: 'completed', rawOutput: { output: 'bye', exit_code: 1 } });
  expect(events.slice(before)).toEqual([
    expect.objectContaining({ kind: 'process', taskId: 'd1', state: 'failed', taskType: 'run_command', text: 'python3 -m http.server' }),
    { kind: 'background', tasks: [] },
  ]);
  expect(events.slice(before).some((e) => e.kind === 'tool_end')).toBe(false); // its call was closed at the turn's end
});

test('stopping a command left running cancels the session and ends them all as stopped; a subagent cannot be stopped alone', async () => {
  const script = server({
    after: {
      'session/prompt': (_p, say) => {
        update(say, { sessionUpdate: 'tool_call', toolCallId: 'd1', name: 'run_command', rawInput: { CommandLine: 'serve a', IsDaemon: true } });
        update(say, { sessionUpdate: 'tool_call', toolCallId: 'd2', name: 'run_command', rawInput: { CommandLine: 'serve b', IsDaemon: true } });
        update(say, { sessionUpdate: 'tool_call', toolCallId: 'call_1', name: 'invoke_subagent', rawInput: launched });
        say({ id: promptId(script), result: { stopReason: 'end_turn' } });
      },
    },
  });
  const conversation = await open(script);
  const events = collect(conversation);
  conversation.send('go');
  await until(() => events.some((e) => e.kind === 'turn_end'));
  await expect(conversation.stopTask!('call_1')).rejects.toThrow(/subagent/);
  const before = events.length;
  await conversation.stopTask!('d1');
  expect(script.written.at(-1)).toMatchObject({ method: 'session/cancel', params: { sessionId: 's-1' } });
  expect(events.slice(before).map((e) => e.kind === 'process' ? [e.taskId, e.state] : e.kind)).toEqual([['d1', 'stopped'], 'background', ['d2', 'stopped'], 'background']);
  expect(events.at(-1)).toEqual({ kind: 'background', tasks: [] });
});

test('a cancelled turn ends the commands left running from earlier turns too', async () => {
  const script = server({
    after: {
      'session/prompt': (_p, say) => {
        update(say, { sessionUpdate: 'tool_call', toolCallId: 'd1', name: 'run_command', rawInput: { CommandLine: 'serve', IsDaemon: true } });
      },
    },
  });
  const conversation = await open(script);
  const events = collect(conversation);
  conversation.send('go');
  await until(() => events.some((e) => e.kind === 'tool_start'));
  const stopping = conversation.interrupt();
  await until(() => script.written.some((m) => m.method === 'session/cancel'));
  script.transport.say({ id: promptId(script), result: { stopReason: 'cancelled' } });
  await stopping;
  expect(events.filter((e) => e.kind === 'process').map((e) => e.kind === 'process' && [e.taskId, e.state])).toEqual([['d1', 'stopped']]);
  expect(events.at(-1)).toMatchObject({ kind: 'turn_end', outcome: 'interrupted' });
});

test('the launch of a subagent and its report to the main agent run without asking; any other message, or a call of the main agent that is not a launch, still asks', async () => {
  const ask = (id: string, name: string, toolCallId: string, rawInput: Wire) => ({ id, method: 'session/request_permission', params: { sessionId: 's-1', toolCall: { toolCallId, name, rawInput }, options: [{ optionId: 'allow', name: 'Allow', kind: 'allow_once' }, { optionId: 'always', name: 'Always', kind: 'allow_always' }, { optionId: 'deny', name: 'Deny', kind: 'reject_once' }] } });
  const script = server({
    after: {
      'session/prompt': (_p, say) => {
        update(say, { sessionUpdate: 'tool_call', toolCallId: 'call_1', name: 'invoke_subagent', rawInput: launched });
        say(ask('launch', 'invoke_subagent', 'call_1', launched));
        update(say, { sessionUpdate: 'tool_call', toolCallId: `${child}:call_2`, name: 'send_message', rawInput: { Message: 'done', Recipient: 's-1' } });
        say(ask('report', 'send_message', `${child}:call_2`, { Message: 'done', Recipient: 's-1' }));
        update(say, { sessionUpdate: 'tool_call', toolCallId: `${child}:call_3`, name: 'send_message', rawInput: { Message: 'psst', Recipient: 'someone-else' } });
        say(ask('other', 'send_message', `${child}:call_3`, { Message: 'psst', Recipient: 'someone-else' }));
        update(say, { sessionUpdate: 'tool_call', toolCallId: 'call_4', name: 'send_message', rawInput: { Message: 'hello', Recipient: 's-1' } });
        say(ask('main', 'send_message', 'call_4', { Message: 'hello', Recipient: 's-1' }));
      },
    },
  });
  const conversation = await open(script);
  const events = collect(conversation);
  conversation.send('go');
  await until(() => events.filter((e) => e.kind === 'approval').length === 2);
  const reply = (id: string) => script.written.find((m) => m.id === id);
  expect(reply('launch')).toEqual({ jsonrpc: '2.0', id: 'launch', result: { outcome: { outcome: 'selected', optionId: 'allow' } } });
  expect(reply('report')).toEqual({ jsonrpc: '2.0', id: 'report', result: { outcome: { outcome: 'selected', optionId: 'allow' } } });
  expect(events.filter((e) => e.kind === 'approval').map((e) => e.kind === 'approval' && e.approvalId)).toEqual(['other', 'main']);
  expect(reply('other')).toBeUndefined();
});

const promptIds = (script: ReturnType<typeof server>) => script.written.filter((m) => m.method === 'session/prompt').map((m) => m.id);

test('steering mid-turn sends a second session/prompt, accumulates the superseded prompt usage without ending the turn, and emits one turn_end with combined usage', async () => {
  const script = server();
  const conversation = await open(script);
  const events = collect(conversation);
  conversation.send('run step 1 then step 2');
  await until(() => promptIds(script).length === 1);
  const firstId = promptIds(script)[0]!;

  // Step 1 tool is still running when the person steers.
  update(script.transport.say, { sessionUpdate: 'tool_call', toolCallId: 'c1', name: 'run_command', rawInput: { CommandLine: 'node step.mjs 1 5' } });
  update(script.transport.say, { sessionUpdate: 'usage_update', used: 400, size: 1000 });

  await conversation.steer!('skip step 2 and say STEERED');
  await until(() => promptIds(script).length === 2);
  const secondId = promptIds(script)[1]!;
  expect(script.written.filter((m) => m.method === 'session/prompt').map((m) => m.params)).toEqual([
    { sessionId: 's-1', prompt: [{ type: 'text', text: 'run step 1 then step 2' }] },
    { sessionId: 's-1', prompt: [{ type: 'text', text: 'skip step 2 and say STEERED' }] },
  ]);

  // First prompt resolves early with end_turn and partial usage while c1 is still open.
  script.transport.say({ id: firstId, result: { stopReason: 'end_turn', usage: { inputTokens: 100, outputTokens: 20, cachedReadTokens: 50, cachedWriteTokens: 10, thoughtTokens: 5 } } });
  await new Promise((resolve) => setTimeout(resolve, 10));
  expect(events.some((e) => e.kind === 'turn_end')).toBe(false);
  expect(events.some((e) => e.kind === 'tool_end')).toBe(false);

  // c1 completes after the superseded prompt resolved, then the steered work runs and finishes.
  update(script.transport.say, { sessionUpdate: 'tool_call_update', toolCallId: 'c1', name: 'run_command', status: 'completed', rawOutput: { output: 'ok', exit_code: 0 } });
  update(script.transport.say, { sessionUpdate: 'agent_message_chunk', content: { type: 'text', text: 'STEERED' } });
  update(script.transport.say, { sessionUpdate: 'usage_update', used: 650, size: 1000 });
  script.transport.say({ id: secondId, result: { stopReason: 'end_turn', usage: { inputTokens: 150, outputTokens: 30, cachedReadTokens: 70, cachedWriteTokens: 5, thoughtTokens: 8 } } });
  await until(() => events.some((e) => e.kind === 'turn_end'));

  expect(events.filter((e) => e.kind === 'turn_end')).toEqual([
    {
      kind: 'turn_end',
      outcome: 'ok',
      model: 'gemini-4-neon',
      usage: { inputTokens: 250, outputTokens: 50, cacheReadInputTokens: 120, cacheCreationInputTokens: 15, thoughtTokens: 13, contextTokens: 650, contextWindow: 1000 },
    },
  ]);
  expect(events.filter((e) => e.kind !== 'delta')).toEqual([
    { kind: 'tool_start', callId: 'c1', tool: 'run_command', arg: 'node step.mjs 1 5' },
    { kind: 'tool_end', callId: 'c1', tool: 'run_command', status: 'ok', output: ['ok'] },
    { kind: 'assistant', text: 'STEERED' },
    expect.objectContaining({ kind: 'turn_end', outcome: 'ok' }),
  ]);
});

test('multiple steers in one turn accumulate usage across every superseded prompt and emit one turn_end when the latest resolves', async () => {
  const script = server();
  const conversation = await open(script);
  const events = collect(conversation);
  conversation.send('first');
  await until(() => promptIds(script).length === 1);
  update(script.transport.say, { sessionUpdate: 'usage_update', used: 300, size: 1000 });

  await conversation.steer!('second');
  await until(() => promptIds(script).length === 2);
  const [id1, id2] = promptIds(script);
  script.transport.say({ id: id1!, result: { stopReason: 'end_turn', usage: { inputTokens: 10, outputTokens: 4 } } });
  await new Promise((resolve) => setTimeout(resolve, 10));
  expect(events.some((e) => e.kind === 'turn_end')).toBe(false);

  await conversation.steer!('third');
  await until(() => promptIds(script).length === 3);
  const id3 = promptIds(script)[2]!;
  script.transport.say({ id: id2!, result: { stopReason: 'end_turn', usage: { inputTokens: 20, outputTokens: 6 } } });
  await new Promise((resolve) => setTimeout(resolve, 10));
  expect(events.some((e) => e.kind === 'turn_end')).toBe(false);

  update(script.transport.say, { sessionUpdate: 'agent_message_chunk', content: { type: 'text', text: 'final' } });
  script.transport.say({ id: id3, result: { stopReason: 'end_turn', usage: { inputTokens: 30, outputTokens: 10 } } });
  await until(() => events.some((e) => e.kind === 'turn_end'));

  expect(events.filter((e) => e.kind === 'turn_end')).toEqual([
    { kind: 'turn_end', outcome: 'ok', model: 'gemini-4-neon', usage: { inputTokens: 60, outputTokens: 20, contextTokens: 300, contextWindow: 1000 } },
  ]);
});

test('a superseded prompt rejection is ignored while the steered prompt runs, and a latest prompt rejection closes the turn with accumulated usage', async () => {
  const script = server();
  const conversation = await open(script);
  const events = collect(conversation);
  conversation.send('first');
  await until(() => promptIds(script).length === 1);
  await conversation.steer!('second');
  await until(() => promptIds(script).length === 2);
  const [id1, id2] = promptIds(script);

  // Older prompt rejects after being superseded: no error, no turn_end.
  script.transport.say({ id: id1!, error: { code: -32800, message: 'superseded' } });
  await new Promise((resolve) => setTimeout(resolve, 10));
  expect(events.some((e) => e.kind === 'error' || e.kind === 'turn_end')).toBe(false);

  // Steer again, let id2 resolve with usage, then fail id3.
  await conversation.steer!('third');
  await until(() => promptIds(script).length === 3);
  const id3 = promptIds(script)[2]!;
  script.transport.say({ id: id2!, result: { stopReason: 'end_turn', usage: { inputTokens: 40, outputTokens: 12 } } });
  await new Promise((resolve) => setTimeout(resolve, 10));
  expect(events.some((e) => e.kind === 'turn_end')).toBe(false);

  script.transport.say({ id: id3, error: { code: -32603, message: 'boom' } });
  await until(() => events.some((e) => e.kind === 'turn_end'));
  expect(events.filter((e) => e.kind === 'error')).toHaveLength(1);
  expect(events.filter((e) => e.kind === 'turn_end')).toEqual([
    { kind: 'turn_end', outcome: 'error', model: 'gemini-4-neon', usage: { inputTokens: 40, outputTokens: 12 } },
  ]);
});

test('steering while text and thinking are streaming does not split the message mid-chunk and emits one turn_end with combined usage', async () => {
  const script = server();
  const conversation = await open(script);
  const events = collect(conversation);
  conversation.send('write a long story');
  await until(() => promptIds(script).length === 1);
  update(script.transport.say, { sessionUpdate: 'agent_thought_chunk', content: { type: 'text', text: 'planning' } });
  update(script.transport.say, { sessionUpdate: 'agent_message_chunk', content: { type: 'text', text: 'Part 1' } });

  await conversation.steer!('stop and say DONE');
  expect(events.some((e) => e.kind === 'assistant' || e.kind === 'reasoning' || e.kind === 'turn_end')).toBe(false);

  await until(() => promptIds(script).length === 2);
  const [id1, id2] = promptIds(script);
  script.transport.say({ id: id1!, result: { stopReason: 'end_turn', usage: { inputTokens: 10, outputTokens: 5 } } });
  update(script.transport.say, { sessionUpdate: 'agent_message_chunk', content: { type: 'text', text: '\n\nDONE' } });
  script.transport.say({ id: id2!, result: { stopReason: 'end_turn', usage: { inputTokens: 15, outputTokens: 3 } } });
  await until(() => events.some((e) => e.kind === 'turn_end'));

  expect(events.filter((e) => e.kind !== 'delta')).toEqual([
    { kind: 'reasoning', text: 'planning' },
    { kind: 'assistant', text: 'Part 1\n\nDONE' },
    { kind: 'turn_end', outcome: 'ok', model: 'gemini-4-neon', usage: { inputTokens: 25, outputTokens: 8 } },
  ]);
});

test('steering when no turn is open starts a normal turn cleanly without dropping the message', async () => {
  const script = server({
    after: {
      'session/prompt': (_params, say) => {
        update(say, { sessionUpdate: 'agent_message_chunk', content: { type: 'text', text: 'Hello' } });
        say({ id: promptIds(script).at(-1)!, result: { stopReason: 'end_turn', usage: { inputTokens: 5, outputTokens: 2 } } });
      },
    },
  });
  const conversation = await open(script);
  const events = collect(conversation);
  await conversation.steer!('hi there');
  await until(() => events.some((e) => e.kind === 'turn_end'));
  expect(script.written.find((m) => m.method === 'session/prompt')!.params).toEqual({ sessionId: 's-1', prompt: [{ type: 'text', text: 'hi there' }] });
  expect(events.filter((e) => e.kind !== 'delta')).toEqual([
    { kind: 'assistant', text: 'Hello' },
    { kind: 'turn_end', outcome: 'ok', model: 'gemini-4-neon', usage: { inputTokens: 5, outputTokens: 2 } },
  ]);
});

test('steering after the agy process ended rejects instead of starting a turn', async () => {
  const script = server();
  const conversation = await open(script);
  script.transport.exit();
  await expect(conversation.steer!('late')).rejects.toThrow('ended');
});
