import { existsSync, mkdtempSync, realpathSync, rmSync, writeFileSync } from 'node:fs';
import { tmpdir } from 'node:os';
import { join } from 'node:path';
import { describe, expect, onTestFinished, test } from 'vitest';
import { agyChatRunner, realAgyDeps } from './agy.ts';
import type { ChatEvent } from './runner.ts';

// The real Antigravity (`agy acp`), through the user's own `agy` binary and login, in a temporary folder:
// tests mid-tool steering and steering while streaming text without a tool call in flight.
// It uses the cheapest model (`gemini-4-hydrogen`, low effort) and cleans up every temporary folder and agy conversation.
// It only runs when this is set explicitly:
//   CARRIER_IT_AGY_CHAT=1   (optional: CARRIER_IT_AGY_COMMAND=<path to the agy binary>, else the one on the path)
const enabled = process.env.CARRIER_IT_AGY_CHAT === '1';

const STEP = `import { writeFileSync } from 'node:fs';
const [name, seconds] = process.argv.slice(2);
writeFileSync(name + '.started', '');
setTimeout(() => { writeFileSync(name + '.done', ''); process.exit(0); }, Number(seconds) * 1000);
`;

const openAgy = async (folder: string) => {
  const command = process.env.CARRIER_IT_AGY_COMMAND;
  const binary = realAgyDeps.resolve(command, process.env);
  const conversation = await agyChatRunner().open({
    folder,
    command,
    options: { model: 'gemini-4-hydrogen', effort: 'low' },
    env: process.env,
  });
  const events: ChatEvent[] = [];
  conversation.onEvent((event) => {
    events.push(event);
    const allow = event.kind === 'approval' ? event.choices.find((choice) => choice.allow) : undefined;
    if (event.kind === 'approval' && allow !== undefined) queueMicrotask(() => conversation.answer(event.approvalId, allow.id));
  });
  onTestFinished(async () => {
    const id = conversation.nativeId;
    await conversation.close();
    if (id !== undefined) await realAgyDeps.forget(binary, process.env, id);
    rmSync(folder, { recursive: true, force: true });
  });
  return { conversation, events };
};

describe.skipIf(!enabled)('the Antigravity chat adapter steering against the real agy', () => {
  test('steers mid-tool without aborting the running command and emits a single turn_end with combined usage', { timeout: 180_000 }, async () => {
    const folder = realpathSync(mkdtempSync(join(tmpdir(), 'carrier-agy-steer-tool-')));
    writeFileSync(join(folder, 'step.mjs'), STEP);
    const { conversation, events } = await openAgy(folder);

    conversation.send(
      'Run these commands in order using run_command, waiting for each one to finish before running the next:\n1. `node step.mjs 1 5`\n2. `node step.mjs 2 1`\nThen reply with just the word: ORIGINAL',
    );
    await expect.poll(() => existsSync(join(folder, '1.started')), { timeout: 90_000, interval: 100 }).toBe(true);
    expect(events.filter((e) => e.kind === 'turn_end')).toHaveLength(0);

    await conversation.steer!(
      'Change of plan: do NOT run step 2. Once step 1 finishes, run `node step.mjs steered 1` and then reply with just the word: STEERED',
    );

    await expect.poll(() => events.some((e) => e.kind === 'turn_end'), { timeout: 120_000, interval: 200 }).toBe(true);
    await new Promise((resolve) => setTimeout(resolve, 500));

    const turnEnds = events.filter((e): e is Extract<ChatEvent, { kind: 'turn_end' }> => e.kind === 'turn_end');
    const assistants = events.filter((e): e is Extract<ChatEvent, { kind: 'assistant' }> => e.kind === 'assistant').map((e) => e.text);

    expect(turnEnds).toHaveLength(1);
    expect(turnEnds[0]).toMatchObject({ outcome: 'ok' });
    expect(turnEnds[0]!.usage?.inputTokens).toBeGreaterThan(0);
    expect(turnEnds[0]!.usage?.outputTokens).toBeGreaterThan(0);
    expect(existsSync(join(folder, '1.done'))).toBe(true);
    expect(existsSync(join(folder, '2.started'))).toBe(false);
    expect(existsSync(join(folder, 'steered.done'))).toBe(true);
    expect(assistants.join('\n')).toContain('STEERED');
  });

  test('steers while streaming text without a tool call in flight and emits a single turn_end', { timeout: 180_000 }, async () => {
    const folder = realpathSync(mkdtempSync(join(tmpdir(), 'carrier-agy-steer-stream-')));
    const { conversation, events } = await openAgy(folder);

    conversation.send('Do not call any tools. Count from 1 to 400, writing one number per line in your response, with no other text.');
    const streamed = () => events.filter((e): e is Extract<ChatEvent, { kind: 'delta' }> => e.kind === 'delta').map((e) => e.text).join('');
    await expect.poll(() => streamed().length, { timeout: 90_000, interval: 50 }).toBeGreaterThanOrEqual(20);
    expect(events.filter((e) => e.kind === 'turn_end')).toHaveLength(0);
    expect(events.filter((e) => e.kind === 'tool_start')).toHaveLength(0);

    await conversation.steer!('Stop counting immediately and reply with just the word: PIVOTED');

    await expect.poll(() => events.some((e) => e.kind === 'turn_end'), { timeout: 120_000, interval: 200 }).toBe(true);
    await new Promise((resolve) => setTimeout(resolve, 500));

    const turnEnds = events.filter((e): e is Extract<ChatEvent, { kind: 'turn_end' }> => e.kind === 'turn_end');
    const assistants = events.filter((e): e is Extract<ChatEvent, { kind: 'assistant' }> => e.kind === 'assistant').map((e) => e.text);

    expect(turnEnds).toHaveLength(1);
    expect(turnEnds[0]).toMatchObject({ outcome: 'ok' });
    expect(turnEnds[0]!.usage?.inputTokens).toBeGreaterThan(0);
    expect(turnEnds[0]!.usage?.outputTokens).toBeGreaterThan(0);
    expect(assistants.at(-1)).toContain('PIVOTED');
  });
});
