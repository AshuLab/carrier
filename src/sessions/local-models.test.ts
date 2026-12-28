import { mkdtempSync, rmSync } from 'node:fs';
import { tmpdir } from 'node:os';
import { join } from 'node:path';
import { afterEach, beforeEach, expect, test } from 'vitest';
import { localContext } from '../harnesses/local.ts';
import type { AccountHarness } from '../harnesses/names.ts';
import { FakeChatRunner } from './fake.ts';
import { localModel, withLocal, withLocalModels, type LocalModels } from './local-models.ts';
import type { ChatEvent, ChatOption } from './runner.ts';

let dir: string;
beforeEach(() => void (dir = mkdtempSync(join(tmpdir(), 'local-'))));
afterEach(() => rmSync(dir, { recursive: true, force: true }));

const list: LocalModels = {
  list: async (server) => {
    if (server === 'ollama') throw new Error('nobody answers');
    return ['qwen/qwen3-4b', 'gemma'];
  },
  context: async () => 32_768,
};
const cloud: ChatOption[] = [{ id: 'model', label: 'Model', values: [{ id: 'opus', label: 'Opus' }], current: 'opus' }, { id: 'effort', label: 'Effort', values: [{ id: 'high', label: 'high' }], current: 'high' }];
async function open(harness: AccountHarness, options: Record<string, string>, account?: 'lmstudio' | 'ollama') {
  const runner = new FakeChatRunner();
  runner.setup = (conversation) => void (conversation.options = cloud);
  const conversation = await withLocal(runner, harness, account, list).open({ folder: dir, options, env: { ANTHROPIC_API_KEY: 'a real key', CLAUDE_CODE_USE_BEDROCK: '1' } });
  return { conversation, inner: runner.conversations[0]!, opened: runner.opened[0]! as unknown as { options: Record<string, string>; env: NodeJS.ProcessEnv; launch?: { launchArgs?: string[] } } };
}

test('an id is local only behind the name of a server, and an Ollama tag stays in it', () => {
  expect(localModel('ollama:qwen3:8b')).toEqual({ server: 'ollama', model: 'qwen3:8b' });
  expect(localModel('lmstudio/qwen')).toBeUndefined();
  expect(localModel(undefined)).toBeUndefined();
});

test('a model of the cloud opens as it always did', async () => {
  const { conversation, opened } = await open('claude', { model: 'opus', effort: 'high' });
  expect(opened.options).toEqual({ model: 'opus', effort: 'high' });
  expect(opened.env.ANTHROPIC_BASE_URL).toBeUndefined();
  expect(conversation.options).toEqual(cloud);
});

test('each agent is pointed at the server, with no real key, no effort and none of its cloud models', async () => {
  const claude = await open('claude', { model: 'lmstudio:qwen/qwen3-4b', effort: 'high', permissionMode: 'default' });
  expect(claude.opened.options).toEqual({ model: 'qwen/qwen3-4b', permissionMode: 'default' });
  expect(claude.opened.env).toMatchObject({ ANTHROPIC_BASE_URL: 'http://localhost:1234', ANTHROPIC_API_KEY: '', ANTHROPIC_DEFAULT_HAIKU_MODEL: 'qwen/qwen3-4b', CLAUDE_CODE_USE_BEDROCK: '' });
  expect(claude.conversation.options).toEqual([{ id: 'model', label: 'Model', values: [{ id: 'lmstudio:qwen/qwen3-4b', label: 'qwen3-4b', detail: 'LM Studio', efforts: [], local: true }], current: 'lmstudio:qwen/qwen3-4b' }]);
  const codex = await open('codex', { model: 'lmstudio:gemma' });
  expect(codex.opened.launch?.launchArgs).toEqual(['-c', 'model_provider="lmstudio"']);
  const opencode = await open('opencode', { model: 'lmstudio:gemma' });
  expect(opencode.opened.options.model).toBe('lmstudio/gemma');
  expect(JSON.parse(opencode.opened.env.OPENCODE_CONFIG_CONTENT!)).toMatchObject({ small_model: 'lmstudio/gemma', provider: { lmstudio: { options: { baseURL: 'http://localhost:1234/v1' } } } });
});

test('an account that names a server runs on it, whatever model it was asked', async () => {
  expect((await open('codex', {}, 'lmstudio')).opened.options).toEqual({ model: 'qwen/qwen3-4b' });
  expect((await open('codex', { model: 'gemma' }, 'lmstudio')).opened.options).toEqual({ model: 'gemma' });
  await expect(open('codex', { model: 'gpt' }, 'lmstudio')).rejects.toMatchObject({ code: 'agent.localModelGone' });
});

test('a server that is off, a model that is gone and an agent that cannot are refused: never the cloud', async () => {
  await expect(open('claude', { model: 'ollama:qwen3:8b' })).rejects.toMatchObject({ code: 'agent.localServerDown', params: { server: 'Ollama' } });
  await expect(open('claude', { model: 'lmstudio:gone' })).rejects.toMatchObject({ code: 'agent.localModelGone' });
  await expect(open('agy', { model: 'lmstudio:gemma' })).rejects.toMatchObject({ code: 'agent.noLocalModels' });
});

test('an open conversation keeps its model, and a turn says the context the server has and no price', async () => {
  const { conversation, inner } = await open('claude', { model: 'lmstudio:gemma' });
  await conversation.setOption('model', 'lmstudio:gemma');
  await expect(conversation.setOption('model', 'opus')).rejects.toMatchObject({ code: 'agent.option.valueUnknown' });
  await expect(conversation.setOption('effort', 'high')).rejects.toMatchObject({ code: 'agent.option.unknown' });
  const events: ChatEvent[] = [];
  conversation.onEvent((event) => void events.push(event));
  inner.emit({ kind: 'option', id: 'model', value: 'opus' });
  inner.emit({ kind: 'delta', text: 'hi' });
  await new Promise((resolve) => setImmediate(resolve));
  inner.emit({ kind: 'turn_end', outcome: 'ok', model: 'gemma', usage: { total_cost_usd: 1, context_window: 1_000_000, contextWindow: 258_400, input_tokens: 5 } });
  expect(events).toEqual([{ kind: 'delta', text: 'hi' }, { kind: 'turn_end', outcome: 'ok', model: 'lmstudio:gemma', usage: { input_tokens: 5, contextWindow: 32_768 } }]);
});

test('the models of the servers that answer come after the own ones, and alone for an account of a server', async () => {
  const ids = async (harness: AccountHarness, account?: 'lmstudio' | 'ollama') => (await withLocalModels(cloud, harness, account, list))[0]!.values.map((value) => value.id);
  expect(await ids('claude')).toEqual(['opus', 'lmstudio:qwen/qwen3-4b', 'lmstudio:gemma']);
  expect(await ids('claude', 'lmstudio')).toEqual(['lmstudio:qwen/qwen3-4b', 'lmstudio:gemma']);
  expect(await ids('agy')).toEqual(['opus']);
});

test('the context is the one the model was loaded with, and none while it is not loaded', async () => {
  const lmstudio = async () => ({ data: [{ id: 'a', loaded_context_length: 8192, max_context_length: 262_144 }, { id: 'b', max_context_length: 4096 }] });
  expect(await localContext('lmstudio', 'a', lmstudio)).toBe(8192);
  expect(await localContext('lmstudio', 'b', lmstudio)).toBeUndefined();
  expect(await localContext('ollama', 'qwen3:8b', async () => ({ models: [{ name: 'qwen3:8b', context_length: 4096 }] }))).toBe(4096);
  expect(await localContext('ollama', 'qwen3:8b', async () => ({ models: [] }))).toBeUndefined();
});
