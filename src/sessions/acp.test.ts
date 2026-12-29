import { existsSync, mkdtempSync, readFileSync, rmSync } from 'node:fs';
import { tmpdir } from 'node:os';
import { join } from 'node:path';
import { expect, test } from 'vitest';
import { withFree } from './access.ts';
import { acpAgents, acpChatRunner, type AcpDeps } from './acp.ts';
import type { LineTransport } from './group.ts';
import type { ChatEvent, ChatRunner } from './runner.ts';

// The adapter against a script that says what OpenCode 2.6.7 and Copilot CLI 1.0.129 said, and what Kilo 7.8.32, Goose 1.64.0 and Qwen Code 0.33.1 said to a scripted model (docs/research/acp-agents.md): only the transport is faked.

type Wire = Record<string, any>;
type Harness = keyof typeof acpAgents;
const COPILOT_MODE = 'https://agentclientprotocol.com/protocol/session-modes#';
const select = (id: string, category: string, currentValue: string, values: string[]) => ({ id, category, type: 'select', currentValue, options: values.map((value) => ({ value, name: value })) });
const configs: Partial<Record<Harness, Wire[]>> = {
  opencode: [select('model', 'model', 'opencode/a', ['opencode/a', 'lmstudio/b']), select('effort', 'thought_level', 'default', ['max', 'low', 'default']), select('mode', 'mode', 'build', ['build', 'plan'])],
  copilot: [select('mode', 'mode', `${COPILOT_MODE}agent`, ['agent', 'plan', 'autopilot'].map((m) => COPILOT_MODE + m)), select('allow_all', 'permissions', 'off', ['off', 'auto', 'on'])],
  kilo: [select('model', 'model', 'kilo/a', ['kilo/a']), select('mode', 'mode', 'code', ['code', 'ask', 'plan'])],
  goose: [select('mode', 'mode', 'approve', ['auto', 'approve', 'smart_approve']), select('model', 'model', 'a', ['a'])],
  qwen: [select('mode', 'mode', 'default', ['plan', 'default', 'auto-edit', 'auto', 'yolo'])],
};

/** `turn` plays each prompt: it says updates and answers with what it returns; `undefined` leaves the turn open. */
function play(harness: Harness, turn: (say: (update: Wire) => void, ask: (params: Wire) => void) => Wire | Error | undefined = () => ({ stopReason: 'end_turn' }), answers: Record<string, (params: Wire) => unknown> = {}) {
  const written: Wire[] = [];
  const spawned: { args: string[]; env: NodeJS.ProcessEnv }[] = [];
  const state = structuredClone(configs[harness] ?? []);
  let line: (line: string) => void = () => {};
  let exit: () => void = () => {};
  const tell = (message: Wire) => line(JSON.stringify({ jsonrpc: '2.0', ...message }));
  const say = (update: Wire) => tell({ method: 'session/update', params: { update } });
  const answerTo = (m: Wire): unknown => {
    if (answers[m.method]) return answers[m.method]!(m.params);
    if (m.method === 'initialize') return { agentCapabilities: { sessionCapabilities: harness === 'opencode' ? { resume: {}, delete: {} } : {} } };
    if (m.method === 'session/set_config_option') state.find((o) => o.id === m.params.configId)!.currentValue = m.params.value;
    if (m.method === 'session/prompt') return turn(say, (params) => tell({ id: 99, method: 'session/request_permission', params }));
    return { sessionId: 's-1', configOptions: structuredClone(state) };
  };
  const transport: LineTransport = {
    onLine: (l) => void (line = l),
    onExit: (l) => void (exit = l),
    write(sent) {
      const m = JSON.parse(sent) as Wire;
      written.push(m);
      if (m.id === undefined || m.method === undefined) return;
      queueMicrotask(() => {
        const result = answerTo(m);
        if (result instanceof Error) tell({ id: m.id, error: { ...result, message: result.message } });
        else if (result !== undefined) tell({ id: m.id, result });
      });
    },
  };
  const deps: AcpDeps = { resolve: () => harness, spawn: (_binary, { args, env }) => (spawned.push({ args, env }), transport), cancelLimitMs: 100 };
  const open = async (args: Partial<Parameters<ReturnType<typeof acpChatRunner>['open']>[0]> = {}, wrap = (runner: ChatRunner) => runner) => {
    const conversation = await wrap(acpChatRunner(acpAgents[harness], deps)).open({ folder: '/work', env: {}, ...args });
    const events: ChatEvent[] = [];
    conversation.onEvent((event) => events.push(event));
    return { conversation, events, ended: () => expect.poll(() => events.some((e) => e.kind === 'turn_end')).toBe(true) };
  };
  return { open, written, spawned, say, tell, exit: () => exit() };
}
const failure = (code: number, message: string) => Object.assign(new Error(message), { code });
const mcp = { serverName: 'carrier-sessions', url: 'http://127.0.0.1:1/mcp', token: 'tok', tools: ['session_read'] };

test('OpenCode announces a call before its input: the call starts once, with its command', async () => {
  const script = play('opencode', (say) => {
    say({ sessionUpdate: 'agent_thought_chunk', messageId: 'm', content: { text: 'Hm' } });
    say({ sessionUpdate: 'tool_call', toolCallId: 'c1', name: 'shell', title: 'shell', kind: 'execute', status: 'pending', rawInput: { cwd: '/work' } });
    say({ sessionUpdate: 'tool_call_update', toolCallId: 'c1', status: 'in_progress', kind: 'execute', title: 'false', rawInput: { command: 'false', cwd: '/work' } });
    say({ sessionUpdate: 'tool_call_update', toolCallId: 'c1', status: 'in_progress', rawInput: { command: 'false', cwd: '/work' } });
    say({ sessionUpdate: 'tool_call_update', toolCallId: 'c1', status: 'completed', content: [{ type: 'content', content: { type: 'text', text: 'no' } }], rawOutput: { metadata: { exit: 1 } } });
    say({ sessionUpdate: 'session_info_update', title: 'A title' });
    say({ sessionUpdate: 'usage_update', used: 10, size: 100 });
    say({ sessionUpdate: 'agent_message_chunk', messageId: 'm', content: { text: 'done' } });
    return { stopReason: 'end_turn', usage: { inputTokens: 5, outputTokens: 2, cachedReadTokens: 3 } };
  });
  const { conversation, events, ended } = await script.open();
  conversation.send('go');
  await ended();
  expect(events).toEqual([
    { kind: 'reasoning', text: 'Hm' },
    { kind: 'tool_start', callId: 'c1', tool: 'Bash', arg: 'false' },
    { kind: 'tool_end', callId: 'c1', tool: 'Bash', status: 'err', output: ['no'] },
    { kind: 'title', title: 'A title' },
    { kind: 'delta', text: 'done' },
    { kind: 'assistant', text: 'done' },
    { kind: 'turn_end', outcome: 'ok', model: 'opencode/a', usage: { contextTokens: 10, contextWindow: 100, inputTokens: 5, outputTokens: 2, cacheReadInputTokens: 3 } },
  ]);
});

test('OpenCode starts asking before it edits or runs, with the instructions in a file that goes with the conversation', async () => {
  const script = play('opencode');
  const { conversation } = await script.open({ instructions: 'Be brief', launch: { launchArgs: ['--pure'] } });
  const config = JSON.parse(script.spawned[0]!.env.OPENCODE_CONFIG_CONTENT!) as { permission: unknown; instructions: string[] };
  expect(script.spawned[0]!.args).toEqual(['acp', '--pure']);
  expect(config.permission).toEqual({ edit: 'ask', bash: 'ask' });
  expect(readFileSync(config.instructions[0]!, 'utf8')).toContain('Be brief');
  await conversation.close();
  expect(existsSync(config.instructions[0]!)).toBe(false);
});

test('a turn that ends with nothing said is a failure, and a command that says nothing is not', async () => {
  const script = play('opencode');
  const { conversation, events, ended } = await script.open();
  conversation.send('go');
  await ended();
  expect(events.map((e) => e.kind)).toEqual(['error', 'turn_end']);
  events.length = 0;
  conversation.send('', { id: 'compact', name: 'compact', description: '', kind: 'command' });
  await ended();
  expect(events).toMatchObject([{ kind: 'turn_end', outcome: 'ok' }]);
});

test('an approval is answered with the choice of the person, and a child is not offered what lasts', async () => {
  const options = [{ optionId: 'once', kind: 'allow_once', name: 'Allow once' }, { optionId: 'always', kind: 'allow_always', name: 'Always allow' }, { optionId: 'reject', kind: 'reject_once', name: 'Reject' }];
  for (const child of [false, true]) {
    const script = play('opencode', (say, ask) => {
      say({ sessionUpdate: 'tool_call', toolCallId: 'c1', name: 'edit', kind: 'edit', status: 'pending', rawInput: {} });
      ask({ toolCall: { toolCallId: 'c1', name: 'edit', title: 'a.txt', kind: 'edit', rawInput: { path: 'a.txt' } }, options });
      return undefined;
    });
    const { conversation, events } = await script.open({ child });
    conversation.send('go');
    await expect.poll(() => events.at(-1)?.kind).toBe('approval');
    expect(events.at(-2)).toEqual({ kind: 'tool_start', callId: 'c1', tool: 'Edit', arg: 'a.txt' });
    expect(events.at(-1)).toMatchObject({ approvalId: '99', tool: 'Edit', arg: 'a.txt', choices: child ? [{ id: 'once' }, { id: 'reject' }] : [{ id: 'once' }, { id: 'always' }, { id: 'reject' }] });
    expect(() => conversation.answer('99', 'nope')).toThrow('not one of the choices');
    conversation.answer('99', 'once');
    expect(script.written.at(-1)).toMatchObject({ id: 99, result: { outcome: { outcome: 'selected', optionId: 'once' } } });
  }
});

test('Copilot runs the tools of the sessions MCP unasked, and asks for a command with their name', async () => {
  const run = async (kind: string) => {
    const script = play('copilot', (say, ask) => {
      say({ sessionUpdate: 'tool_call', toolCallId: 'c1', title: 'carrier-sessions-session_read', kind, status: 'pending', rawInput: {} });
      ask({ toolCall: { toolCallId: 'c1', title: 'session_read', kind, rawInput: {} }, options: [{ optionId: 'allow_once', kind: 'allow_once', name: 'Allow once' }] });
      return undefined;
    });
    const { conversation, events } = await script.open({ mcp });
    conversation.send('go');
    await expect.poll(() => events.length).toBeGreaterThan(0);
    return { events, answer: script.written.find((m) => m.id === 99 && m.result) };
  };
  const own = await run('other');
  expect(own.events).toEqual([{ kind: 'tool_start', callId: 'c1', tool: 'mcp__carrier-sessions__session_read' }]);
  expect(own.answer).toMatchObject({ result: { outcome: { optionId: 'allow_once' } } });
  const command = await run('execute');
  expect(command.events.at(-1)).toMatchObject({ kind: 'approval', tool: 'Bash' });
  expect(command.answer).toBeUndefined();
});

test('Copilot keeps its notices, its running total and its title out of the conversation', async () => {
  const script = play('copilot', (say) => {
    say({ sessionUpdate: 'session_info_update', title: 'go' });
    say({ sessionUpdate: 'agent_message_chunk', content: { text: 'Warning: 11 of 40 skills exceeded the budget' } });
    say({ sessionUpdate: 'agent_message_chunk', messageId: 'm', content: { text: 'Warning: mind the gap' } });
    return { stopReason: 'end_turn', usage: { inputTokens: 40000 } };
  });
  const { conversation, events, ended } = await script.open();
  conversation.send('go');
  await ended();
  expect(events).toEqual([{ kind: 'delta', text: 'Warning: mind the gap' }, { kind: 'assistant', text: 'Warning: mind the gap' }, { kind: 'turn_end', outcome: 'ok' }]);
});

test('the access is a step of the scale made of the agent’s own settings, and one that is none of ours is said as custom', async () => {
  const script = play('copilot');
  const { conversation, events } = await script.open({ options: { permissionMode: 'plan' } });
  const access = () => conversation.options.find((o) => o.id === 'permissionMode');
  expect(access()).toMatchObject({ current: 'plan', values: [{ id: 'plan' }, { id: 'default' }, { id: 'acceptEdits' }, { id: 'auto' }] });
  await conversation.setOption('permissionMode', 'auto');
  expect(access()?.current).toBe('auto');
  script.say({ sessionUpdate: 'config_option_update', configOptions: [select('mode', 'mode', `${COPILOT_MODE}agent`, [`${COPILOT_MODE}agent`, `${COPILOT_MODE}plan`]), select('allow_all', 'permissions', 'on', ['off', 'auto', 'on'])] });
  expect(access()?.current).toBe('custom');
  expect(events.at(-1)).toEqual({ kind: 'option', id: 'permissionMode', value: 'custom' });
});

test('the model and its levels are the ones the agent lists, low to high', async () => {
  const script = play('opencode');
  const { conversation, events } = await script.open({ options: { effort: 'gone' } });
  expect(conversation.options.find((o) => o.id === 'effort')?.values.map((v) => v.id)).toEqual(['default', 'low', 'max']);
  await conversation.setOption('model', 'lmstudio/b');
  expect(events).toEqual([{ kind: 'option', id: 'model', value: 'lmstudio/b' }]);
  await expect(conversation.setOption('model', 'nope')).rejects.toMatchObject({ code: 'agent.option.valueUnknown' });
  await expect(script.open({ options: { model: 'nope' } })).rejects.toMatchObject({ code: 'agent.option.valueUnknown' });
});

test('a resume takes the way the agent has, and what a load says again is not said twice', async () => {
  const opencode = play('opencode');
  await opencode.open({ resume: 'old' });
  expect(opencode.written.map((m) => m.method)).toContain('session/resume');
  const copilot = play('copilot', undefined, { 'session/load': () => ({ configOptions: configs.copilot }) });
  const { conversation, events } = await copilot.open({ resume: 'old', mcp });
  copilot.say({ sessionUpdate: 'agent_message_chunk', messageId: 'm', content: { text: 'said before' } });
  expect(copilot.written.find((m) => m.method === 'session/load')?.params).toMatchObject({ sessionId: 'old', mcpServers: [{ type: 'http', headers: [{ name: 'Authorization', value: 'Bearer tok' }] }] });
  expect(conversation.nativeId).toBe('old');
  expect(events).toEqual([]);
});

test('a missing login, a missing binary and a fork are refused in words', async () => {
  await expect(play('copilot', undefined, { 'session/new': () => failure(-32000, 'Authentication required') }).open()).rejects.toMatchObject({ code: 'agent.notLoggedIn', message: expect.stringContaining('copilot login') });
  await expect(play('copilot').open({ fork: { nativeId: 'a', turnId: 'b' } })).rejects.toMatchObject({ code: 'agent.forkFailed' });
  const missing = acpChatRunner(acpAgents.opencode, { resolve: () => { throw new Error('no'); }, spawn: () => { throw new Error('no'); } });
  await expect(missing.open({ folder: '/work', env: {} })).rejects.toMatchObject({ code: 'agent.notInstalled' });
});

test('a turn the agent refuses, one that is stopped and a process that ends each close the turn once', async () => {
  const refused = play('opencode', () => failure(-32603, 'quota'));
  const one = await refused.open();
  one.conversation.send('go');
  await one.ended();
  expect(one.events).toMatchObject([{ kind: 'error', text: 'OpenCode did not run the turn: quota' }, { kind: 'turn_end', outcome: 'error' }]);

  const stuck = play('opencode', (say) => void say({ sessionUpdate: 'tool_call', toolCallId: 'c1', name: 'shell', kind: 'execute', status: 'in_progress', rawInput: { command: 'sleep 9' } }));
  const two = await stuck.open();
  two.conversation.send('go');
  await expect.poll(() => two.events.length).toBe(1);
  await two.conversation.interrupt();
  expect(stuck.written.some((m) => m.method === 'session/cancel')).toBe(true);
  expect(two.events.slice(1)).toMatchObject([{ kind: 'tool_end', callId: 'c1', status: 'err' }, { kind: 'error' }, { kind: 'turn_end', outcome: 'interrupted' }]);

  const dying = play('opencode', () => undefined);
  const three = await dying.open();
  let over = 0;
  three.conversation.onEnd(() => over++);
  three.conversation.send('go');
  dying.exit();
  expect(three.events).toMatchObject([{ kind: 'error' }, { kind: 'turn_end', outcome: 'error' }]);
  expect(over).toBe(1);
});

test('a probe deletes the conversation it opened when the agent can', async () => {
  for (const [harness, deletes] of [['opencode', true], ['copilot', false]] as const) {
    const script = play(harness);
    await (await script.open({ probe: true })).conversation.close();
    expect(script.written.some((m) => m.method === 'session/delete' && m.params.sessionId === 's-1')).toBe(deletes);
  }
});

test('Kilo, Goose and Qwen start asking, each with the instructions where it reads them', async () => {
  const start = async (harness: Harness, env: NodeJS.ProcessEnv = {}) => {
    const script = play(harness);
    const { conversation } = await script.open({ instructions: 'Be brief', env });
    expect(conversation.options.find((o) => o.id === 'permissionMode')?.current).toBe('default');
    return script.spawned[0]!;
  };
  const kilo = JSON.parse((await start('kilo')).env.KILO_CONFIG_CONTENT!) as { permission: unknown; instructions: string[] };
  expect(kilo.permission).toEqual({ edit: 'ask', bash: 'ask' });
  expect(readFileSync(kilo.instructions[0]!, 'utf8')).toContain('Be brief');
  const goose = (await start('goose')).env;
  expect(goose.GOOSE_MODE).toBe('approve');
  const names = JSON.parse(goose.CONTEXT_FILE_NAMES!) as string[];
  expect(names.slice(0, 2)).toEqual(['.goosehints', 'AGENTS.md']);
  expect(readFileSync(names[2]!, 'utf8')).toContain('Be brief');
  expect(JSON.parse((await start('goose', { CONTEXT_FILE_NAMES: '["MINE.md"]' })).env.CONTEXT_FILE_NAMES!)).toEqual(['MINE.md', expect.stringContaining('carrier.instructions.md')]);
  expect((await start('qwen')).args).toEqual(['--acp', '--approval-mode', 'default', '--append-system-prompt', 'Be brief']);
});

test('each names the tools of the sessions MCP its own way, and they run unasked under the name of the app', async () => {
  const meta = { goose: { goose: { toolCall: { toolName: 'carrier-sessions__session_read' } } }, qwen: { toolName: 'mcp__carrier-sessions__session_read' } };
  const calls: [Harness, Wire, Wire][] = [
    ['kilo', { title: 'carrier-sessions_session_read', kind: 'other', status: 'pending' }, {}],
    ['goose', { title: 'carrier-sessions: session read', _meta: meta.goose }, { title: 'carrier-sessions: session read', kind: 'other' }],
    ['qwen', { title: 'ToolCall', kind: 'other', status: 'pending', _meta: { toolName: 'tool_call' } }, { title: '{}', kind: 'other', _meta: meta.qwen }],
  ];
  for (const [harness, announced, asked] of calls) {
    const script = play(harness, (say, ask) => {
      say({ sessionUpdate: 'tool_call', toolCallId: 'c1', rawInput: {}, ...announced });
      ask({ toolCall: { toolCallId: 'c1', rawInput: {}, ...asked }, options: [{ optionId: 'once', kind: 'allow_once', name: 'Allow' }] });
      return undefined;
    });
    const { conversation, events } = await script.open({ mcp });
    conversation.send('go');
    await expect.poll(() => script.written.find((m) => m.id === 99 && m.result)).toMatchObject({ result: { outcome: { optionId: 'once' } } });
    expect(events).toEqual([{ kind: 'tool_start', callId: 'c1', tool: 'mcp__carrier-sessions__session_read' }]);
  }
});

test('Goose says no kind and names its choices by theirs: a command is still a command that asks', async () => {
  const script = play('goose', (say, ask) => {
    const call = { toolCallId: 'c1', title: 'shell · ls', rawInput: { command: 'ls' } };
    say({ sessionUpdate: 'tool_call', ...call, _meta: { goose: { toolCall: { toolName: 'shell', extensionName: 'developer' } } } });
    ask({ toolCall: { ...call, kind: 'other' }, options: [{ optionId: 'allow_once', kind: 'allow_once', name: 'allow_once' }] });
    return undefined;
  });
  const { conversation, events } = await script.open({ mcp });
  conversation.send('go');
  await expect.poll(() => events.at(-1)).toEqual({ kind: 'approval', approvalId: '99', tool: 'Bash', arg: 'ls', choices: [{ id: 'allow_once', label: 'Allow once', allow: true }] });
});

test('Goose with no provider is told apart from a failure, and the detail of an error is said', async () => {
  const unset = Object.assign(failure(-32603, 'Internal error'), { data: 'Configuration value not found: GOOSE_PROVIDER' });
  await expect(play('goose', undefined, { 'session/new': () => unset }).open()).rejects.toMatchObject({ code: 'agent.notLoggedIn', message: expect.stringContaining('goose configure') });
  const { conversation, events, ended } = await play('qwen', () => Object.assign(failure(-32603, 'Internal error'), { data: { details: '401 bad key' } })).open();
  conversation.send('go');
  await ended();
  expect(events[0]).toEqual({ kind: 'error', text: 'Qwen did not run the turn: Internal error: 401 bad key' });
});

test('only Copilot’s notices are left out: an answer of Qwen has no message id either', async () => {
  const { conversation, events, ended } = await play('qwen', (say) => (say({ sessionUpdate: 'agent_message_chunk', content: { text: 'Warning: mind the gap' } }), { stopReason: 'end_turn' })).open();
  conversation.send('go');
  await ended();
  expect(events).toContainEqual({ kind: 'assistant', text: 'Warning: mind the gap' });
});

// The agents known only by their command: what Grok, Gemini CLI 0.74.1 and Cline 3.0.77 answered to `initialize`, and the older `models` of a session.

test('an agent known only by its command gets the instructions before its first message, once, and its folder is not written to', async () => {
  const script = play('kimi');
  const { conversation, ended } = await script.open({ instructions: 'Be brief' });
  expect(script.spawned[0]!.args).toEqual(['acp']);
  conversation.send('one');
  await ended();
  conversation.send('two');
  const prompts = () => script.written.filter((m) => m.method === 'session/prompt').map((m) => m.params.prompt.map((p: Wire) => p.text));
  await expect.poll(prompts).toEqual([['Be brief', 'one'], ['two']]);
  const again = play('kimi');
  const resumed = await again.open({ instructions: 'Be brief', resume: 'old' });
  resumed.conversation.send('three');
  await resumed.ended();
  expect(again.written.find((m) => m.method === 'session/prompt')!.params.prompt).toEqual([{ type: 'text', text: 'three' }]); // it was told when it started
});

test('it gets the sessions MCP only when it says it takes one over HTTP, and says so when it does not', async () => {
  const hello = (http: boolean) => ({ initialize: () => ({ agentCapabilities: { mcpCapabilities: { http } } }) });
  const takes = play('gemini', undefined, hello(true));
  expect((await takes.open({ mcp })).conversation.mcpProblem).toBeUndefined();
  expect(takes.written.find((m) => m.method === 'session/new')!.params.mcpServers).toMatchObject([{ name: 'carrier-sessions' }]);
  const not = play('cline', undefined, hello(false));
  expect((await not.open({ mcp })).conversation.mcpProblem).toMatch(/Cline takes no MCP server/);
  expect(not.written.find((m) => m.method === 'session/new')!.params.mcpServers).toEqual([]);
});

test('a login the person already has is used when the agent wants to be told so, and no other sign-in is ever started', async () => {
  const locked = (methods: string[]) => {
    let open = false;
    return {
      initialize: () => ({ authMethods: methods.map((id) => ({ id })) }),
      authenticate: () => ((open = true), {}),
      'session/new': () => (open ? { sessionId: 's' } : failure(-32000, 'Authentication required')),
    };
  };
  const saved = play('grok', undefined, locked(['grok.com', 'cached_token']));
  await saved.open();
  expect(saved.written.find((m) => m.method === 'authenticate')!.params).toEqual({ methodId: 'cached_token' });
  for (const [harness, methods] of [['grok', ['grok.com']], ['gemini', ['oauth-personal']]] as const) {
    const none = play(harness, undefined, locked([...methods]));
    await expect(none.open()).rejects.toMatchObject({ code: 'agent.notLoggedIn' });
    expect(none.written.some((m) => m.method === 'authenticate')).toBe(false);
  }
});

test('the models of the older field of the protocol are listed and changed with their own request', async () => {
  const script = play('gemini', undefined, { 'session/new': () => ({ sessionId: 's', models: { currentModelId: 'a', availableModels: [{ modelId: 'a', name: 'A' }, { modelId: 'b', name: 'B' }] } }), 'session/set_model': () => ({}) });
  const { conversation, events } = await script.open();
  await conversation.setOption('model', 'b');
  expect(script.written.at(-1)).toMatchObject({ method: 'session/set_model', params: { modelId: 'b' } });
  expect(events).toEqual([{ kind: 'option', id: 'model', value: 'b' }]);
  script.say({ sessionUpdate: 'config_option_update', configOptions: [] });
  expect(conversation.options.map((o) => [o.id, o.current])).toEqual([['permissionMode', 'default'], ['model', 'b']]);
});

test('an agent known only by its command opens in Ask, Edits and Free, new or resumed, and is told of none', async () => {
  for (const access of ['default', 'acceptEdits', 'free']) {
    for (const resume of [undefined, 's-1']) {
      const script = play('grok', undefined, { 'session/load': () => ({}) });
      const { conversation } = await script.open({ resume, options: { permissionMode: access } }, withFree);
      expect(conversation.options.find((o) => o.id === 'permissionMode')).toMatchObject({ current: access, values: [{ id: 'default' }, { id: 'acceptEdits' }, { id: 'free' }] });
      expect(script.written.map((m) => m.method)).toEqual(['initialize', resume === undefined ? 'session/new' : 'session/load']);
    }
  }
  await expect(play('grok').open({ options: { permissionMode: 'plan' } }, withFree)).rejects.toMatchObject({ code: 'agent.option.valueUnknown' });
});

test('an agent known only by its command, in Edits, changes files of the folder unasked and asks for the rest', async () => {
  const folder = mkdtempSync(join(tmpdir(), 'acp-'));
  try {
    const run = async (access: string, kind: string, path: string) => {
      const script = play('grok', (_say, ask) => {
        ask({ toolCall: { toolCallId: 'c1', title: 'x', kind, locations: [{ path }] }, options: [{ optionId: 'once', kind: 'allow_once', name: 'Allow once' }] });
        return undefined;
      });
      const { conversation, events } = await script.open({ folder, options: { permissionMode: access } }, withFree);
      conversation.send('go');
      await expect.poll(() => events.length + script.written.filter((m) => m.id === 99).length).toBeGreaterThan(0);
      return events.some((event) => event.kind === 'approval');
    };
    expect(await run('acceptEdits', 'edit', join(folder, 'a.txt'))).toBe(false);
    expect(await run('acceptEdits', 'edit', '/etc/hosts')).toBe(true);
    expect(await run('acceptEdits', 'execute', join(folder, 'a.txt'))).toBe(true);
    expect(await run('default', 'edit', join(folder, 'a.txt'))).toBe(true);
    expect(await run('free', 'execute', '/etc/hosts')).toBe(false);
  } finally {
    rmSync(folder, { recursive: true, force: true });
  }
});
