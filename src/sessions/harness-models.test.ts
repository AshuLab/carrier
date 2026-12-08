import { chmodSync, mkdtempSync, rmSync, writeFileSync } from 'node:fs';
import { tmpdir } from 'node:os';
import { join } from 'node:path';
import { afterAll, beforeAll, expect, test } from 'vitest';
import { ModelsRunFailed, parseAgyModels, runModels } from './harness-models.ts';

// The same outputs `macos/Tests/CarrierCoreTests/Chat/ModelPickerTests.swift` parsed before the host did.
test('the models are the lines with an id and a label after the fetching line', () => {
  const output = 'Fetching available models...\ngemini-4-argon-high\tGemini 4 Argon (High)\nclaude-opus-5-5-low\tClaude Opus 5.5 (Low)\n\n';
  expect(parseAgyModels(output)).toEqual([
    { id: 'gemini-4-argon-high', label: 'Gemini 4 Argon (High)' },
    { id: 'claude-opus-5-5-low', label: 'Claude Opus 5.5 (Low)' },
  ]);
  expect(parseAgyModels('')).toEqual([]);
  expect(parseAgyModels('error: not logged in\n')).toEqual([]);
});

test('families keep the order they were printed in and the level stays in the id', () => {
  const models = parseAgyModels(['Fetching available models...', 'gemini-4-argon-high\tGemini 4 Argon (High)', 'gemini-4-argon-low\tGemini 4 Argon (Low)', 'gemini-4-argon-medium\tGemini 4 Argon (Medium)', 'gemini-4-hydrogen-xhigh\tGemini 4 Hydrogen (XHigh)', 'gpt-oss-120b-medium\tGPT-OSS 120B (Medium)', 'plain\tPlain'].join('\n'));
  expect(models.map((model) => model.id)).toEqual(['gemini-4-argon-high', 'gemini-4-argon-low', 'gemini-4-argon-medium', 'gemini-4-hydrogen-xhigh', 'gpt-oss-120b-medium', 'plain']);
});

test('a line is not a model without a tab, an id, a label, or with a space in the id; windows line ends and padding are cut', () => {
  expect(parseAgyModels('no tab here\n\tno id\nid with space\tLabel\nid\t\nid2\t   \nok\t  Okay  \r\nnext\tNext\r\n')).toEqual([
    { id: 'ok', label: 'Okay' },
    { id: 'next', label: 'Next' },
  ]);
  expect(parseAgyModels('a\tb\tc')).toEqual([{ id: 'a', label: 'b\tc' }]); // the label is what follows the first tab
});

let dir: string;
beforeAll(() => void (dir = mkdtempSync(join(tmpdir(), 'hm-'))));
afterAll(() => rmSync(dir, { recursive: true, force: true }));
const script = (name: string, body: string) => {
  const path = join(dir, name);
  writeFileSync(path, `#!/bin/sh\n${body}\n`);
  chmodSync(path, 0o755);
  return path;
};

test('runModels runs the command with `models`, the environment it is given and no stdin, and answers its output', async () => {
  const path = script('prints', '[ "$1" = models ] && [ $# -eq 1 ] || exit 3\nprintf "%s\\n" "$PROBE"\ncat >/dev/null');
  expect(await runModels(path, { PROBE: 'seen' }, 5_000)).toBe('seen\n');
});

test('runModels refuses a CLI that exits with an error, cannot start, or prints too much', async () => {
  await expect(runModels(script('fails', 'echo partial\nexit 2'), {}, 5_000)).rejects.toMatchObject({ reason: 'failed' });
  await expect(runModels(join(dir, 'does-not-exist'), {}, 5_000)).rejects.toBeInstanceOf(ModelsRunFailed);
  await expect(runModels(script('floods', 'yes | head -c 2000000'), {}, 5_000)).rejects.toMatchObject({ reason: 'failed' });
});

test('runModels ends a CLI that does not answer, and the child it left, when the time is up', async () => {
  const started = Date.now();
  await expect(runModels(script('hangs', 'sleep 30 & wait'), {}, 300)).rejects.toMatchObject({ reason: 'timeout' });
  expect(Date.now() - started).toBeLessThan(5_000);
});
