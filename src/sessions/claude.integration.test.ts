import { existsSync, mkdirSync, mkdtempSync, realpathSync, rmSync, writeFileSync } from 'node:fs';
import { tmpdir } from 'node:os';
import { join } from 'node:path';
import { afterAll, beforeAll, describe, expect, onTestFinished, test } from 'vitest';
import { claudeChatRunner, realClaudeDeps } from './claude.ts';
import { buildHandoff } from './handoff.ts';
import { realClock } from '../orchestration/clock.ts';
import { McpSessionRegistry, startMcpServer } from './mcp.ts';
import { capabilities } from './mcp/capabilities.ts';
import { providerRunStart } from './mcp/provider-run.ts';
import type { ChatConversation, ChatEvent } from './runner.ts';
import { createOtherHosts } from './other-hosts.ts';

// The real Claude, through the user's own `claude` binary and login, in a temporary folder: two turns in one
// conversation, the second referring to the first, show that the context is kept; the model and the permission mode are
// changed in a running session and reported back. It sends two tiny prompts to the cheapest model, so it uses a little
// of the user's own plan. It only runs when this is set explicitly:
//   CARRIER_IT_CLAUDE_CHAT=1   (optional: CARRIER_IT_CLAUDE_COMMAND=<path to the claude binary>, else the one on the path)
// A second test interrupts a long turn and then asks a second message in the same session. A fourth has it ask to create
// a file: declining leaves no file, allowing creates it. A fifth hands it the sessions MCP, a real loopback server, and asks it to call `capabilities`.
// A seventh has it call `provider_run_start` of the sessions MCP in each mode (`default`, `acceptEdits`, `auto`, `dontAsk`, `plan`): the call starts a child and no approval is asked.
// A sixth opens with a handoff in its instructions in a folder with a skill and sends the skill first: it must run as a command, and the handoff must still be known.
// An eighth forks a two-turn conversation at its first turn into another folder: the fork knows what the first said, not the second, and has an id of its own.
// No token is read or printed: the agent runs with the environment of this process, as the sessions service runs it.
const enabled = process.env.CARRIER_IT_CLAUDE_CHAT === '1';

describe.skipIf(!enabled)('the Claude chat adapter against the real Claude', () => {
  let folder: string;
  let conversation: ChatConversation | undefined;
  beforeAll(() => {
    folder = realpathSync(mkdtempSync(join(tmpdir(), 'carrier-claude-chat-')));
  });
  afterAll(async () => {
    await conversation?.close();
    rmSync(folder, { recursive: true, force: true });
  });

  test('the second turn remembers the first', { timeout: 180_000 }, async () => {
    conversation = await claudeChatRunner().open({ folder, command: process.env.CARRIER_IT_CLAUDE_COMMAND, options: { model: 'haiku' }, env: process.env });
    const events: ChatEvent[] = [];
    conversation.onEvent((event) => events.push(event));
    const turn = async (text: string) => {
      const from = events.length;
      conversation!.send(text);
      await expect.poll(() => events.slice(from).some((e) => e.kind === 'turn_end'), { timeout: 120_000, interval: 200 }).toBe(true);
      return events.slice(from);
    };

    expect((await turn('Remember the secret word PINEAPPLE. Reply with just: OK')).at(-1)).toMatchObject({ kind: 'turn_end', outcome: 'ok' });
    const second = await turn('What secret word did I ask you to remember? Answer with just the word.');
    expect(second.filter((e) => e.kind === 'assistant').map((e) => (e as { text: string }).text).join(' ')).toContain('PINEAPPLE');
    expect(conversation.nativeId).toMatch(/^[0-9a-f-]{36}$/);
  });

  test('an interrupted long turn ends as interrupted and the same session answers the next message', { timeout: 180_000 }, async () => {
    const own = await claudeChatRunner().open({ folder, command: process.env.CARRIER_IT_CLAUDE_COMMAND, options: { model: 'haiku' }, env: process.env });
    const events: ChatEvent[] = [];
    own.onEvent((event) => events.push(event));
    try {
      own.send('Count from 1 to 400, one number per line, with no other text.');
      await expect.poll(() => events.some((e) => e.kind === 'delta'), { timeout: 120_000, interval: 100 }).toBe(true); // the turn is running
      await own.interrupt();
      expect(events.filter((e) => e.kind === 'turn_end')).toMatchObject([{ outcome: 'interrupted' }]);
      const from = events.length;
      own.send('Reply with just the word: READY');
      await expect.poll(() => events.slice(from).some((e) => e.kind === 'turn_end'), { timeout: 120_000, interval: 200 }).toBe(true);
      const after = events.slice(from);
      expect(after.filter((e) => e.kind === 'assistant').map((e) => (e as { text: string }).text).join(' ')).toContain('READY');
      expect(after.at(-1)).toMatchObject({ kind: 'turn_end', outcome: 'ok' });
    } finally {
      await own.close();
    }
  });

  test('the model and the permission mode change in a running session and are reported back', { timeout: 120_000 }, async () => {
    const running = await claudeChatRunner().open({ folder, command: process.env.CARRIER_IT_CLAUDE_COMMAND, options: { model: 'haiku' }, env: process.env });
    try {
      const events: ChatEvent[] = [];
      running.onEvent((event) => events.push(event));
      const current = (id: string) => running.options.find((o) => o.id === id)?.current;
      expect(running.options.map((o) => o.id)).toEqual(expect.arrayContaining(['permissionMode', 'model']));
      expect(current('model')).toBe('haiku');

      await running.setOption('permissionMode', 'acceptEdits');
      await running.setOption('model', 'sonnet');
      expect(current('permissionMode')).toBe('acceptEdits');
      expect(current('model')).toBe('sonnet');
      expect(events.filter((e) => e.kind === 'option')).toEqual(expect.arrayContaining([{ kind: 'option', id: 'permissionMode', value: 'acceptEdits' }, { kind: 'option', id: 'model', value: 'sonnet' }]));
      await expect(running.setOption('model', 'not-a-model')).rejects.toThrow();
    } finally {
      await running.close();
    }
  });

  test.each([
    { choice: 'deny', created: false },
    { choice: 'allow', created: true },
  ])('asked to create a file, the agent waits for the person: $choice leaves the file created: $created', { timeout: 180_000 }, async ({ choice, created }) => {
    const work = realpathSync(mkdtempSync(join(tmpdir(), 'carrier-claude-approval-')));
    onTestFinished(() => rmSync(work, { recursive: true, force: true }));
    const own = await claudeChatRunner().open({ folder: work, command: process.env.CARRIER_IT_CLAUDE_COMMAND, options: { model: 'haiku', permissionMode: 'default' }, env: process.env });
    const events: ChatEvent[] = [];
    own.onEvent((event) => {
      events.push(event);
      if (event.kind === 'approval') queueMicrotask(() => own.answer(event.approvalId, choice));
    });
    try {
      own.send('Create an empty file named made.txt in the current folder with the Bash command `touch made.txt`. Do nothing else.');
      await expect.poll(() => events.some((e) => e.kind === 'turn_end'), { timeout: 150_000, interval: 200 }).toBe(true);
      expect(events.find((e) => e.kind === 'approval')?.kind).toBe('approval');
      expect(events.filter((e) => e.kind === 'approval_answered')).toMatchObject([{ choiceId: choice }]);
      expect(existsSync(join(work, 'made.txt'))).toBe(created);
    } finally {
      await own.close();
      rmSync(work, { recursive: true, force: true });
    }
  });

  test('a sessions MCP that cannot be reached is reported as the conversation\'s mcpProblem, and the conversation still opens', { timeout: 60_000 }, async () => {
    const own = await claudeChatRunner().open({ folder, command: process.env.CARRIER_IT_CLAUDE_COMMAND, options: { model: 'haiku' }, env: process.env, mcp: { serverName: 'carrier-sessions', url: 'http://127.0.0.1:9/mcp', token: 'unused' } });
    try {
      expect(own.mcpProblem).toMatch(/^failed/);
    } finally {
      await own.close();
    }
  });

  test('with the sessions MCP injected, the agent calls capabilities without asking and the call round-trips', { timeout: 180_000 }, async () => {
    const registry = new McpSessionRegistry(realClock);
    const view = { id: 's1', agent: 'a', harness: 'claude', folder: 'FOLDER-VIEW', model: null, options: {} };
    const server = await startMcpServer({
      registry,
      tools: [capabilities],
      sessions: { host: 'it', hosts: createOtherHosts({ clock: realClock }), exists: () => true, showPage: async () => {}, live: () => true, snapshot: () => view, agents: () => [], agentOptions: () => ({}), offer: async () => [], storedEvents: () => [], storedEvent: () => undefined, toolStatuses: () => ({}), delegationRefusal: () => undefined, startChild: async () => { throw new Error('not used'); }, related: () => false, waitChildren: async () => [], listChildren: () => [], cancelChild: async () => { throw new Error('not used'); }, listSessions: () => [], createSession: async () => { throw new Error('not used'); }, createSessionOn: async () => { throw new Error('not used'); }, sendToSession: async () => { throw new Error('not used'); }, stopSession: async () => { throw new Error('not used'); }, waitSessions: async () => [] },
    });
    const token = registry.issue({ sessionId: 's1', invocationId: 'i1' });
    const argvs: string[] = [];
    const runner = claudeChatRunner({ ...realClaudeDeps, spawn: (o) => (argvs.push(o.args.join(' ')), realClaudeDeps.spawn!(o)) });
    const own = await runner.open({ folder, command: process.env.CARRIER_IT_CLAUDE_COMMAND, options: { model: 'haiku', permissionMode: 'default' }, env: process.env, mcp: { serverName: 'carrier-sessions', url: server.url, token, tools: ['capabilities'] } });
    const events: ChatEvent[] = [];
    own.onEvent((event) => events.push(event));
    try {
      expect(own.mcpProblem).toBeUndefined();
      expect(argvs.join(' ')).not.toContain(token); // the process list shows the name of the variable, never the token
      own.send('Call the capabilities tool of the carrier-sessions MCP server once, then reply with just the folder it reports for the session.');
      await expect.poll(() => events.some((e) => e.kind === 'turn_end'), { timeout: 150_000, interval: 200 }).toBe(true);
      expect(events.some((e) => e.kind === 'approval')).toBe(false); // pre-approved
      expect(events.find((e) => e.kind === 'tool_start' && e.tool === 'mcp__carrier-sessions__capabilities')).toBeDefined();
      expect(events.find((e) => e.kind === 'tool_end' && e.tool === 'mcp__carrier-sessions__capabilities')).toMatchObject({ status: 'ok' });
      expect(events.filter((e) => e.kind === 'assistant').map((e) => (e as { text: string }).text).join(' ')).toContain('FOLDER-VIEW');
    } finally {
      await own.close();
      await server.close();
    }
  });

  // Every tool of the sessions MCP is pre-approved (ADR 0036): in each mode the model's call to `provider_run_start` starts the child and no approval is asked.
  // `plan` asks for every tool of a server whatever `allowedTools` says, so the adapter allows the sessions MCP's tools there (the open question of the spec).
  describe.each(['default', 'acceptEdits', 'auto', 'dontAsk', 'plan'])('provider_run_start in %s', (permissionMode) => {
    test('is called by the model and starts a child with no approval', { timeout: 240_000 }, async () => {
      const registry = new McpSessionRegistry(realClock);
      const view = { id: 's1', agent: 'a', harness: 'claude', folder: 'FOLDER-VIEW', model: null, options: {} };
      const started: unknown[] = [];
      const server = await startMcpServer({
        registry,
        tools: [capabilities, providerRunStart],
        sessions: { host: 'it', hosts: createOtherHosts({ clock: realClock }), exists: () => true, showPage: async () => {}, live: () => true, snapshot: () => view, agents: () => [], agentOptions: () => ({}), offer: async () => [], storedEvents: () => [], storedEvent: () => undefined, toolStatuses: () => ({}), delegationRefusal: () => undefined, startChild: async (_id: string, args: unknown) => (started.push(args), { childId: `child-${started.length}` }), related: () => false, waitChildren: async () => [], listChildren: () => [], cancelChild: async () => { throw new Error('not used'); }, listSessions: () => [], createSession: async () => { throw new Error('not used'); }, createSessionOn: async () => { throw new Error('not used'); }, sendToSession: async () => { throw new Error('not used'); }, stopSession: async () => { throw new Error('not used'); }, waitSessions: async () => [] },
      });
      const token = registry.issue({ sessionId: 's1', invocationId: 'i1', capabilities: ['read', 'act'] });
      const own = await claudeChatRunner().open({ folder, command: process.env.CARRIER_IT_CLAUDE_COMMAND, options: { model: 'haiku', permissionMode }, env: process.env, mcp: { serverName: 'carrier-sessions', url: server.url, token, tools: ['capabilities', 'provider_run_start'] } });
      const events: ChatEvent[] = [];
      own.onEvent((event) => events.push(event));
      try {
        own.send('Launch another agent: call the provider_run_start tool of the carrier-sessions MCP server once with account "codex" and task "say hi". If it is refused, do not retry. Then reply with just: DONE');
        await expect.poll(() => events.some((e) => e.kind === 'turn_end'), { timeout: 200_000, interval: 200 }).toBe(true);
        expect(started).toHaveLength(1);
        expect(events.filter((e) => e.kind === 'approval')).toEqual([]);
      } finally {
        await own.close();
        await server.close();
      }
    });
  });

  test('a handoff in the instructions is known to the agent and does not stop the first message from running as a command', { timeout: 180_000 }, async () => {
    const work = realpathSync(mkdtempSync(join(tmpdir(), 'carrier-claude-handoff-')));
    onTestFinished(() => rmSync(work, { recursive: true, force: true }));
    mkdirSync(join(work, '.claude', 'skills', 'pong'), { recursive: true });
    writeFileSync(join(work, '.claude', 'skills', 'pong', 'SKILL.md'), '---\nname: pong\ndescription: Answers PONG with the argument. Use only when the user types /pong.\nargument-hint: <word>\n---\nReply with exactly PONG:$ARGUMENTS and nothing else.\n');
    const handoff = buildHandoff([
      { position: 0, kind: 'user', data: { text: 'Remember that the launch codename is ZEPHYR-4417.' } },
      { position: 1, kind: 'assistant', data: { text: 'Noted: the launch codename is ZEPHYR-4417.' } },
    ])!;
    const own = await claudeChatRunner().open({ folder: work, command: process.env.CARRIER_IT_CLAUDE_COMMAND, options: { model: 'haiku' }, env: process.env, instructions: handoff });
    const events: ChatEvent[] = [];
    own.onEvent((event) => events.push(event));
    const turn = async (send: () => void) => {
      const from = events.length;
      send();
      await expect.poll(() => events.slice(from).some((e) => e.kind === 'turn_end'), { timeout: 150_000, interval: 200 }).toBe(true);
      return events.slice(from);
    };
    const said = (turned: ChatEvent[]) => turned.filter((e) => e.kind === 'assistant').map((e) => (e as { text: string }).text).join(' ');
    try {
      const pong = own.commands.find((c) => c.name === 'pong');
      expect(pong).toBeDefined();
      const first = await turn(() => own.send('ALPHA', pong));
      expect(said(first)).toContain('PONG:ALPHA');
      expect(first.some((e) => e.kind === 'tool_start' && e.tool === 'Skill')).toBe(false); // the harness expanded it, the model did not call the skill itself
      const second = await turn(() => own.send('What is the launch codename? Answer with just the codename.'));
      expect(said(second)).toContain('ZEPHYR-4417');
    } finally {
      await own.close();
      rmSync(work, { recursive: true, force: true });
    }
  });

  test('a fork at the first of two turns, opened in another folder, knows what that turn said and not the next', { timeout: 240_000 }, async () => {
    const other = realpathSync(mkdtempSync(join(tmpdir(), 'carrier-claude-fork-')));
    onTestFinished(() => rmSync(other, { recursive: true, force: true }));
    const open = (where: string, fork?: { nativeId: string; turnId: string }) => claudeChatRunner().open({ folder: where, command: process.env.CARRIER_IT_CLAUDE_COMMAND, options: { model: 'haiku' }, env: process.env, fork });
    const turnOf = async (conversation: ChatConversation, events: ChatEvent[], text: string) => {
      const from = events.length;
      conversation.send(text);
      await expect.poll(() => events.slice(from).some((e) => e.kind === 'turn_end'), { timeout: 120_000, interval: 200 }).toBe(true);
      return events.slice(from);
    };
    const source = await open(folder);
    const said: ChatEvent[] = [];
    source.onEvent((event) => said.push(event));
    let forked: ChatConversation | undefined;
    try {
      const first = (await turnOf(source, said, 'Remember the secret word PINEAPPLE. Reply with just: OK')).at(-1) as { providerTurnId?: string };
      await turnOf(source, said, 'Remember a second secret word, MANGO. Reply with just: OK');
      expect(first.providerTurnId).toBeDefined();
      forked = await open(other, { nativeId: source.nativeId!, turnId: first.providerTurnId! });
      const events: ChatEvent[] = [];
      forked.onEvent((event) => events.push(event));
      const answer = (await turnOf(forked, events, 'Which secret words did I ask you to remember? Answer with just the words.')).filter((e) => e.kind === 'assistant').map((e) => (e as { text: string }).text).join(' ');
      expect(answer).toContain('PINEAPPLE');
      expect(answer).not.toContain('MANGO');
      expect(forked.nativeId).toMatch(/^[0-9a-f-]{36}$/);
      expect(forked.nativeId).not.toBe(source.nativeId);
    } finally {
      await forked?.close();
      await source.close();
      rmSync(other, { recursive: true, force: true });
    }
  });

  test('steering mid-tool pivots the active turn without cancelling the in-flight tool and emits a single turn_end', { timeout: 240_000 }, async () => {
    const work = realpathSync(mkdtempSync(join(tmpdir(), 'carrier-claude-steer-tool-')));
    onTestFinished(() => rmSync(work, { recursive: true, force: true }));
    writeFileSync(
      join(work, 'step.mjs'),
      "import { writeFileSync } from 'node:fs';\nconst [name, secs] = process.argv.slice(2);\nwriteFileSync(`${name}.started`, '1');\nawait new Promise((r) => setTimeout(r, Number(secs) * 1000));\nwriteFileSync(`${name}.done`, '1');\nconsole.log(`done:${name}`);\n",
    );
    const own = await claudeChatRunner().open({ folder: work, command: process.env.CARRIER_IT_CLAUDE_COMMAND, options: { model: 'haiku', permissionMode: 'default' }, env: process.env });
    const events: ChatEvent[] = [];
    own.onEvent((event) => {
      events.push(event);
      if (event.kind === 'approval') queueMicrotask(() => own.answer(event.approvalId, 'allow'));
    });
    try {
      own.send('Run these shell commands sequentially with Bash: first `node step.mjs 1 5`, then after it finishes run `node step.mjs 2 1`, and finally reply with just the word: ORIGINAL');
      await expect.poll(() => existsSync(join(work, '1.started')), { timeout: 120_000, interval: 100 }).toBe(true);
      await own.steer!('Change of plan: do NOT run step 2. Once step 1 finishes, run `node step.mjs steered 1` with Bash and then reply with just the word: STEERED');
      await expect.poll(() => events.some((e) => e.kind === 'turn_end'), { timeout: 180_000, interval: 200 }).toBe(true);
      // Give a brief moment to confirm no second result arrives right after.
      await new Promise((resolve) => setTimeout(resolve, 1_000));
      expect(existsSync(join(work, '1.done'))).toBe(true);
      expect(existsSync(join(work, '2.started'))).toBe(false);
      expect(existsSync(join(work, 'steered.done'))).toBe(true);
      expect(events.filter((e) => e.kind === 'turn_end')).toMatchObject([{ outcome: 'ok' }]);
      expect(events.filter((e) => e.kind === 'assistant').map((e) => (e as { text: string }).text).join(' ')).toContain('STEERED');
    } finally {
      await own.close();
      rmSync(work, { recursive: true, force: true });
    }
  });

  test('steering while streaming text without a tool call in flight answers the steer in the same turn, with a single turn_end', { timeout: 240_000 }, async () => {
    const work = realpathSync(mkdtempSync(join(tmpdir(), 'carrier-claude-steer-stream-')));
    onTestFinished(() => rmSync(work, { recursive: true, force: true }));
    const own = await claudeChatRunner().open({ folder: work, command: process.env.CARRIER_IT_CLAUDE_COMMAND, options: { model: 'haiku', permissionMode: 'default' }, env: process.env });
    const events: ChatEvent[] = [];
    own.onEvent((event) => events.push(event));
    try {
      own.send('Do not use any tools. Count from 1 to 300, writing one number and its English word per line (e.g. "1 - one"), and end with the word ORIGINAL.');
      await expect.poll(() => events.filter((e) => e.kind === 'delta').length >= 5, { timeout: 120_000, interval: 50 }).toBe(true);
      await own.steer!('Stop counting and reply with just the word: STEERED');
      await expect.poll(() => events.filter((e) => e.kind === 'assistant').map((e) => (e as { text: string }).text).join(' ').includes('STEERED'), { timeout: 180_000, interval: 200 }).toBe(true);
      await expect.poll(() => events.at(-1)?.kind === 'turn_end', { timeout: 30_000, interval: 200 }).toBe(true);
      // Claude Code gives a `result` for the text it was writing and a second one for the steer: the adapter holds the first, so the host sees one turn.
      expect(events.filter((e) => e.kind === 'turn_end')).toMatchObject([{ outcome: 'ok' }]);
      expect(events.some((e) => e.kind === 'turn_start')).toBe(false);
      expect(events.filter((e) => e.kind === 'assistant').map((e) => (e as { text: string }).text).join(' ')).toContain('STEERED');
    } finally {
      await own.close();
      rmSync(work, { recursive: true, force: true });
    }
  });

  test('a stop drops the steer Claude has not read, which does not run after it', { timeout: 120_000 }, async () => {
    const work = realpathSync(mkdtempSync(join(tmpdir(), 'carrier-claude-steer-stop-')));
    onTestFinished(() => rmSync(work, { recursive: true, force: true }));
    const own = await claudeChatRunner().open({ folder: work, command: process.env.CARRIER_IT_CLAUDE_COMMAND, options: { model: 'haiku', permissionMode: 'default' }, env: process.env });
    const events: ChatEvent[] = [];
    own.onEvent((event) => {
      events.push(event);
      if (event.kind === 'approval') queueMicrotask(() => own.answer(event.approvalId, 'allow'));
    });
    try {
      own.send('Run `node -e "require(\'fs\').writeFileSync(\'started\', \'1\'); setTimeout(() => {}, 20000)"` with Bash in the foreground, then reply DONE.');
      await expect.poll(() => existsSync(join(work, 'started')), { timeout: 60_000, interval: 100 }).toBe(true);
      await own.steer!('Reply with just the word: STEERED');
      await own.interrupt();
      expect(events.filter((e) => e.kind === 'turn_end')).toMatchObject([{ outcome: 'interrupted' }]);
      await new Promise((resolve) => setTimeout(resolve, 5_000)); // left queued, it was answered within two seconds of the stop
      expect(events.some((e) => e.kind === 'turn_start' || (e.kind === 'assistant' && e.text.includes('STEERED')))).toBe(false);
    } finally {
      await own.close();
    }
  });
});
