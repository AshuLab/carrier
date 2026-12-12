import { mkdtempSync, rmSync, writeFileSync } from 'node:fs';
import { tmpdir } from 'node:os';
import { join } from 'node:path';
import { afterEach, beforeEach, expect, test } from 'vitest';
import { ConfigRefused } from './engine-edit.ts';
import { MAX_ENGINE_FILE_BYTES, readEngineConfig } from './engine-read.ts';
import { engineConfigPathOf, providersPathOf } from './places.ts';
import { addProjects, validEngineFile, validEngineRepos } from './testing.ts';

let folder: string;
const write = (text: string) => writeFileSync(engineConfigPathOf(folder), text);
beforeEach(() => {
  folder = mkdtempSync(join(tmpdir(), 'er-'));
  addProjects(folder, validEngineRepos);
});
afterEach(() => rmSync(folder, { recursive: true, force: true }));
const refusal = (run: () => unknown) => {
  try {
    run();
  } catch (error) {
    if (error instanceof ConfigRefused) return error;
    throw error;
  }
  throw new Error('expected a refusal');
};

test('a folder with no engine.json is not an error: it says so and gives the built-in defaults, with no roles or profiles', () => {
  const read = readEngineConfig(folder);
  expect(read.exists).toBe(false);
  expect(read.config).toMatchObject({ pollIntervalMinutes: 5, finishedWindowDays: 15, logLevel: 'info', repos: [], profiles: {}, limits: { maxConcurrentEpics: 3, maxReviews: 5, maxExecutionHours: 4, autoResume: false } });
  expect(read.config).not.toHaveProperty('agents');
});

test('the config is what the engine loads: the defaults under what the file sets, the orchestrator profile the author\'s when left out, and no accounts', () => {
  write(JSON.stringify({ ...validEngineFile, orchestratorProfile: undefined }));
  const read = readEngineConfig(folder);
  expect(read.exists).toBe(true);
  expect(read.config).toMatchObject({
    pollIntervalMinutes: 5,
    logLevel: 'info',
    limits: { maxReviews: 7, maxLeadRounds: 2, maxConcurrentEpics: 3 },
    orchestratorProfile: 'author-bot',
    repos: [{ name: 'AshuLab/carrier', skills: { ship: 'ship' } }, { name: 'acme/web', agents: { author: { model: 'opus' } } }],
    profiles: { 'author-bot': { kind: 'forge', agent: 'artanis-agent' }, 'reviewer-bot': { kind: 'gh' } },
    agents: { author: { provider: 'claude' }, reviewer: { provider: 'codex' } },
    skills: { ship: 'ship', fix: 'code-resolve', review: { review: 'code-review', publish: 'code-post' } },
  });
  expect(read.config).not.toHaveProperty('providers');
});

test('the extra reviewers keep the order of the file', () => {
  const extra = (name: string, type: string) => ({ type, name, profile: 'reviewer-bot', provider: 'codex', model: 'm' });
  write(JSON.stringify({ ...validEngineFile, agents: { ...validEngineFile.agents, extraReviewers: { zeta: extra('Zeta', 'ux'), alpha: extra('Alpha', 'sec') } } }));
  expect(Object.keys((readEngineConfig(folder).config as { agents: { extraReviewers: object } }).agents.extraReviewers)).toEqual(['zeta', 'alpha']);
});

test('a wrong value is refused as a write refuses it, with its key path and kind, because the engine would not run on it: nothing falls back to a default', () => {
  write(JSON.stringify({ ...validEngineFile, finishedWindowDays: 99 }));
  expect(refusal(() => readEngineConfig(folder))).toMatchObject({ code: 'config.problem', params: { path: 'finishedWindowDays', problem: 'invalid' } });
  write(JSON.stringify({ ...validEngineFile, repos: [{ name: 'nobody/knows' }] }));
  expect(refusal(() => readEngineConfig(folder))).toMatchObject({ code: 'config.problem', params: { path: 'repos[0]', problem: 'notAProject' } });
  writeFileSync(providersPathOf(folder), '{ nope');
  write(JSON.stringify(validEngineFile));
  expect(refusal(() => readEngineConfig(folder))).toMatchObject({ code: 'config.problem', params: { path: '(providers.json)', problem: 'invalid' } });
});

test('a file that is not JSON, not an object or too large is refused in words and never read as a config', () => {
  write('{ nope');
  expect(refusal(() => readEngineConfig(folder))).toMatchObject({ params: { path: '(file)', problem: 'notJson' } });
  write('[1]');
  expect(refusal(() => readEngineConfig(folder))).toMatchObject({ params: { path: '(file)', problem: 'notAnObject' } });
  write(`{"pad":"${'x'.repeat(MAX_ENGINE_FILE_BYTES)}"}`);
  expect(refusal(() => readEngineConfig(folder))).toMatchObject({ params: { path: '(file)', problem: 'tooLarge' } });
});
