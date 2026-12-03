import { chmodSync, existsSync, lstatSync, mkdirSync, mkdtempSync, readdirSync, readFileSync, readlinkSync, rmSync, symlinkSync, writeFileSync } from 'node:fs';
import { tmpdir } from 'node:os';
import { join } from 'node:path';
import { afterEach, beforeEach, expect, test, vi } from 'vitest';
import { ConfigRefused } from '../config/engine-edit.ts';
import { engineConfigPathOf, providersPathOf } from '../config/places.ts';
import { validEngineFile } from '../config/testing.ts';
import { createSkills, type SkillsDeps } from '../harnesses/skills.ts';
import { createSkill, createdSkillName } from './skill-create.ts';

// A temporary home, a fake folder for each account and a Carrier folder of its own: nothing here touches a real ~/.agents, ~/.claude, ~/.gemini or ~/.codex.
vi.mock('node:fs', async (importOriginal) => {
  const original = await importOriginal<typeof import('node:fs')>();
  return { ...original, renameSync: vi.fn(original.renameSync) };
});
const { renameSync } = await import('node:fs');

let root: string;
let home: string;
let folder: string;
let accounts: { work: string; side: string; codex: string };
beforeEach(() => {
  root = mkdtempSync(join(tmpdir(), 'sc-'));
  home = join(root, 'home');
  folder = join(root, 'carrier');
  accounts = { work: join(root, 'work'), side: join(root, 'side'), codex: join(root, 'codex') };
  mkdirSync(home);
  mkdirSync(folder);
  writeFileSync(engineConfigPathOf(folder), JSON.stringify(validEngineFile));
  writeFileSync(providersPathOf(folder), JSON.stringify({ providers: { claude: { harness: 'claude' }, work: { harness: 'claude', configDir: accounts.work }, side: { harness: 'claude', configDir: `${accounts.side}/` }, codex: { harness: 'codex', configDir: accounts.codex }, gemini: { harness: 'agy' } } }));
});
afterEach(() => {
  vi.mocked(renameSync).mockClear();
  for (const dir of [home, accounts.work]) {
    try {
      chmodSync(join(dir, 'skills'), 0o755);
    } catch {}
  }
  rmSync(root, { recursive: true, force: true });
});

const make = (name: string, extra: { description?: string; instructions?: string } = {}) => createSkill({ name, description: 'Ship a ticket', instructions: 'Read the ticket and build it.', ...extra }, home, engineConfigPathOf(folder), folder);
const skillHome = () => join(home, '.agents', 'skills');
/** Every path under the root, so "nothing is written" is a comparison and not a guess. */
const tree = (dir = root): string[] => readdirSync(dir, { withFileTypes: true }).flatMap((entry) => [join(dir, entry.name), ...(entry.isDirectory() ? tree(join(dir, entry.name)) : [])]).sort();
const refusal = (run: () => unknown) => {
  const before = tree();
  try {
    run();
  } catch (error) {
    if (error instanceof ConfigRefused === false) throw error;
    expect(tree(), 'a refusal writes nothing').toEqual(before);
    return { words: error.message, code: error.code, params: error.params };
  }
  throw new Error('expected a refusal');
};
const useAntigravity = (change: (file: Record<string, any>) => void) => {
  const edited = structuredClone(validEngineFile) as Record<string, any>;
  change(edited);
  writeFileSync(engineConfigPathOf(folder), JSON.stringify(edited));
};

test.each(['my-ship', 'a', 'a.b_c-d', 'x'.repeat(64), '9lives'])('the name %j is accepted and the skill is in the skill home', (name) => {
  const reply = make(name);
  expect(reply).toMatchObject({ name, path: join(skillHome(), name) });
  expect(readFileSync(join(skillHome(), name, 'SKILL.md'), 'utf8')).toContain(`name: ${name}\n`);
});

test.each([
  ['an empty name', ''],
  ['65 characters', 'x'.repeat(65)],
  ['.', '.'],
  ['..', '..'],
  ['a leading dot', '.hidden'],
  ['a slash inside', 'a/b'],
  ['a leading slash', '/x'],
  ['a colon', 'a:b'],
  ['a leading $', '$x'],
  ['a trailing newline', 'my-ship\n'],
  ['an accent', 'é'],
  ['a space', 'a b'],
])('%s is refused naming the rule, and nothing is written', (_what, name) => {
  const refused = refusal(() => make(name));
  expect(refused.code).toBe('config.problem');
  expect(refused.params).toEqual({ path: 'name', problem: 'invalidName' });
  expect(refused.words).toBe(`${JSON.stringify(name)} is not a valid skill name: use 1 to 64 letters, digits, "_", "." or "-", starting with a letter or a digit.`);
  expect(existsSync(join(home, '.agents'))).toBe(false);
});

test('the expression has no $ that would let a trailing newline through', () => {
  expect(createdSkillName.test('my-ship')).toBe(true);
  expect(createdSkillName.test('my-ship\n')).toBe(false);
  expect(createdSkillName.test('my-ship\r\n')).toBe(false);
});

test.each([
  ['a description with a line break', { description: 'one\ntwo' }, { path: 'description', problem: 'invalid' }],
  ['a blank description', { description: '  ' }, { path: 'description', problem: 'invalid' }],
  ['blank instructions', { instructions: ' \n ' }, { path: 'instructions', problem: 'empty' }],
])('%s is refused and nothing is written', (_what, extra, params) => {
  expect(refusal(() => make('my-ship', extra)).params).toEqual(params);
});

test('SKILL.md has the name and the description in its front matter and the instructions after it, and no temporary folder is left', () => {
  make('my-ship', { description: 'Ship: a "ticket" # now', instructions: '\nRead the ticket.\n\n- build it\n' });
  expect(readFileSync(join(skillHome(), 'my-ship', 'SKILL.md'), 'utf8')).toBe('---\nname: my-ship\ndescription: "Ship: a \\"ticket\\" # now"\n---\n\nRead the ticket.\n\n- build it\n');
  expect(readdirSync(skillHome())).toEqual(['my-ship']);
});

test('it links the skill into ~/.claude and the folder of every Claude Code account, once each, and Codex and Antigravity get none while no role uses Antigravity', () => {
  const reply = make('my-ship');
  const links = [join(home, '.claude'), accounts.work, join(accounts.side)].map((dir) => join(dir, 'skills', 'my-ship'));
  expect(reply.links).toEqual(links.map((path) => ({ harness: 'claude', path, linked: true })));
  for (const link of links) expect(readlinkSync(link)).toBe(join(skillHome(), 'my-ship'));
  expect(existsSync(join(accounts.codex, 'skills'))).toBe(false);
  expect(existsSync(join(home, '.gemini'))).toBe(false);
});

test('an account with no configDir and ~/.claude are the same folder, linked once', () => {
  expect(make('my-ship').links.filter((link) => link.path === join(home, '.claude', 'skills', 'my-ship'))).toHaveLength(1);
});

test.each([
  ['a role', (file: Record<string, any>) => (file.agents.reviewer.provider = 'gemini')],
  ['an extra reviewer', (file: Record<string, any>) => (file.agents.extraReviewers = { seg: { type: 'general', name: 'Seg', profile: 'author-bot', provider: 'gemini', model: 'm' } })],
  ['a failover step', (file: Record<string, any>) => (file.failover = { ...file.failover, roles: { author: [{ provider: 'gemini' }] } })],
])('Antigravity gets a link in ~/.gemini/skills when %s uses it', (_who, change) => {
  useAntigravity(change);
  const link = join(home, '.gemini', 'skills', 'my-ship');
  expect(make('my-ship').links).toContainEqual({ harness: 'agy', path: link, linked: true });
  expect(readlinkSync(link)).toBe(join(skillHome(), 'my-ship'));
});

test.each([
  ['the skill home', () => mkdirSync(join(skillHome(), 'my-ship'), { recursive: true }), () => join(skillHome(), 'my-ship')],
  ['the folder of a Claude Code account', () => mkdirSync(join(accounts.work, 'skills', 'my-ship'), { recursive: true }), () => join(accounts.work, 'skills', 'my-ship')],
  ['~/.claude, as a file', () => (mkdirSync(join(home, '.claude', 'skills'), { recursive: true }), writeFileSync(join(home, '.claude', 'skills', 'my-ship'), 'mine')), () => join(home, '.claude', 'skills', 'my-ship')],
  ['an account, as a link that points nowhere', () => (mkdirSync(join(accounts.side, 'skills'), { recursive: true }), symlinkSync(join(root, 'gone'), join(accounts.side, 'skills', 'my-ship'))), () => join(accounts.side, 'skills', 'my-ship')],
  ['Antigravity', () => mkdirSync(join(home, '.gemini', 'skills', 'my-ship'), { recursive: true }), () => join(home, '.gemini', 'skills', 'my-ship')],
])('a name taken in %s is refused naming the path, and nothing is overwritten nor written', (_where, take, at) => {
  useAntigravity((file) => (file.agents.reviewer.provider = 'gemini'));
  take();
  const before = tree();
  const refused = refusal(() => make('my-ship'));
  expect(refused).toEqual({ words: `There is already something at ${at()}, so the skill was not created and nothing was written.`, code: 'config.problem', params: { path: at(), problem: 'exists' } });
  expect(tree()).toEqual(before);
});

test('a taken name leaves what was there as it was', () => {
  mkdirSync(join(accounts.work, 'skills', 'my-ship'), { recursive: true });
  writeFileSync(join(accounts.work, 'skills', 'my-ship', 'SKILL.md'), 'mine');
  refusal(() => make('my-ship'));
  expect(readFileSync(join(accounts.work, 'skills', 'my-ship', 'SKILL.md'), 'utf8')).toBe('mine');
  expect(existsSync(skillHome())).toBe(false);
});

test('a link that cannot be made is reported by itself and does not undo the skill nor the other links', () => {
  writeFileSync(accounts.work, 'a file where the account folder should be');
  const reply = make('my-ship');
  expect(reply.links.map((link) => [link.path, link.linked])).toEqual([[join(home, '.claude', 'skills', 'my-ship'), true], [join(accounts.work, 'skills', 'my-ship'), false], [join(accounts.side, 'skills', 'my-ship'), true]]);
  expect(reply.links[1]).toMatchObject({ linked: false, error: expect.stringMatching(/^[A-Z]+$/) });
  expect(readFileSync(join(skillHome(), 'my-ship', 'SKILL.md'), 'utf8')).toContain('name: my-ship');
  expect(readlinkSync(join(accounts.side, 'skills', 'my-ship'))).toBe(join(skillHome(), 'my-ship'));
});

test.skipIf(process.getuid?.() === 0)('a read-only skills folder is a link that is reported', () => {
  mkdirSync(join(accounts.work, 'skills'), { recursive: true });
  chmodSync(join(accounts.work, 'skills'), 0o555);
  const reply = make('my-ship');
  expect(reply.links[1]).toEqual({ harness: 'claude', path: join(accounts.work, 'skills', 'my-ship'), linked: false, error: 'EACCES' });
  expect(reply.links[0]).toMatchObject({ linked: true });
});

test('a failure while writing leaves no half-written folder, only the empty skill home, and links nothing', () => {
  vi.mocked(renameSync).mockImplementationOnce(() => {
    throw Object.assign(new Error('boom'), { code: 'EXDEV' });
  });
  const path = join(skillHome(), 'my-ship');
  let refused: unknown;
  try {
    make('my-ship');
  } catch (error) {
    refused = error;
  }
  expect(refused).toMatchObject({ message: `The skill could not be written at ${path} (EXDEV), so nothing was created.`, code: 'config.problem', params: { path, problem: 'notWritten' } });
  expect(readdirSync(skillHome())).toEqual([]);
  expect(existsSync(join(home, '.claude'))).toBe(false);
});

test('engine.json that is not there is refused and nothing is written', () => {
  rmSync(engineConfigPathOf(folder));
  expect(refusal(() => make('my-ship')).params).toEqual({ path: '(file)', problem: 'notFound' });
});

// The list after the write, from the folders the harness reads (its own answer is the app's check): a linked account holds the skill, one that could not be linked does not.
test('a fresh list of an account that was linked holds the skill, and one that could not be linked does not', async () => {
  writeFileSync(accounts.work, 'a file where the account folder should be');
  make('my-ship');
  const rejects = () => Promise.reject(new Error('not asked'));
  const skills = createSkills({ home, folder, now: Date.now, timeoutMs: 50, claudeCommands: rejects, codexSkills: rejects, pluginList: rejects, agyPluginList: rejects, codexSystemSkills: join(root, 'none') } satisfies SkillsDeps);
  const names = async (harness: 'claude' | 'codex', configDir?: string) => (await skills.list(harness, configDir, { fresh: true })).skills.map((skill) => skill.name);
  expect(await names('claude')).toEqual(['my-ship']);
  expect(await names('claude', accounts.side)).toEqual(['my-ship']);
  expect(await names('claude', accounts.work)).toEqual([]);
  expect(await names('codex', accounts.codex)).toEqual(['my-ship']);
  expect(lstatSync(join(accounts.side, 'skills', 'my-ship')).isSymbolicLink()).toBe(true);
});
