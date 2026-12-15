import { join } from 'node:path';
import { expect, test } from 'vitest';
import type { Ui } from '../../prompts/types.ts';
import { antigravityModel } from '../../../harnesses/starting-model.ts';
import { defaultsFor } from './agent.ts';
import { fakeDeps, fakeMachine, quietUi, roleOf, useTempDir } from '../testing.ts';
import { runInit } from '../wizard.ts';

const dir = useTempDir();

const running = { machine: fakeMachine({ localModels: async (local: string) => (local === 'lmstudio' ? ['google/gemma-4-12b', 'qwen/qwen3.8-27b'] : Promise.reject(new Error('down'))) }) };

const found = (...binaries: string[]) => ({ machine: fakeMachine({ resolveBinary: (name) => (binaries.includes(name) ? `/opt/bin/${name}` : Promise.reject(new Error('not found')) as never) }) });
const agy = (listed: string[]) => ({ ...found('claude', 'codex', 'agy'), agyModels: () => listed.map((value) => ({ value, label: value })) });

test('defaultsFor gives the model and effort a harness starts on, and none when a local server offers no model', async () => {
  const { deps } = fakeDeps({ codexModel: () => undefined, codexModels: () => [] });
  expect(await defaultsFor(quietUi().ui, 'claude', undefined, {}, deps)).toEqual({ model: 'sonnet', effort: 'high' });
  expect(await defaultsFor(quietUi().ui, 'codex', undefined, {}, deps)).toEqual({ effort: 'high' }); // nothing to start from: the model is typed
  expect(await defaultsFor(quietUi().ui, 'codex', 'ollama', { ollama: ['qwen3:8b', 'x'] }, deps)).toEqual({ model: 'qwen3:8b', effort: 'high' });
  expect(await defaultsFor(quietUi().ui, 'agy', undefined, {}, deps)).toEqual({ model: antigravityModel });
});

test('"Other…" in the model list asks for the id', async () => {
  const { deps, written } = fakeDeps();
  const { ui } = quietUi({ 'Model and effort: sonnet at high, change them?': true, 'Model for the author': '\0other' });
  const withText: Ui = { ...ui, text: async (o) => (o.message === 'Model for the author' ? 'claude-x-1' : ui.text(o)) };
  const out = join(dir, 'n.json');
  await runInit({ repo: ['A/b'], out }, withText, deps);
  expect(roleOf(written, out, 'author').model).toBe('claude-x-1');
});

test('each question has one meaning: harness, then provider (only when there is a choice), then that provider\'s models, then the folder', async () => {
  const { deps, written } = fakeDeps({ ...running, configFolders: (h) => (h === 'codex' ? ['/home/d/.codex'] : []) });
  const selects: Record<string, string[]> = {};
  const { ui } = quietUi({ 'Add another account?': [true, false], 'Which agent CLI runs this account?': 'codex', 'Where does this account run?': 'lmstudio', 'Which account runs the reviewer?': 'codex-2', 'Model and effort: google/gemma-4-12b at high, change them?': true });
  const spy: Ui = { ...ui, select: async (o) => ((selects[o.message] = o.options.map((x) => `${x.value}${x.disabled ? ' (disabled)' : ''}`)), ui.select(o)) };
  const out = join(dir, 'p.json');
  await runInit({ repo: ['A/b'], out }, spy, deps);
  expect(selects['Which agent CLI runs this account?']).toEqual(['claude', 'codex']); // only the harnesses found, and only harnesses
  expect(selects['Where does this account run?']).toEqual(['\0native', 'lmstudio', 'ollama (disabled)']); // Ollama is there, not running
  expect(selects['Model for the reviewer']).toEqual(['google/gemma-4-12b', 'qwen/qwen3.8-27b', '\0other']); // only LM Studio's models, no cloud ones (the last one asked)
  expect(selects['Config folder of this Codex account']).toEqual(['/home/d/.codex', '\0inherit', '\0path']);
  expect(roleOf(written, out, 'reviewer')).toEqual({ profile: 'tassadar-agent', harness: 'codex', model: 'google/gemma-4-12b', provider: 'lmstudio' });
  expect(roleOf(written, out, 'author')).not.toHaveProperty('provider');
});

test('a local model id with a colon (Ollama) keeps it whole', async () => {
  const { deps, written } = fakeDeps({ machine: fakeMachine({ localModels: async (local) => (local === 'ollama' ? ['qwen3:8b'] : Promise.reject(new Error('down'))) }) });
  const { ui } = quietUi({ 'Add another account?': [true, false], 'Where does this account run?': 'ollama', 'Which account runs the author?': 'claude-2', 'Model for the author': 'qwen3:8b' });
  const out = join(dir, 'r.json');
  await runInit({ repo: ['A/b'], out }, ui, deps);
  expect(roleOf(written, out, 'author')).toMatchObject({ model: 'qwen3:8b', provider: 'ollama' });
});

test('--author-provider goes with the flag form and an unknown server is refused', async () => {
  const { deps, written } = fakeDeps();
  const out = join(dir, 'q.json');
  await runInit({ repo: ['A/b'], authorProfile: 'forge:artanis-agent', reviewerProfile: 'gh', author: 'codex:qwen3:8b', authorProvider: 'ollama', reviewer: 'claude:sonnet', out }, quietUi().ui, deps);
  expect(roleOf(written, out, 'author')).toEqual({ profile: 'artanis-agent', harness: 'codex', model: 'qwen3:8b', provider: 'ollama' });
  await expect(runInit({ repo: ['A/b'], author: 'codex:m', authorProvider: 'vllm', authorProfile: 'gh', reviewerProfile: 'forge:x', reviewer: 'claude:s', out }, quietUi().ui, deps)).rejects.toThrow('invalid provider');
});

test('Antigravity: its own models, no provider question even with a local server running, and never a folder', async () => {
  const { deps, written } = fakeDeps({ machine: { ...running.machine, resolveBinary: (name) => `/opt/bin/${name}` }, agyModels: () => [{ value: 'gemini-3.8-flash-low', label: 'gemini-3.8-flash-low', hint: 'Gemini 3.8 Flash (Low)' }] });
  const { ui, asked } = quietUi({ 'Add another account?': [true, false], 'Which agent CLI runs this account?': 'agy', 'Which account runs the author?': 'agy-2' });
  const out = join(dir, 's.json');
  await runInit({ repo: ['A/b'], out }, ui, deps);
  expect(asked).not.toContain('Where does this account run?');
  expect(asked.some((q) => q.startsWith('Config folder'))).toBe(false);
  expect(roleOf(written, out, 'author')).toEqual({ profile: 'artanis-agent', harness: 'agy', model: 'gemini-3.8-flash-low' });
});

test('--author agy:<model> is a valid flag form, and a provider on it is refused by the config', async () => {
  const { deps, written } = fakeDeps();
  const out = join(dir, 't.json');
  await runInit({ repo: ['A/b'], authorProfile: 'forge:artanis-agent', reviewerProfile: 'gh', author: 'agy:gemini-3.8-flash-low', reviewer: 'claude:sonnet', out }, quietUi().ui, deps);
  expect(roleOf(written, out, 'author').harness).toBe('agy');
  await expect(runInit({ repo: ['A/b'], authorProfile: 'forge:artanis-agent', reviewerProfile: 'gh', author: 'agy:m', authorProvider: 'lmstudio', reviewer: 'claude:sonnet', out }, quietUi().ui, deps)).rejects.toThrow('agy cannot use the provider "lmstudio"');
});
