import { expect, test } from 'vitest';
import { AGY_ACP_VERSION, agyChatRunner, familiesOf, type AgyTransport } from './agy.ts';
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

const open = (script: ReturnType<typeof server>, args: Parameters<ReturnType<typeof agyChatRunner>['open']>[0] extends infer A ? Partial<A> : never = {}) =>
  agyChatRunner({ resolve: () => 'agy', spawn: () => script.transport }).open({ folder: '/work', env: {}, ...args });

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

test('a conversation lists its models with their levels, its effort and its access, the access as the composer names it', async () => {
  const conversation = await open(server());
  const [access, model, effort] = conversation.options;
  expect(access).toMatchObject({ id: 'permissionMode', current: 'default' });
  expect(access!.values.map((v) => v.id)).toEqual(['default', 'acceptEdits', 'auto', 'plan']);
  expect(model!.values.map((v) => [v.id, v.efforts])).toEqual([['gemini-4-neon', ['low', 'medium', 'high', 'xhigh']], ['claude-sonnet-5-5', ['low', 'high']], ['gemini-pro-orchestrator', []]]);
  expect(effort).toMatchObject({ id: 'effort', current: 'high' });
  expect(conversation.nativeId).toBe('s-1');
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
  const script = server({ after: { 'session/prompt': (_params, say) => (say(request('mcp_carrier-chat_history')), say(request('run_command'))) } });
  const conversation = await open(script, { child: true, mcp: { serverName: 'carrier-chat', url: 'http://127.0.0.1:1/mcp', token: 'tok', tools: ['history'] } });
  const events = collect(conversation);
  conversation.send('go');
  await until(() => events.some((e) => e.kind === 'approval'));
  expect(script.written.find((m) => m.id === 'mcp_carrier-chat_history')).toEqual({ jsonrpc: '2.0', id: 'mcp_carrier-chat_history', result: { outcome: { outcome: 'selected', optionId: 'allow' } } });
  expect(events.filter((e) => e.kind === 'approval')).toHaveLength(1);
  expect((events.find((e) => e.kind === 'approval') as Extract<ChatEvent, { kind: 'approval' }>).choices.map((c) => c.id)).toEqual(['allow', 'deny']);
  // the MCP is handed over in the session, its token in the header and not in the arguments
  expect(script.written.find((m) => m.method === 'session/new')!.params.mcpServers).toEqual([{ type: 'http', name: 'carrier-chat', url: 'http://127.0.0.1:1/mcp', headers: [{ name: 'Authorization', value: 'Bearer tok' }] }]);
});

test('a request of the server the adapter does not serve is refused, so it never holds a turn', async () => {
  const script = server();
  await open(script);
  script.transport.say({ id: 9, method: 'fs/read_text_file', params: {} });
  expect(script.written.at(-1)).toMatchObject({ id: 9, error: { code: -32601 } });
});

test('a cancel ends the turn as interrupted once agy answers its prompt', async () => {
  const script = server({
    after: {
      'session/prompt': (_params, say) => update(say, { sessionUpdate: 'agent_message_chunk', content: { type: 'text', text: 'wor' } }),
    },
  });
  const conversation = await open(script);
  const events = collect(conversation);
  conversation.send('go');
  await until(() => events.some((e) => e.kind === 'delta'));
  const stopping = conversation.interrupt();
  await until(() => script.written.some((m) => m.method === 'session/cancel'));
  expect(script.written.find((m) => m.method === 'session/cancel')).toEqual({ jsonrpc: '2.0', method: 'session/cancel', params: { sessionId: 's-1' } });
  script.transport.say({ id: script.written.find((m) => m.method === 'session/prompt')!.id, result: { stopReason: 'cancelled' } });
  await stopping;
  expect(events.at(-1)).toMatchObject({ kind: 'turn_end', outcome: 'interrupted' });
  expect(events.at(-2)).toEqual({ kind: 'assistant', text: 'wor' });
});

test('an account out of quota is a usage limit, and any other stop is an error', async () => {
  for (const [stopReason, reason] of [['refusal', 'usage_limit'], ['max_tokens', undefined]] as const) {
    const script = server({ after: { 'session/prompt': (_params, say) => say({ id: script.written.find((m) => m.method === 'session/prompt')!.id, result: { stopReason } }) } });
    const conversation = await open(script);
    const events = collect(conversation);
    conversation.send('go');
    await until(() => events.some((e) => e.kind === 'turn_end'));
    expect(events.find((e) => e.kind === 'error')).toMatchObject(reason === undefined ? {} : { reason });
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
  await expect(agyChatRunner({ resolve: () => { throw new Error('none'); }, spawn: () => server().transport }).open({ folder: '/work', env: {} })).rejects.toMatchObject({ code: 'agent.notInstalled' });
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
  expect(events.map((e) => e.kind)).toEqual(['error', 'turn_end']);
  expect(ended).toBe(1);
});
