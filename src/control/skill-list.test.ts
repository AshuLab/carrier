import { mkdtempSync, rmSync, writeFileSync } from 'node:fs';
import { tmpdir } from 'node:os';
import { join } from 'node:path';
import { afterEach, beforeEach, expect, test } from 'vitest';
import { ConfigRefused } from '../config/engine-edit.ts';
import { engineConfigPathOf, providersPathOf } from '../config/places.ts';
import { validEngineFile } from '../config/testing.ts';
import { FakeSkills } from '../harnesses/fake-skills.ts';
import type { SkillList } from '../harnesses/skills.ts';
import { skillListOf } from './skill-list.ts';

// The request that lists the skills of a role's account: the role is found in engine.json, its provider in providers.json, and the harness is asked for that account.
let folder: string;
let file: string;
let skills: FakeSkills;
const list: SkillList = { skills: [{ name: 'ship', description: 'Ship a ticket', origin: 'own', on: true }, { name: 'solve:tdd', description: 'Test first', origin: 'solve', on: true }, { name: 'old', description: '', origin: 'plugin', on: false }], approximate: false, at: 1_700_000_000_000 };

beforeEach(() => {
  folder = mkdtempSync(join(tmpdir(), 'sl-'));
  file = engineConfigPathOf(folder);
  skills = new FakeSkills();
  skills.listed = list;
  const edited = structuredClone(validEngineFile) as Record<string, any>;
  edited.agents.extraReviewers = { seguridad: { type: 'general', name: 'Seguridad', profile: 'author-bot', provider: 'work', model: 'm' } };
  writeFileSync(file, JSON.stringify(edited));
  writeFileSync(providersPathOf(folder), JSON.stringify({ providers: { claude: { harness: 'claude' }, codex: { harness: 'codex', configDir: '/acct/codex' }, work: { harness: 'claude', configDir: '/acct/work', displayName: 'Work account' } } }));
});
afterEach(() => rmSync(folder, { recursive: true, force: true }));

const refusal = async (run: Promise<unknown>) => {
  try {
    await run;
  } catch (error) {
    if (error instanceof ConfigRefused) return [error.message, error.code, error.params];
    throw error;
  }
  throw new Error('expected a refusal');
};

test('a role answers the list of its account with the harness and the name the app shows', async () => {
  expect(await skillListOf('author', false, file, folder, skills)).toEqual({ harness: 'claude', account: 'claude', ...list });
  expect(await skillListOf('reviewer', false, file, folder, skills)).toEqual({ harness: 'codex', account: 'codex', ...list });
  expect(skills.listAsked).toEqual([{ harness: 'claude', configDir: undefined, fresh: false }, { harness: 'codex', configDir: '/acct/codex', fresh: false }]);
});

test('an extra reviewer is found by its key, on its own account, and a fresh list is asked for when the call says so', async () => {
  expect(await skillListOf({ extraReviewer: 'seguridad' }, true, file, folder, skills)).toEqual({ harness: 'claude', account: 'Work account', ...list });
  expect(skills.listAsked).toEqual([{ harness: 'claude', configDir: '/acct/work', fresh: true }]);
});

test('an approximate list says so', async () => {
  const approximate = { ...list, approximate: true };
  skills.listed = approximate;
  expect(await skillListOf('author', false, file, folder, skills)).toMatchObject({ approximate: true });
});

test('an extra reviewer the file does not hold is refused naming its key', async () => {
  expect(await refusal(skillListOf({ extraReviewer: 'ghost' }, false, file, folder, skills))).toEqual(['There is no extra reviewer “ghost” in engine.json.', 'config.problem', { path: 'agents.extraReviewers.ghost', problem: 'noEntry' }]);
  expect(skills.listAsked).toEqual([]);
});

test('a role the file has no entry for is refused naming it', async () => {
  expect(await refusal(skillListOf('leadReviewer', false, file, folder, skills))).toEqual(['Lead reviewer has no entry in engine.json. Add it there first.', 'config.problem', { path: 'agents.leadReviewer', problem: 'noEntry' }]);
});

test('a provider that is not an account is refused and the harness is not asked', async () => {
  const edited = structuredClone(validEngineFile) as Record<string, any>;
  edited.agents.author.provider = 'gone';
  writeFileSync(file, JSON.stringify(edited));
  expect(await refusal(skillListOf('author', false, file, folder, skills))).toEqual(['Provider “gone” is not an account of providers.json, so there is no skill list to read.', 'config.problem', { path: 'agents.author.provider', problem: 'notAnAccount' }]);
  expect(skills.listAsked).toEqual([]);
});
