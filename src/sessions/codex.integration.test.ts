import { existsSync, mkdtempSync, realpathSync, rmSync, writeFileSync } from 'node:fs';
import { tmpdir } from 'node:os';
import { join } from 'node:path';
import { afterAll, beforeAll, describe, expect, onTestFinished, test } from 'vitest';
import { argsOf, codexChatRunner, realCodexDeps } from './codex.ts';
import { endGroup } from './group.ts';
import { McpSessionRegistry, startMcpServer } from './mcp.ts';
import { capabilities } from './mcp/capabilities.ts';
import { providerRunStart } from './mcp/provider-run.ts';
import { realClock } from '../orchestration/clock.ts';
import type { ChatConversation, ChatEvent } from './runner.ts';
import { createOtherHosts } from './other-hosts.ts';

// The real Codex, through the user's own `codex` binary and login, in a temporary folder: two turns in one conversation,
// the second referring to the first, show that the context is kept; a long turn is interrupted and the same session
// answers the next message; a second process resumes the conversation by its thread id and still remembers. It sends a
// few tiny prompts at low reasoning effort, so it uses a little of the user's own plan. One forks a two-turn thread through its first turn into another folder
// (docs/specs/session-fork.md); `-t forks` runs it alone. It only runs when this is set explicitly:
//   CARRIER_IT_CODEX_CHAT=1   (optional: CARRIER_IT_CODEX_COMMAND=<path to the codex binary>, else the one on the path)
// One more test spends nothing: it starts `app-server` as the adapter does for an account that sets Auto-compact and reads the effective config
// over the protocol, to show whether `-c model_auto_compact_token_limit` reaches the server the way it does `codex exec` (the open question of docs/specs/providers-in-settings.md).
// Another has it call `provider_run_start` of the sessions MCP under each approval policy (`untrusted`, `on-request`, `never`): the call starts a child and no approval is asked.
// No token is read or printed: the agent runs with the environment of this process, as the sessions service runs it.
const enabled = process.env.CARRIER_IT_CODEX_CHAT === '1';

describe.skipIf(!enabled)('the Codex chat adapter against the real Codex', () => {
  let folder: string;
  const open = (resume?: string) => codexChatRunner().open({ folder, resume, command: process.env.CARRIER_IT_CODEX_COMMAND, options: { effort: 'low' }, env: process.env });
  const watch = (conversation: ChatConversation) => {
    const events: ChatEvent[] = [];
    conversation.onEvent((event) => events.push(event));
    const said = (from: number) => events.slice(from).filter((e) => e.kind === 'assistant').map((e) => (e as { text: string }).text).join(' ');
    const turn = async (text: string) => {
      const from = events.length;
      conversation.send(text);
      await expect.poll(() => events.slice(from).some((e) => e.kind === 'turn_end'), { timeout: 120_000, interval: 200 }).toBe(true);
      return from;
    };
    return { events, said, turn };
  };
  let nativeId: string | undefined;
  beforeAll(() => {
    folder = realpathSync(mkdtempSync(join(tmpdir(), 'carrier-codex-chat-')));
  });
  afterAll(() => rmSync(folder, { recursive: true, force: true }));

  test('the second turn remembers the first, an interrupted turn ends as interrupted and the session answers the next message', { timeout: 300_000 }, async () => {
    const conversation = await open();
    try {
      const { events, said, turn } = watch(conversation);
      const first = await turn('Remember the secret word PINEAPPLE. Reply with just: OK');
      expect(events.at(-1)).toMatchObject({ kind: 'turn_end', outcome: 'ok' });
      expect(said(first)).toContain('OK');
      const second = await turn('What secret word did I ask you to remember? Answer with just the word.');
      expect(said(second)).toContain('PINEAPPLE');
      expect(conversation.nativeId).toMatch(/^[0-9a-f-]{36}$/);
      nativeId = conversation.nativeId;
      expect(conversation.process).toMatchObject({ pid: expect.any(Number), pgid: conversation.process!.pid });

      const long = events.length;
      conversation.send('Count from 1 to 400, one number per line, with no other text.');
      await expect.poll(() => events.slice(long).some((e) => e.kind === 'delta'), { timeout: 120_000, interval: 100 }).toBe(true); // the turn is running
      await conversation.interrupt();
      expect(events.slice(long).filter((e) => e.kind === 'turn_end')).toMatchObject([{ outcome: 'interrupted' }]);
      const after = await turn('Reply with just the word: READY');
      expect(said(after)).toContain('READY');
      expect(events.at(-1)).toMatchObject({ kind: 'turn_end', outcome: 'ok' });
    } finally {
      await conversation.close();
    }
  });

  test('a second process resumes the conversation by its thread id and still remembers it', { timeout: 180_000 }, async () => {
    expect(nativeId).toBeDefined();
    const conversation = await open(nativeId);
    try {
      const { said, turn } = watch(conversation);
      expect(conversation.nativeId).toBe(nativeId);
      expect(said(await turn('What secret word did I ask you to remember earlier? Answer with just the word.'))).toContain('PINEAPPLE');
    } finally {
      await conversation.close();
    }
  });

  test('forks a two-turn thread through the first turn: the new thread knows what the first message said, keeps the source\'s instructions, takes the MCP of the fork, and is there before its first message', { timeout: 300_000 }, async () => {
    const elsewhere = realpathSync(mkdtempSync(join(tmpdir(), 'carrier-codex-fork-')));
    onTestFinished(() => rmSync(elsewhere, { recursive: true, force: true }));
    const registry = new McpSessionRegistry(realClock);
    const server = await startMcpServer({
      registry,
      tools: [capabilities],
      sessions: { host: 'it', hosts: createOtherHosts({ clock: realClock }), exists: () => true, showPage: async () => {}, live: () => true, snapshot: (id) => ({ id, agent: 'it', harness: 'codex', folder: elsewhere, model: null, options: {} }), agents: () => [], agentOptions: () => ({}), offer: async () => [], storedEvents: () => [], storedEvent: () => undefined, toolStatuses: () => ({}), delegationRefusal: () => undefined, startChild: async () => { throw new Error('not used'); }, related: () => false, waitChildren: async () => [], listChildren: () => [], cancelChild: async () => { throw new Error('not used'); }, listSessions: () => [], createSession: async () => { throw new Error('not used'); }, createSessionOn: async () => { throw new Error('not used'); }, sendToSession: async () => { throw new Error('not used'); }, stopSession: async () => { throw new Error('not used'); }, waitSessions: async () => [] },
    });
    const mcpOf = (id: string) => ({ serverName: 'carrier-sessions', url: server.url, token: registry.issue({ sessionId: id, invocationId: id }), tools: ['capabilities'] });
    const openAt = (args: { folder: string; resume?: string; fork?: { nativeId: string; turnId: string }; mcp?: ReturnType<typeof mcpOf>; instructions?: string }) => codexChatRunner().open({ command: process.env.CARRIER_IT_CODEX_COMMAND, options: { effort: 'low' }, env: process.env, ...args });
    const opened: ChatConversation[] = [];
    const kept = async (conversation: Promise<ChatConversation>) => (opened.push(await conversation), opened.at(-1)!);
    try {
      const source = await kept(openAt({ folder, mcp: mcpOf('source'), instructions: 'The code name of this project is MANGO.' }));
      const first = watch(source);
      await first.turn('Remember the word PINEAPPLE. Reply with just: OK');
      const cut = first.events.at(-1) as Extract<ChatEvent, { kind: 'turn_end' }>;
      await first.turn('Remember the word WALRUS too. Reply with just: OK');
      await source.close();
      registry.revokeByInvocation('source'); // so only the fork's own token answers
      const from = { nativeId: source.nativeId!, turnId: cut.providerTurnId! };

      // no instructions of its own, as the host forks: 0.174.0 takes them on `thread/fork` and the model never sees them
      const fork = await kept(openAt({ folder: elsewhere, fork: from, mcp: mcpOf('fork') }));
      expect(fork.nativeId).not.toBe(source.nativeId);
      expect(fork.mcpProblem).toBeUndefined();
      const { events, said, turn } = watch(fork);
      const answer = said(await turn('Call the capabilities tool of the carrier-sessions MCP server once. Then reply with every word I asked you to remember and the code name of this project, nothing else.'));
      expect(answer).toContain('PINEAPPLE');
      expect(answer).not.toContain('WALRUS');
      expect(answer).toContain('MANGO');
      expect(events.some((e) => e.kind === 'tool_end' && e.tool === 'mcp__carrier-sessions__capabilities' && e.status === 'ok')).toBe(true);

      const unsent = await kept(openAt({ folder: elsewhere, fork: from }));
      await unsent.close();
      const resumed = await kept(openAt({ folder: elsewhere, resume: unsent.nativeId }));
      expect(resumed.nativeId).toBe(unsent.nativeId);

      const gone = '019a0000-0000-7000-8000-000000000000';
      await expect(openAt({ folder: elsewhere, fork: { ...from, turnId: gone } })).rejects.toMatchObject({ code: 'agent.forkFailed' });
      await expect(openAt({ folder: elsewhere, fork: { ...from, nativeId: gone } })).rejects.toMatchObject({ code: 'agent.forkFailed' });
    } finally {
      for (const conversation of opened) await conversation.close();
      await server.close();
      rmSync(elsewhere, { recursive: true, force: true });
    }
  });

  test('a sessions MCP that cannot be reached is reported as the conversation\'s mcpProblem, and the conversation still opens', { timeout: 60_000 }, async () => {
    const conversation = await codexChatRunner().open({ folder, command: process.env.CARRIER_IT_CODEX_COMMAND, options: { effort: 'low' }, env: process.env, mcp: { serverName: 'carrier-sessions', url: 'http://127.0.0.1:9/mcp', token: 'unused' } });
    try {
      expect(conversation.mcpProblem).toBeDefined();
    } finally {
      await conversation.close();
    }
  });

  test('the agent calls the capabilities tool of the injected carrier-sessions MCP, and the call shows as tool events', { timeout: 180_000 }, async () => {
    const registry = new McpSessionRegistry(realClock);
    const server = await startMcpServer({
      registry,
      tools: [capabilities],
      sessions: { host: 'it', hosts: createOtherHosts({ clock: realClock }), exists: () => true, showPage: async () => {}, live: () => true, snapshot: (id) => ({ id, agent: 'it', harness: 'codex', folder, model: null, options: {} }), agents: () => [], agentOptions: () => ({}), offer: async () => [], storedEvents: () => [], storedEvent: () => undefined, toolStatuses: () => ({}), delegationRefusal: () => undefined, startChild: async () => { throw new Error('not used'); }, related: () => false, waitChildren: async () => [], listChildren: () => [], cancelChild: async () => { throw new Error('not used'); }, listSessions: () => [], createSession: async () => { throw new Error('not used'); }, createSessionOn: async () => { throw new Error('not used'); }, sendToSession: async () => { throw new Error('not used'); }, stopSession: async () => { throw new Error('not used'); }, waitSessions: async () => [] },
    });
    const token = registry.issue({ sessionId: 's1', invocationId: 'i1' });
    const conversation = await codexChatRunner().open({ folder, command: process.env.CARRIER_IT_CODEX_COMMAND, options: { effort: 'low', approvalPolicy: 'never' }, env: process.env, mcp: { serverName: 'carrier-sessions', url: server.url, token } });
    try {
      const { events, turn } = watch(conversation);
      expect(conversation.mcpProblem).toBeUndefined();
      await turn('Call the capabilities tool of the carrier-sessions MCP server once, then reply with just: DONE');
      expect(events.some((e) => e.kind === 'tool_end' && e.tool === 'mcp__carrier-sessions__capabilities' && e.status === 'ok')).toBe(true);
    } finally {
      await conversation.close();
      await server.close();
    }
  });

  // Every tool of the sessions MCP is approved by name (ADR 0036): under each policy the model's call to `provider_run_start` starts the child and no approval is asked.
  describe.each(['untrusted', 'on-request', 'never'])('provider_run_start under %s', (approvalPolicy) => {
    test('is called by the model and starts a child with no approval', { timeout: 240_000 }, async () => {
      const registry = new McpSessionRegistry(realClock);
      const view = { id: 's1', agent: 'a', harness: 'codex', folder, model: null, options: {} };
      const started: unknown[] = [];
      const server = await startMcpServer({
        registry,
        tools: [capabilities, providerRunStart],
        sessions: { host: 'it', hosts: createOtherHosts({ clock: realClock }), exists: () => true, showPage: async () => {}, live: () => true, snapshot: () => view, agents: () => [], agentOptions: () => ({}), offer: async () => [], storedEvents: () => [], storedEvent: () => undefined, toolStatuses: () => ({}), delegationRefusal: () => undefined, startChild: async (_id: string, args: unknown) => (started.push(args), { childId: `child-${started.length}` }), related: () => false, waitChildren: async () => [], listChildren: () => [], cancelChild: async () => { throw new Error('not used'); }, listSessions: () => [], createSession: async () => { throw new Error('not used'); }, createSessionOn: async () => { throw new Error('not used'); }, sendToSession: async () => { throw new Error('not used'); }, stopSession: async () => { throw new Error('not used'); }, waitSessions: async () => [] },
      });
      const token = registry.issue({ sessionId: 's1', invocationId: 'i1', capabilities: ['read', 'act'] });
      const conversation = await codexChatRunner().open({ folder, command: process.env.CARRIER_IT_CODEX_COMMAND, options: { effort: 'low', approvalPolicy }, env: process.env, mcp: { serverName: 'carrier-sessions', url: server.url, token, tools: ['capabilities', 'provider_run_start'] } });
      try {
        const { events, turn } = watch(conversation);
        expect(conversation.mcpProblem).toBeUndefined();
        await turn('Launch another agent: call the provider_run_start tool of the carrier-sessions MCP server once with account "claude" and task "say hi". If it is refused, do not retry. Then reply with just: DONE');
        expect(started).toHaveLength(1);
        expect(events.filter((e) => e.kind === 'approval')).toEqual([]);
      } finally {
        await conversation.close();
        await server.close();
      }
    });
  });

  test('app-server honours -c model_auto_compact_token_limit: the effective config carries the account\'s limit, and none without it', { timeout: 60_000 }, async () => {
    const effectiveLimit = async (args: string[]) => {
      const binary = realCodexDeps.resolve(process.env.CARRIER_IT_CODEX_COMMAND, process.env);
      const transport = realCodexDeps.spawn(binary, { cwd: folder, env: process.env, args });
      const replies = new Map<number, any>();
      transport.onLine((line) => {
        const message = JSON.parse(line);
        if (typeof message.id === 'number') replies.set(message.id, message);
      });
      try {
        transport.write(JSON.stringify({ id: 1, method: 'initialize', params: { clientInfo: { name: 'carrier', title: 'Carrier', version: '0.0.0' } } }));
        await expect.poll(() => replies.has(1), { timeout: 30_000, interval: 50 }).toBe(true);
        transport.write(JSON.stringify({ method: 'initialized' }));
        transport.write(JSON.stringify({ id: 2, method: 'config/read', params: { includeLayers: false, cwd: folder } }));
        await expect.poll(() => replies.has(2), { timeout: 30_000, interval: 50 }).toBe(true);
        return replies.get(2).result.config.model_auto_compact_token_limit ?? null;
      } finally {
        await endGroup(transport.pid!);
      }
    };
    expect(await effectiveLimit(argsOf({ autoCompact: 123456 }))).toBe(123456);
    expect(await effectiveLimit(argsOf({}))).toBeNull();
  });

  test('steers an active turn mid-tool without aborting the in-flight command and completes with a single turn_end', { timeout: 240_000 }, async () => {
    const dir = realpathSync(mkdtempSync(join(tmpdir(), 'carrier-codex-steer-')));
    onTestFinished(() => rmSync(dir, { recursive: true, force: true }));
    writeFileSync(
      join(dir, 'step.mjs'),
      `import { writeFileSync } from 'node:fs';
const [name, seconds] = process.argv.slice(2);
writeFileSync(\`\${name}.started\`, 'started\\n');
setTimeout(() => {
  writeFileSync(\`\${name}.done\`, 'done\\n');
  console.log(\`STEP \${name} DONE\`);
}, Number(seconds) * 1000);
`,
    );
    const conversation = await codexChatRunner().open({
      folder: dir,
      command: process.env.CARRIER_IT_CODEX_COMMAND,
      options: { effort: 'low', approvalPolicy: 'never', sandbox: 'workspace-write' },
      env: process.env,
    });
    try {
      const { events, said } = watch(conversation);
      conversation.send(
        'Run these two shell commands in order as separate tool calls (do not combine them): first `node step.mjs 1 5`, then `node step.mjs 2 1`. After both finish, reply with just the word: ORIGINAL',
      );
      await expect.poll(() => existsSync(join(dir, '1.started')), { timeout: 120_000, interval: 100 }).toBe(true);
      await conversation.steer!(
        'Change of plan: do NOT run `node step.mjs 2 1`. After step 1 finishes, run `node step.mjs steered 1` instead, then reply with just the word: STEERED',
      );
      await expect.poll(() => events.some((e) => e.kind === 'turn_end'), { timeout: 120_000, interval: 200 }).toBe(true);

      expect(existsSync(join(dir, '1.done'))).toBe(true);
      expect(existsSync(join(dir, '2.started'))).toBe(false);
      expect(existsSync(join(dir, 'steered.done'))).toBe(true);
      expect(said(0)).toContain('STEERED');
      expect(events.filter((e) => e.kind === 'turn_end')).toMatchObject([{ kind: 'turn_end', outcome: 'ok' }]);
    } finally {
      await conversation.close();
    }
  });
});
