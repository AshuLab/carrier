import { mkdirSync, mkdtempSync, rmSync, writeFileSync } from 'node:fs';
import { tmpdir } from 'node:os';
import { join } from 'node:path';
import { afterEach, beforeEach, expect, test } from 'vitest';
import { readClaudeTitle } from './claude-title.ts';

let config: string;
beforeEach(() => void (config = mkdtempSync(join(tmpdir(), 'claude-title-'))));
afterEach(() => rmSync(config, { recursive: true, force: true }));

const transcript = (project: string, id: string, lines: unknown[]) => {
  mkdirSync(join(config, 'projects', project), { recursive: true });
  writeFileSync(join(config, 'projects', project, `${id}.jsonl`), lines.map((line) => (typeof line === 'string' ? line : JSON.stringify(line))).join('\n') + '\n');
};
const env = () => ({ CLAUDE_CONFIG_DIR: config });

test('the title Claude wrote is read from the account\'s config directory, in whichever project folder the conversation is, the last one of the file', async () => {
  transcript('-other', 'b', [{ type: 'ai-title', aiTitle: 'Not this one' }]);
  transcript('-work', 'a', [{ type: 'user', message: { content: 'a "ai-title" in a message' } }, { type: 'ai-title', aiTitle: 'First title' }, { type: 'assistant' }, { type: 'ai-title', aiTitle: 'Last title' }]);
  expect(await readClaudeTitle(env(), 'a')).toBe('Last title');
});

test('the title the person set with /rename wins over the one Claude wrote, whatever comes first', async () => {
  transcript('-work', 'a', [{ type: 'custom-title', customTitle: 'Mine' }, { type: 'ai-title', aiTitle: 'Claude\'s' }]);
  expect(await readClaudeTitle(env(), 'a')).toBe('Mine');
});

test('a conversation with no title, no file, no projects folder, a half-written line or an id that is not one gives none', async () => {
  transcript('-work', 'a', [{ type: 'user' }, '{"type":"ai-title","aiTitle":"half']);
  expect(await readClaudeTitle(env(), 'a')).toBeUndefined();
  expect(await readClaudeTitle(env(), 'missing')).toBeUndefined();
  expect(await readClaudeTitle({ CLAUDE_CONFIG_DIR: join(config, 'nowhere') }, 'a')).toBeUndefined();
  transcript('-work', 'blank', [{ type: 'ai-title', aiTitle: '  ' }]);
  expect(await readClaudeTitle(env(), 'blank')).toBeUndefined();
  expect(await readClaudeTitle(env(), '../projects/-work/a')).toBeUndefined();
});
