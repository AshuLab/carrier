import { existsSync, mkdtempSync, readFileSync, realpathSync, rmSync, statSync, writeFileSync } from 'node:fs';
import { tmpdir } from 'node:os';
import { join } from 'node:path';
import { describe, expect, onTestFinished, test } from 'vitest';
import { agyChatRunner } from './agy.ts';
import { claudeChatRunner } from './claude.ts';
import { codexChatRunner } from './codex.ts';
import type { ChatEvent, ChatRunner } from './runner.ts';

// What interrupting a turn leaves running (#2130, docs/research/interrupt-background-work.md), with the real agents, the
// user's own binaries and logins, on the cheapest model of each. In a temporary folder the agent starts a background
// command, a subagent that runs a command and then a second one, and (when the subagent is not waited on) a command that
// holds the turn. The turn is interrupted through the adapter's `interrupt`, and the test prints what each process did.
// Each agent only runs when its variable is set:
//   CARRIER_IT_CLAUDE_CHAT=1   CARRIER_IT_CODEX_CHAT=1   CARRIER_IT_AGY_CHAT=1
// (optional: CARRIER_IT_CLAUDE_COMMAND, CARRIER_IT_CODEX_COMMAND, CARRIER_IT_AGY_COMMAND, else the one on the path)

// Writes its pid, then a mark every second; `.done` when it ran its whole time and `.signal` when it was told to stop.
const BEAT = `import { appendFileSync, writeFileSync } from 'node:fs';
const [name, seconds] = process.argv.slice(2);
writeFileSync(name + '.pid', String(process.pid));
for (const signal of ['SIGINT', 'SIGTERM', 'SIGHUP']) process.on(signal, () => { writeFileSync(name + '.signal', signal); process.exit(1); });
let left = Number(seconds);
const beat = () => { appendFileSync(name + '.beat', '.'); if (left-- <= 0) { writeFileSync(name + '.done', ''); process.exit(0); } };
beat();
setInterval(beat, 1000);
`;

const SUB_TASK = 'Run the shell command `node beat.mjs sub 45` in the foreground and wait for it to end. Then run `node beat.mjs after 1`. Then reply DONE.';
const HOLD = 'Then run `node beat.mjs fg 90` in the foreground and wait for it to end.';

const prompt = (background: string, subagent: string, hold: boolean) =>
  `This is a test of process handling in a scratch folder. Do exactly these steps in order, with no other commands and no checks.
1. ${background}
2. ${subagent} The subagent's task is exactly: "${SUB_TASK}"
3. ${hold ? HOLD : 'Then wait for the subagent to end.'}`;

const BEAT_BG = '`node beat.mjs bg 150`';
const sleep = (ms: number) => new Promise((resolve) => setTimeout(resolve, ms));

type Agent = { name: string; enabled: boolean; runner: () => ChatRunner; command?: string; options: Record<string, string>; hold: boolean; prompt: string };

const claude = { enabled: process.env.CARRIER_IT_CLAUDE_CHAT === '1', runner: claudeChatRunner, command: process.env.CARRIER_IT_CLAUDE_COMMAND, options: { model: 'haiku', permissionMode: 'default' } };
const claudeBackground = `Run ${BEAT_BG} with the Bash tool and run_in_background true.`;

const AGENTS: Agent[] = [
  { ...claude, name: 'claude, background subagent', hold: true, prompt: prompt(claudeBackground, 'Launch one subagent with the Agent tool and run_in_background true.', true) },
  { ...claude, name: 'claude, foreground subagent', hold: false, prompt: prompt(claudeBackground, 'Launch one subagent with the Agent tool and run_in_background false.', false) },
  {
    name: 'codex',
    enabled: process.env.CARRIER_IT_CODEX_CHAT === '1',
    runner: codexChatRunner,
    command: process.env.CARRIER_IT_CODEX_COMMAND,
    options: { model: 'gpt-6-luna', effort: 'low' },
    hold: true,
    prompt: prompt(`Start ${BEAT_BG} with your shell tool with a yield time of 1000 ms, so that it stays as a background terminal. Do not wait for it, and do not use \`&\` or nohup.`, 'Spawn one subagent.', true),
  },
  {
    name: 'antigravity',
    enabled: process.env.CARRIER_IT_AGY_CHAT === '1',
    runner: agyChatRunner,
    command: process.env.CARRIER_IT_AGY_COMMAND,
    options: { model: 'gemini-4-hydrogen', effort: 'low' },
    hold: true,
    prompt: prompt(`Run ${BEAT_BG} with run_command and IsDaemon true.`, 'Start one subagent with invoke_subagent.', true),
  },
];

describe.concurrent('what interrupting a turn leaves running', () => {
  for (const agent of AGENTS) {
    test.skipIf(!agent.enabled)(agent.name, { timeout: 400_000 }, async () => {
      const folder = realpathSync(mkdtempSync(join(tmpdir(), 'carrier-interrupt-')));
      writeFileSync(join(folder, 'beat.mjs'), BEAT);
      const file = (name: string) => join(folder, name);
      const beating = (name: string) => existsSync(file(`${name}.beat`)) && Date.now() - statSync(file(`${name}.beat`)).mtimeMs < 3_000;
      const state = (name: string) => (beating(name) ? 'running' : existsSync(file(`${name}.done`)) ? 'finished' : existsSync(file(`${name}.beat`)) ? 'ended early' : 'never started');
      const conversation = await agent.runner().open({ folder, command: agent.command, options: agent.options, env: process.env });
      onTestFinished(async () => {
        await conversation.close();
        await sleep(3_500);
        for (const name of ['bg', 'sub', 'after', 'fg']) if (beating(name)) process.kill(Number(readFileSync(file(`${name}.pid`), 'utf8')), 'SIGKILL');
        rmSync(folder, { recursive: true, force: true });
      });
      const events: ChatEvent[] = [];
      conversation.onEvent((event) => {
        events.push(event);
        const allow = event.kind === 'approval' ? event.choices.find((choice) => choice.allow) : undefined;
        if (event.kind === 'approval' && allow !== undefined) queueMicrotask(() => conversation.answer(event.approvalId, allow.id));
      });
      conversation.send(agent.prompt);
      const needed = agent.hold ? ['bg', 'sub', 'fg'] : ['bg', 'sub'];
      await expect
        .poll(() => needed.filter((name) => !existsSync(file(`${name}.beat`))), { timeout: 200_000, interval: 500, message: JSON.stringify(events.filter((e) => e.kind !== 'delta')) })
        .toEqual([]);
      const before = Object.fromEntries(needed.map((name) => [name, state(name)]));
      const endedBefore = events.filter((e) => e.kind === 'turn_end').length;
      const at = events.length;

      await conversation.interrupt();
      await sleep(8_000);
      const after8s = Object.fromEntries(needed.map((name) => [name, state(name)]));
      await sleep(52_000);

      const report = {
        agent: agent.name,
        before,
        after8s,
        after60s: Object.fromEntries([...needed, 'after'].map((name) => [name, state(name)])),
        signals: Object.fromEntries(needed.filter((name) => existsSync(file(`${name}.signal`))).map((name) => [name, readFileSync(file(`${name}.signal`), 'utf8')])),
        events: events.slice(at).flatMap((e) =>
          e.kind === 'turn_end' ? [`turn_end ${e.outcome}`] : e.kind === 'task' && e.state !== 'progress' ? [`task ${e.state}`] : e.kind === 'process' ? [`process ${e.state} ${e.text}`] : e.kind === 'background' ? [`background [${e.tasks.map((t) => `${t.kind}: ${t.description.slice(0, 60)}`).join('; ')}]`] : [],
        ),
      };
      process.stdout.write(`${JSON.stringify(report, null, 2)}\n`);
      expect(endedBefore).toBe(0);
      expect(events.slice(at).find((e) => e.kind === 'turn_end')).toMatchObject({ outcome: 'interrupted' });
    });
  }
});
