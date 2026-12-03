import { chmodSync, mkdirSync, mkdtempSync, readFileSync, realpathSync, rmSync, writeFileSync } from 'node:fs';
import { tmpdir } from 'node:os';
import { dirname, join } from 'node:path';
import type { query } from '@anthropic-ai/claude-agent-sdk';
import { afterEach, beforeEach, expect, test } from 'vitest';
import { claudeCommandsOver, codexSkillsOver, createSkills, type SkillsDeps } from './skills.ts';

let root: string;
beforeEach(() => {
  root = mkdtempSync(join(tmpdir(), 'carrier-skills-'));
});
afterEach(() => rmSync(root, { recursive: true, force: true }));

const touch = (path: string, text = '') => {
  mkdirSync(dirname(path), { recursive: true });
  writeFileSync(path, text);
};
const skill = (dir: string, name = 'ship', description?: string) => touch(join(dir, name, 'SKILL.md'), description === undefined ? '' : `---\nname: ${name}\ndescription: ${description}\n---\nbody\n`);
const json = (path: string, value: unknown) => touch(path, typeof value === 'string' ? value : JSON.stringify(value));

const home = () => join(root, 'home');
const account = () => join(root, 'account');
const carrier = () => join(root, 'carrier');
const plugin = (name: string, install = join(root, 'plugins', name)) => ({ id: `${name}@market`, installPath: install, enabled: true });
const system = () => join(root, 'etc-codex-skills');

let clock = 1_000_000;
/** A harness that does not answer: the reader falls back to folders. */
const silent = () => Promise.reject(new Error('claude is not installed'));
const fakeDeps = (over: Partial<SkillsDeps> = {}): SkillsDeps => ({
  home: home(),
  folder: carrier(),
  now: () => clock,
  timeoutMs: 20_000,
  claudeCommands: silent,
  codexSkills: silent,
  pluginList: async () => '[]',
  agyPluginList: async () => '[]',
  codexSystemSkills: system(),
  ...over,
});

type Command = { name: string; description: string; builtin?: boolean; descriptionEnding?: string };
const command = (name: string, description = 'does it', extra: Partial<Command> = {}): Command => ({ name, description, ...extra });

/** Claude Code answering `commands`, and what it was asked. */
function claude(commands: unknown | ((configDir: string | undefined) => unknown), over: Partial<SkillsDeps> = {}) {
  const asked: { configDir: string | undefined; folder: string }[] = [];
  const skills = createSkills(
    fakeDeps({
      claudeCommands: async (configDir, folder) => {
        asked.push({ configDir, folder });
        return typeof commands === 'function' ? (commands as (c: string | undefined) => unknown)(configDir) : commands;
      },
      ...over,
    }),
  );
  return { asked, skills, list: (configDir: string | undefined = account(), options?: { fresh?: boolean }) => skills.list('claude', configDir, options), has: (name: string, configDir: string | undefined = account()) => skills.has('claude', configDir, name) };
}

// --- Claude Code answers ---

test('Claude Code\'s list has each skill with its description and where it comes from, and leaves out the built-in commands', async () => {
  const { list } = claude([
    command('mine', 'my own (user)', { descriptionEnding: ' (user)' }),
    command('docx', 'word files (claude.ai sync)', { descriptionEnding: ' (claude.ai sync)' }),
    command('solve:ship', 'builds an epic'),
    command('other:thing', 'from another plugin'),
    command('compact', 'Claude Code\'s own', { builtin: true }),
  ]);
  expect(await list()).toEqual({
    skills: [
      { name: 'mine', description: 'my own', origin: 'own', on: true },
      { name: 'docx', description: 'word files', origin: 'claude.ai', on: true },
      { name: 'solve:ship', description: 'builds an epic', origin: 'solve', on: true },
      { name: 'other:thing', description: 'from another plugin', origin: 'plugin', on: true },
    ],
    approximate: false,
    at: clock,
  });
});

test('a name two rows share is listed once, and the built-in row of it does not hide the other', async () => {
  const { list } = claude([command('review', 'the built-in', { builtin: true }), command('review', 'the person\'s (user)', { descriptionEnding: ' (user)' }), command('review', 'again (user)', { descriptionEnding: ' (user)' })]);
  expect((await list()).skills).toEqual([{ name: 'review', description: 'the person\'s', origin: 'own', on: true }]);
});

test('it is asked as the account of the role, from the Carrier folder', async () => {
  const { list, asked } = claude([]);
  await list(account());
  expect(asked).toEqual([{ configDir: account(), folder: carrier() }]);
});

test('two accounts list different sets, and an empty account lists none of the person\'s skills', async () => {
  const { list } = claude((configDir: string | undefined) => (configDir === account() ? [command('mine', 'x (user)', { descriptionEnding: ' (user)' }), command('compact', 'x', { builtin: true })] : [command('compact', 'x', { builtin: true })]));
  expect((await list(account())).skills.map((s) => s.name)).toEqual(['mine']);
  expect(await list(join(root, 'empty'))).toMatchObject({ skills: [], approximate: false });
});

// --- Claude Code does not answer: the folders are read and the list is approximate ---

const foldersOfClaude = () => {
  skill(join(account(), 'skills'), 'mine', 'my own skill');
  touch(join(account(), 'commands', 'cmd.md'), '---\ndescription: "a command"\n---\n');
  const solve = plugin('solve');
  skill(join(solve.installPath, 'skills'), 'ship', 'builds');
  skill(join(plugin('off').installPath, 'skills'), 'hidden');
  return [solve, { ...plugin('off'), enabled: false }];
};

test('when Claude Code fails the list is read from folders and is approximate: skills, commands and the skills of plugins that are on', async () => {
  const plugins = foldersOfClaude();
  const skills = createSkills(fakeDeps({ pluginList: async () => JSON.stringify(plugins) }));
  expect(await skills.list('claude', account())).toEqual({
    skills: [
      { name: 'mine', description: 'my own skill', origin: 'own', on: true },
      { name: 'cmd', description: 'a command', origin: 'own', on: true },
      { name: 'solve:ship', description: 'builds', origin: 'solve', on: true },
    ],
    approximate: true,
    at: clock,
  });
});

test('the folders Claude Code is looked for in are the account\'s, ~/.claude when it has no configDir, and no repo\'s', async () => {
  skill(join(home(), '.claude', 'skills'), 'default-one');
  skill(join(root, 'repo', '.claude', 'skills'), 'in-a-repo');
  skill(join(carrier(), '.claude', 'skills'), 'in-the-carrier-folder');
  const skills = createSkills(fakeDeps());
  expect((await skills.list('claude', undefined)).skills.map((s) => s.name)).toEqual(['default-one']);
  expect((await skills.list('claude', account())).skills).toEqual([]);
});

test.each([
  ['a reply that is not an array', { commands: [] }],
  ['a command with no name', [{ description: 'x' }]],
  ['a command with no description', [{ name: 'x' }]],
  ['a reply that is not JSON-like at all', 'nope'],
])('%s cannot be read: the list is read from folders', async (_what, reply) => {
  skill(join(account(), 'skills'), 'mine');
  expect(await claude(reply).list()).toMatchObject({ skills: [{ name: 'mine' }], approximate: true });
});

test('a harness that does not answer in time is stopped, and the list is read from folders', async () => {
  skill(join(account(), 'skills'), 'mine');
  let signal: AbortSignal | undefined;
  const skills = createSkills(
    fakeDeps({
      timeoutMs: 20,
      claudeCommands: (_configDir, _folder, given) => {
        signal = given;
        return new Promise(() => {});
      },
    }),
  );
  expect(await skills.list('claude', account())).toMatchObject({ skills: [{ name: 'mine' }], approximate: true });
  expect(signal?.aborted).toBe(true);
});

test('a plugin list that fails or cannot be read leaves the other folders in the approximate list', async () => {
  skill(join(account(), 'skills'), 'mine');
  for (const pluginList of [async () => Promise.reject(new Error('down')), async () => 'not json', async () => '[{"nope":true}]']) {
    expect((await createSkills(fakeDeps({ pluginList })).list('claude', account())).skills.map((s) => s.name)).toEqual(['mine']);
  }
});

// --- kept for 60 seconds ---

test('the answer is kept for 60 seconds per harness, account and folder, and a call can ask for a fresh one', async () => {
  const { list, asked, skills } = claude([]);
  await list(account());
  await list(account());
  expect(asked).toHaveLength(1);
  await list(join(root, 'other'));
  expect(asked).toHaveLength(2);
  clock += 59_999;
  await list(account());
  expect(asked).toHaveLength(2);
  await list(account(), { fresh: true });
  expect(asked).toHaveLength(3);
  await list(account());
  expect(asked).toHaveLength(3);
  clock += 60_000;
  await list(account());
  expect(asked).toHaveLength(4);
  await skills.list('codex', account());
  expect(asked).toHaveLength(4);
});

test('a harness that did not answer is not asked again within the minute either', async () => {
  const asked: number[] = [];
  const skills = createSkills(fakeDeps({ claudeCommands: async () => (asked.push(1), Promise.reject(new Error('down'))) }));
  await skills.list('claude', account());
  await skills.list('claude', account());
  expect(asked).toHaveLength(1);
});

// --- has: the list ---

test('a name the list holds is present, a bare name matches a plugin skill, and a namespaced one only its plugin', async () => {
  const { has } = claude([command('mine', 'x (user)', { descriptionEnding: ' (user)' }), command('solve:ship'), command('solve:code-review')]);
  expect(await has('mine')).toBe('present');
  expect(await has('ship')).toBe('present');
  expect(await has('solve:ship')).toBe('present');
  expect(await has('other:ship')).toBe('absent');
  expect(await has('solve:mine')).toBe('absent');
});

test('a name the list does not hold is absent on a list that is not approximate', async () => {
  expect(await claude([command('solve:ship')]).has('review')).toBe('absent');
});

test('a name the approximate list does not hold cannot be told, and one it holds is present', async () => {
  skill(join(account(), 'skills'), 'mine');
  const skills = createSkills(fakeDeps());
  expect(await skills.has('claude', account(), 'mine')).toBe('present');
  expect(await skills.has('claude', account(), 'ship')).toBe('cannot-tell');
});

test('a skill that lives only inside a repo is not held', async () => {
  skill(join(root, 'repo', '.claude', 'skills'), 'only-here');
  expect(await claude([]).has('only-here')).toBe('absent');
});

// --- the harness's own options ---

const sdk = (commands: unknown[] = []) => {
  const calls: { prompt: AsyncIterable<unknown>; options: Record<string, unknown> }[] = [];
  let closed = 0;
  const fake = ((input: (typeof calls)[number]) => {
    calls.push(input);
    return { initializationResult: async () => ({ commands }), close: () => closed++ };
  }) as unknown as typeof query;
  return { fake, calls, closed: () => closed };
};

test('Claude Code is started with no turn, hooks off and no MCP servers, as the account, from the folder it is given', async () => {
  const { fake, calls, closed } = sdk([command('mine')]);
  mkdirSync(carrier(), { recursive: true });
  const signal = new AbortController().signal;
  expect(await claudeCommandsOver(fake, () => '/the/claude')(account(), carrier(), signal)).toEqual([command('mine')]);
  const { prompt, options } = calls[0]!;
  expect(options).toMatchObject({ cwd: carrier(), settings: { disableAllHooks: true }, strictMcpConfig: true });
  expect((options.env as Record<string, string>).CLAUDE_CONFIG_DIR).toBe(account());
  // the prompt never yields: no message is ever sent, so there is no turn and no model call
  const next = prompt[Symbol.asyncIterator]().next();
  expect(await Promise.race([next, new Promise((resolve) => setTimeout(() => resolve('waiting'), 30))])).toBe('waiting');
  expect(closed()).toBe(1);
});

test('the process is stopped when the reader is told to give up', async () => {
  const { fake, calls } = sdk();
  const controller = new AbortController();
  await claudeCommandsOver(fake, () => '/the/claude')(undefined, carrier(), controller.signal);
  controller.abort();
  expect((calls[0]!.options.abortController as AbortController).signal.aborted).toBe(true);
});

// --- Codex answers ---

type CodexSkill = { name: string; description: string; enabled?: boolean; scope?: string; pluginId?: string | null };
const reply = (...skills: CodexSkill[]) => ({ data: [{ cwd: '/the/carrier/folder', skills, errors: [] }] });
const listedBy = (skills: unknown | ((configDir: string | undefined) => unknown), over: Partial<SkillsDeps> = {}) => {
  const asked: { configDir: string | undefined; folder: string }[] = [];
  const api = createSkills(
    fakeDeps({
      codexSkills: async (configDir, folder) => {
        asked.push({ configDir, folder });
        return typeof skills === 'function' ? (skills as (c: string | undefined) => unknown)(configDir) : skills;
      },
      ...over,
    }),
  );
  return { asked, api, list: (configDir: string | undefined = account(), options?: { fresh?: boolean }) => api.list('codex', configDir, options), has: (name: string, configDir: string | undefined = account()) => api.has('codex', configDir, name) };
};

test('Codex\'s list has each skill with its description and where it comes from, and the ones that are off are marked off', async () => {
  const { list } = listedBy(
    reply(
      { name: 'mine', description: 'my own' },
      { name: 'imagegen', description: 'Codex\'s own', scope: 'system' },
      { name: 'solve:ship', description: 'builds an epic', pluginId: 'solve@market' },
      { name: 'other:thing', description: 'from another plugin', pluginId: 'other@market' },
      { name: 'quiet', description: 'turned off', enabled: false },
      { name: 'mine', description: 'the same name from another folder' },
    ),
  );
  expect(await list()).toEqual({
    skills: [
      { name: 'mine', description: 'my own', origin: 'own', on: true },
      { name: 'imagegen', description: 'Codex\'s own', origin: 'own', on: true },
      { name: 'solve:ship', description: 'builds an epic', origin: 'solve', on: true },
      { name: 'other:thing', description: 'from another plugin', origin: 'plugin', on: true },
      { name: 'quiet', description: 'turned off', origin: 'own', on: false },
    ],
    approximate: false,
    at: clock,
  });
});

test('Codex is asked as the account of the role, from the Carrier folder, and the list is kept for 60 seconds', async () => {
  const { list, asked } = listedBy(reply());
  await list(account());
  await list(account());
  expect(asked).toEqual([{ configDir: account(), folder: carrier() }]);
  await list(account(), { fresh: true });
  expect(asked).toHaveLength(2);
  clock += 60_000;
  await list(account());
  expect(asked).toHaveLength(3);
});

test('Codex does not read folders when it answers: a skill only in a folder is not on its list', async () => {
  skill(join(account(), 'skills'), 'on-disk');
  const { list } = listedBy(reply());
  expect(await list()).toMatchObject({ skills: [], approximate: false });
});

test('has for Codex is the list: present when it holds the name (a bare name matches a plugin\'s), absent when it does not, and a skill that is off is still held', async () => {
  const { has } = listedBy(reply({ name: 'mine', description: 'x' }, { name: 'solve:ship', description: 'x', pluginId: 'solve@market' }, { name: 'quiet', description: 'x', enabled: false }));
  expect(await has('mine')).toBe('present');
  expect(await has('ship')).toBe('present');
  expect(await has('solve:ship')).toBe('present');
  expect(await has('quiet')).toBe('present');
  expect(await has('review')).toBe('absent');
  expect(await has('other:ship')).toBe('absent');
});

test.each([
  ['a reply with no data', { skills: [] }],
  ['a reply that is not an object', 'nope'],
  ['an entry with no skills', { data: [{ cwd: 'x' }] }],
  ['a skill with no name', reply({ description: 'x' } as CodexSkill)],
  ['a skill with no description', reply({ name: 'x' } as CodexSkill)],
])('%s cannot be read: the list is read from folders and is approximate', async (_what, answer) => {
  skill(join(account(), 'skills'), 'mine');
  const { list, has } = listedBy(answer);
  expect(await list()).toMatchObject({ skills: [{ name: 'mine' }], approximate: true });
  expect(await has('review')).toBe('cannot-tell');
});

test('Codex failing or not answering in time falls back to folders, and the process is stopped', async () => {
  skill(join(account(), 'skills'), 'mine');
  expect(await createSkills(fakeDeps({ codexSkills: async () => Promise.reject(new Error('codex is not installed')) })).list('codex', account())).toMatchObject({ skills: [{ name: 'mine' }], approximate: true });
  let signal: AbortSignal | undefined;
  const slow = createSkills(
    fakeDeps({
      timeoutMs: 20,
      codexSkills: (_configDir, _folder, given) => {
        signal = given;
        return new Promise(() => {});
      },
    }),
  );
  expect(await slow.list('codex', account())).toMatchObject({ skills: [{ name: 'mine' }], approximate: true });
  expect(signal?.aborted).toBe(true);
});

// --- the reader of `codex app-server`, against a stand-in that speaks its protocol ---

/** A `codex` that answers like `app-server` and writes what it was given (arguments, CODEX_HOME, cwd and every line) to `seen.json`. */
const fakeCodex = (mode: 'ok' | 'error' | 'exit' | 'hang' = 'ok') => {
  const bin = join(root, 'bin', `codex-${mode}.mjs`);
  touch(
    bin,
    `#!/usr/bin/env node
import { writeFileSync } from 'node:fs';
import { createInterface } from 'node:readline';
const seen = { args: process.argv.slice(2), home: process.env.CODEX_HOME, cwd: process.cwd(), lines: [] };
const out = (m) => process.stdout.write(JSON.stringify(m) + '\\n');
createInterface({ input: process.stdin }).on('line', (line) => {
  const m = JSON.parse(line);
  seen.lines.push(m);
  writeFileSync(${JSON.stringify(join(root, 'seen.json'))}, JSON.stringify(seen));
  if ('${mode}' === 'exit') process.exit(3);
  if ('${mode}' === 'hang') return;
  if (m.method === 'initialize') out({ method: 'remoteControl/status/changed', params: {} }), out({ id: m.id, result: { codexHome: process.env.CODEX_HOME } });
  if (m.method === 'skills/list') out('${mode}' === 'error' ? { id: m.id, error: { code: -1, message: 'boom' } } : { id: m.id, result: { data: [{ cwd: m.params.cwds[0], skills: [{ name: 'mine', description: 'x', enabled: true }], errors: [] }] } });
});
`,
  );
  chmodSync(bin, 0o755);
  return bin;
};
const seen = () => JSON.parse(readFileSync(join(root, 'seen.json'), 'utf8')) as { args: string[]; home: string; cwd: string; lines: { id?: number; method?: string; params?: { cwds?: string[] } }[] };

test('Codex is started as app-server with the account\'s CODEX_HOME in the Carrier folder, sent initialize and then skills/list for that folder and nothing else', async () => {
  mkdirSync(carrier(), { recursive: true });
  const reply = await codexSkillsOver(() => fakeCodex())(account(), carrier(), new AbortController().signal);
  expect(reply).toEqual({ data: [{ cwd: carrier(), skills: [{ name: 'mine', description: 'x', enabled: true }], errors: [] }] });
  const { args, home, cwd, lines } = seen();
  expect(args).toEqual(['app-server']);
  expect(home).toBe(account());
  expect(realpathSync(cwd)).toBe(realpathSync(carrier()));
  expect(lines.map((line) => line.method)).toEqual(['initialize', 'initialized', 'skills/list']);
  expect(lines[2]!.params).toEqual({ cwds: [carrier()] });
});

test('the reader rejects on an error reply, on the process leaving before it answers, on no binary, and when told to give up', async () => {
  mkdirSync(carrier(), { recursive: true });
  const signal = () => new AbortController().signal;
  await expect(codexSkillsOver(() => fakeCodex('error'))(account(), carrier(), signal())).rejects.toThrow(/skills\/list failed: boom/);
  await expect(codexSkillsOver(() => fakeCodex('exit'))(account(), carrier(), signal())).rejects.toThrow(/exited with 3/);
  await expect(codexSkillsOver(() => join(root, 'nope'))(account(), carrier(), signal())).rejects.toThrow();
  await expect(
    codexSkillsOver(() => {
      throw new Error('cannot find the real "codex" binary on PATH');
    })(account(), carrier(), signal()),
  ).rejects.toThrow(/cannot find/);
  const controller = new AbortController();
  const hung = codexSkillsOver(() => fakeCodex('hang'))(account(), carrier(), controller.signal);
  setTimeout(() => controller.abort(), 100);
  await expect(hung).rejects.toThrow(/given up/);
});

// --- Codex does not answer, and Antigravity is not asked yet: the folders are read ---

const codex = (over: Partial<SkillsDeps> = {}) => {
  const skills = createSkills(fakeDeps(over));
  return { list: (configDir: string | undefined = account()) => skills.list('codex', configDir), has: (name: string, ...configDir: [string | undefined] | []) => skills.has('codex', configDir.length === 0 ? account() : configDir[0], name) };
};

test.each([
  ['the skills folder of the account', () => join(account(), 'skills')],
  ['its .system folder', () => join(account(), 'skills', '.system')],
  ['~/.agents/skills', () => join(home(), '.agents', 'skills')],
  ['the skills folder of the machine', system],
])('a Codex skill in %s is on the approximate list', async (_where, dir) => {
  skill(dir(), 'ship', 'builds');
  expect(await codex().list()).toMatchObject({ skills: [{ name: 'ship', description: 'builds', origin: 'own', on: true }], approximate: true });
});

test('a Codex skill of a plugin in the cache of the account is listed with its plugin, and Solve\'s is Solve\'s', async () => {
  skill(join(account(), 'plugins', 'cache', 'market', 'solve', '1.0', 'skills'));
  skill(join(account(), 'plugins', 'cache', 'market', 'other', '1.0', 'skills'), 'thing');
  touch(join(account(), 'plugins', 'cache', '.DS_Store'));
  expect((await codex().list()).skills).toMatchObject([{ name: 'other:thing', origin: 'plugin' }, { name: 'solve:ship', origin: 'solve' }]);
  expect(await codex().has('ship')).toBe('present');
});

test('an account with no configDir reads ~/.codex, and the other account is not read', async () => {
  skill(join(home(), '.codex', 'skills'));
  expect(await codex().has('ship', undefined)).toBe('present');
  expect(await codex().has('ship')).toBe('cannot-tell');
});

test('a Codex skills folder with no SKILL.md in it does not count, and a repo\'s folder is not read', async () => {
  mkdirSync(join(account(), 'skills', 'ship'), { recursive: true });
  skill(join(root, 'repo', '.agents', 'skills'), 'review');
  expect((await codex().list()).skills).toEqual([]);
});

test('a plugin cache that cannot be read leaves the rest of the approximate list', async () => {
  skill(join(account(), 'skills'), 'mine');
  touch(join(account(), 'plugins', 'cache', 'market', 'solve', '1.0', 'skills', 'review', 'SKILL.md'));
  const cache = join(account(), 'plugins', 'cache');
  chmodSync(cache, 0o000);
  try {
    expect((await codex().list()).skills.map((s) => s.name)).toEqual(['mine']);
  } finally {
    chmodSync(cache, 0o755);
  }
});

const gemini = () => join(home(), '.gemini');
const agy = (list: unknown[] | string | Error = []) => {
  const asked: string[] = [];
  const skills = createSkills(
    fakeDeps({
      agyPluginList: async (where) => {
        asked.push(where);
        if (list instanceof Error) throw list;
        return typeof list === 'string' ? list : JSON.stringify(list);
      },
    }),
  );
  return { asked, list: () => skills.list('agy', undefined), has: (name: string) => skills.has('agy', undefined, name) };
};

test.each([
  ['~/.gemini/config/skills', () => join(gemini(), 'config', 'skills')],
  ['~/.gemini/antigravity-cli/skills', () => join(gemini(), 'antigravity-cli', 'skills')],
  ['~/.gemini/skills', () => join(gemini(), 'skills')],
  ['the built-in skills folder', () => join(gemini(), 'antigravity', 'builtin', 'skills')],
])('an agy skill in %s is on the approximate list', async (_where, dir) => {
  skill(dir());
  expect(await agy().list()).toMatchObject({ skills: [{ name: 'ship' }], approximate: true });
});

test('an agy skill in an entry of the manifest of the user, or of a plugin that is on, is on the list, listed from the Carrier folder', async () => {
  skill(join(root, 'elsewhere', 'skills'));
  json(join(gemini(), 'config', 'skills.json'), { entries: [{ path: join(root, 'elsewhere', 'skills') }] });
  skill(join(root, 'plug', 'skills'), 'review');
  skill(join(root, 'off', 'skills'), 'hidden');
  const { list, asked } = agy([{ name: 'solve', path: join(root, 'plug'), enabled: true }, { name: 'off', path: join(root, 'off'), enabled: false }]);
  expect((await list()).skills.map((s) => s.name)).toEqual(['ship', 'solve:review']);
  expect(asked).toEqual([carrier()]);
});

test.each([[new Error('agy is not installed')], ['not json'], [[{ nope: true }]]])('a plugin list that fails or cannot be read leaves the folders on the agy list', async (plugins) => {
  skill(join(gemini(), 'skills'));
  expect(await agy(plugins).has('ship')).toBe('present');
  expect(await agy(plugins).has('review')).toBe('cannot-tell');
});

test('a manifest of agy that cannot be read leaves the other places on the list', async () => {
  json(join(gemini(), 'config', 'skills.json'), 'not json');
  skill(join(gemini(), 'skills'));
  expect((await agy().list()).skills.map((s) => s.name)).toEqual(['ship']);
});
