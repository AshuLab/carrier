import { execFile, spawn } from 'node:child_process';
import { existsSync } from 'node:fs';
import { readdir, readFile, stat } from 'node:fs/promises';
import { homedir } from 'node:os';
import { join, resolve } from 'node:path';
import { createInterface } from 'node:readline';
import { query as sdkQuery } from '@anthropic-ai/claude-agent-sdk';
import { createScopedLogger } from '@ashulab/universal-logger';
import { carrierHome } from '../config/places.ts';
import { resolveBinary } from './common.ts';
import { configDirVariable, type HarnessName, harnessLabel } from './names.ts';

/** `cannot-tell` is never a reason to stop anything: it means the list is approximate and does not hold the name. */
export type SkillAnswer = 'present' | 'absent' | 'cannot-tell';

/** Where a listed skill comes from: Solve's plugin, the person's own, any other plugin, or claude.ai (synced to the account). */
export type SkillOrigin = 'solve' | 'own' | 'plugin' | 'claude.ai';

export interface ListedSkill {
  /** The full name the harness lists: `plugin:name` for a plugin's skill. */
  name: string;
  description: string;
  origin: SkillOrigin;
  /** False for a skill the harness lists and has turned off (Codex's `enabled: false`). Claude Code's initialization never lists an off skill: a disabled plugin's are left out. */
  on: boolean;
}

export interface SkillList {
  skills: ListedSkill[];
  /** True when the list was read from folders and not given by the harness: a name that is not on it may still exist. */
  approximate: boolean;
  /** When it was read (epoch ms). */
  at: number;
}

export interface Skills {
  /** The skills the harness runs as the account of `configDir`, asked from the Carrier folder and never from a repo. Kept for 60 seconds per harness, account and folder; `fresh` asks again. Never rejects: a harness that does not answer gives the approximate list read from folders. */
  list(harness: HarnessName, configDir: string | undefined, options?: { fresh?: boolean }): Promise<SkillList>;
  /** Whether the list of the account holds `name` (a bare name matches a `plugin:name`); a name it does not hold is absent on a list that is not approximate and cannot-tell on one that is. */
  has(harness: HarnessName, configDir: string | undefined, name: string): Promise<SkillAnswer>;
}

/** What the readers need from the machine, replaceable by a test. */
export interface SkillsDeps {
  /** The user's home; `~/.claude` and `~/.codex` are the account's folder when it has no `configDir`. */
  home: string;
  /** The Carrier folder: the folder the harness is asked from. */
  folder: string;
  now: () => number;
  /** How long the harness has to answer before the list is read from folders. */
  timeoutMs: number;
  /** The `commands` of Claude Code's initialization, started as the account of `configDir` from `folder`, with no turn, hooks off and no MCP servers; rejects when it fails, and stops what it started when `signal` aborts. */
  claudeCommands: (configDir: string | undefined, folder: string, signal: AbortSignal) => Promise<unknown>;
  /** The `result` of Codex's `skills/list` for `folder`, after `initialize`, from `codex app-server` started with `CODEX_HOME` set to `configDir` (the process environment when none); rejects when it fails, and stops what it started when `signal` aborts. */
  codexSkills: (configDir: string | undefined, folder: string, signal: AbortSignal) => Promise<unknown>;
  /** The output of `claude plugin list --json` run with `CLAUDE_CONFIG_DIR` set to `configDir` (the process environment when none); rejects when it fails. */
  pluginList: (configDir: string | undefined, folder: string) => Promise<string>;
  /** The output of `agy plugin list --json` run in `folder`; rejects when it fails. */
  agyPluginList: (folder: string) => Promise<string>;
  /** The folder Codex reads for every user of the machine. */
  codexSystemSkills: string;
}

const log = createScopedLogger('skills');

const cacheMs = 60_000;

/** A file or folder that is not there is a no; any other failure (permissions, for one) means the place was not read. */
async function exists(path: string): Promise<boolean> {
  try {
    await stat(path);
    return true;
  } catch (error) {
    const code = (error as NodeJS.ErrnoException).code;
    if (code === 'ENOENT' || code === 'ENOTDIR') return false;
    throw error;
  }
}

/** The names in a folder, in order; a folder that is not there has none. */
async function entriesOf(dir: string): Promise<string[]> {
  try {
    return (await readdir(dir)).sort();
  } catch (error) {
    const code = (error as NodeJS.ErrnoException).code;
    if (code === 'ENOENT' || code === 'ENOTDIR') return [];
    throw error;
  }
}

/** `a:b` is the skill `b` of the plugin `a`; a bare name is the skill of any plugin. */
function splitName(name: string): { plugin: string | undefined; skill: string } {
  const colon = name.indexOf(':');
  return colon < 0 ? { plugin: undefined, skill: name } : { plugin: name.slice(0, colon), skill: name.slice(colon + 1) };
}

/** The ending Claude Code adds to a description tells where a skill comes from; a plugin's skill has none and a `plugin:` in its name. */
function originOf(name: string, ending: string | undefined): SkillOrigin {
  if (ending?.includes('claude.ai sync')) return 'claude.ai';
  if (name.startsWith('solve:')) return 'solve';
  return name.includes(':') ? 'plugin' : 'own';
}

/** The skills of `reply`, the `commands` of Claude Code's initialization, without its built-in commands. Throws on a reply that is not what it should be. */
function claudeSkillsOf(reply: unknown): ListedSkill[] {
  if (!Array.isArray(reply)) throw new Error('the commands are not an array');
  const listed = new Map<string, ListedSkill>();
  for (const entry of reply as { name?: unknown; description?: unknown; builtin?: unknown; descriptionEnding?: unknown }[]) {
    if (typeof entry !== 'object' || entry === null || typeof entry.name !== 'string' || typeof entry.description !== 'string') throw new Error('a command has no name or no description');
    if (entry.builtin === true || listed.has(entry.name)) continue;
    const ending = typeof entry.descriptionEnding === 'string' ? entry.descriptionEnding : undefined;
    const description = ending && entry.description.endsWith(ending) ? entry.description.slice(0, -ending.length) : entry.description;
    listed.set(entry.name, { name: entry.name, description, origin: originOf(entry.name, ending), on: true });
  }
  return [...listed.values()];
}

/** The skills of `reply`, the `result` of Codex's `skills/list`: `data` holds one entry for each folder asked, with its `skills`; `enabled: false` is a skill that is off. Codex names a plugin's skill `plugin:name` itself. Throws on a reply that is not what it should be. */
function codexSkillsOf(reply: unknown): ListedSkill[] {
  const data = (reply as { data?: unknown } | null)?.data;
  if (!Array.isArray(data)) throw new Error('the reply has no data');
  const listed = new Map<string, ListedSkill>();
  for (const entry of data as { skills?: unknown }[]) {
    if (!Array.isArray(entry?.skills)) throw new Error('an entry has no skills');
    for (const found of entry.skills as { name?: unknown; description?: unknown; enabled?: unknown }[]) {
      if (typeof found !== 'object' || found === null || typeof found.name !== 'string' || typeof found.description !== 'string') throw new Error('a skill has no name or no description');
      if (!listed.has(found.name)) listed.set(found.name, { name: found.name, description: found.description, origin: originOf(found.name, undefined), on: found.enabled !== false });
    }
  }
  return [...listed.values()];
}

/** The `description:` of the front matter of a SKILL.md; empty when there is none or the file cannot be read. */
async function descriptionOf(file: string): Promise<string> {
  try {
    const front = /^---\r?\n([\s\S]*?)\r?\n---/.exec(await readFile(file, 'utf8'))?.[1] ?? '';
    return /^description:\s*(.*)$/m.exec(front)?.[1]?.trim().replace(/^(["'])(.*)\1$/, '$2') ?? '';
  } catch {
    return '';
  }
}

/** The folders of `dir` that hold a SKILL.md, as skills of `plugin` (the person's own when none). A place that cannot be read is logged and has none. */
async function skillsIn(dir: string, plugin?: string): Promise<ListedSkill[]> {
  try {
    const found: ListedSkill[] = [];
    for (const entry of await entriesOf(dir)) {
      const file = join(dir, entry, 'SKILL.md');
      if (!(await exists(file))) continue;
      const name = plugin === undefined ? entry : `${plugin}:${entry}`;
      found.push({ name, description: await descriptionOf(file), origin: plugin === undefined ? 'own' : plugin === 'solve' ? 'solve' : 'plugin', on: true });
    }
    return found;
  } catch (error) {
    log.warn('could not read a folder where a skill may be', { folder: dir, error: error instanceof Error ? error.message : String(error) });
    return [];
  }
}

/** The enabled plugins `claude plugin list --json` reports. Throws on anything it cannot read. */
function claudePluginsOf(output: string): { plugin: string; installPath: string }[] {
  const list: unknown = JSON.parse(output);
  if (!Array.isArray(list)) throw new Error('the plugin list is not an array');
  return list.flatMap((entry: { id?: unknown; installPath?: unknown; enabled?: unknown }) => {
    if (entry.enabled === false) return [];
    if (typeof entry.id !== 'string' || typeof entry.installPath !== 'string') throw new Error('a plugin has no id or no install path');
    return [{ plugin: entry.id.split('@')[0]!, installPath: entry.installPath }];
  });
}

const attempt = async <T>(what: string, read: () => Promise<T[]>): Promise<T[]> => {
  try {
    return await read();
  } catch (error) {
    log.warn('could not read where a harness keeps skills', { where: what, error: error instanceof Error ? error.message : String(error) });
    return [];
  }
};

async function claudeFolders(deps: SkillsDeps, configDir: string | undefined): Promise<ListedSkill[]> {
  const user = configDir ?? join(deps.home, '.claude');
  const commands = await attempt('the commands folder', async () => {
    const found: ListedSkill[] = [];
    for (const entry of await entriesOf(join(user, 'commands'))) if (entry.endsWith('.md')) found.push({ name: entry.slice(0, -3), description: await descriptionOf(join(user, 'commands', entry)), origin: 'own', on: true });
    return found;
  });
  const plugins = await attempt('the plugin list', async () => {
    const found: ListedSkill[] = [];
    for (const { plugin, installPath } of claudePluginsOf(await deps.pluginList(configDir, deps.folder))) found.push(...(await skillsIn(join(installPath, 'skills'), plugin)));
    return found;
  });
  return [...(await skillsIn(join(user, 'skills'))), ...commands, ...plugins];
}

async function codexFolders(deps: SkillsDeps, configDir: string | undefined): Promise<ListedSkill[]> {
  const user = configDir ?? join(deps.home, '.codex');
  const own: ListedSkill[] = [];
  for (const dir of [join(user, 'skills'), join(user, 'skills', '.system'), join(deps.home, '.agents', 'skills'), deps.codexSystemSkills]) own.push(...(await skillsIn(dir)));
  // <marketplace>/<plugin>/<version>/skills/<name>/SKILL.md
  const cache = join(user, 'plugins', 'cache');
  const plugins = await attempt('the plugin cache', async () => {
    const found: ListedSkill[] = [];
    for (const market of await entriesOf(cache)) {
      for (const plugin of await entriesOf(join(cache, market))) {
        for (const version of await entriesOf(join(cache, market, plugin))) found.push(...(await skillsIn(join(cache, market, plugin, version, 'skills'), plugin)));
      }
    }
    return found;
  });
  return [...own, ...plugins];
}

async function agyFolders(deps: SkillsDeps): Promise<ListedSkill[]> {
  const gemini = join(deps.home, '.gemini');
  const own: ListedSkill[] = [];
  for (const dir of [join(gemini, 'config', 'skills'), join(gemini, 'antigravity-cli', 'skills'), join(gemini, 'skills'), join(gemini, 'antigravity', 'builtin', 'skills')]) own.push(...(await skillsIn(dir)));
  // The filters of a manifest may hide what it points at; the list is approximate anyway.
  const manifest = await attempt('the manifest of the user', async () => {
    let text: string;
    try {
      text = await readFile(join(gemini, 'config', 'skills.json'), 'utf8');
    } catch (error) {
      if ((error as NodeJS.ErrnoException).code === 'ENOENT') return [];
      throw error;
    }
    const entries = (JSON.parse(text) as { entries?: unknown }).entries ?? [];
    if (!Array.isArray(entries)) throw new Error('the manifest has no list of entries');
    const found: ListedSkill[] = [];
    for (const entry of entries as { path?: unknown }[]) {
      if (typeof entry.path !== 'string') throw new Error('an entry of the manifest has no path');
      found.push(...(await skillsIn(resolve(gemini, 'config', entry.path))));
    }
    return found;
  });
  const plugins = await attempt('the plugin list', async () => {
    const list: unknown = JSON.parse(await deps.agyPluginList(deps.folder));
    if (!Array.isArray(list)) throw new Error('the plugin list is not an array');
    const found: ListedSkill[] = [];
    for (const entry of list as { name?: unknown; path?: unknown; enabled?: unknown }[]) {
      if (entry.enabled === false) continue;
      if (typeof entry.name !== 'string' || typeof entry.path !== 'string') throw new Error('a plugin has no name or no path');
      found.push(...(await skillsIn(join(entry.path, 'skills'), entry.name)));
    }
    return found;
  });
  return [...own, ...manifest, ...plugins];
}

/** The list read from folders, which is approximate: a place the harness reads may not be one of them. */
async function listFromFolders(deps: SkillsDeps, harness: HarnessName, configDir: string | undefined): Promise<ListedSkill[]> {
  const found = harness === 'claude' ? await claudeFolders(deps, configDir) : harness === 'codex' ? await codexFolders(deps, configDir) : await agyFolders(deps);
  return [...new Map(found.map((skill) => [skill.name, skill])).values()];
}

/** The list the harness gives, or null when it is not asked (Antigravity is not yet), does not answer in time or answers what cannot be read. */
async function listFromHarness(deps: SkillsDeps, harness: HarnessName, configDir: string | undefined): Promise<ListedSkill[] | null> {
  if (harness === 'agy') return null;
  const ask = harness === 'claude' ? deps.claudeCommands : deps.codexSkills;
  const read = harness === 'claude' ? claudeSkillsOf : codexSkillsOf;
  const controller = new AbortController();
  let timer: NodeJS.Timeout | undefined;
  try {
    const timeout = new Promise<never>((_, reject) => {
      timer = setTimeout(() => reject(new Error(`no answer in ${deps.timeoutMs} ms`)), deps.timeoutMs);
    });
    return read(await Promise.race([ask(configDir, deps.folder, controller.signal), timeout]));
  } catch (error) {
    controller.abort();
    log.warn(`${harnessLabel[harness]} did not list its skills; they are read from folders`, { account: configDir ?? '', error: error instanceof Error ? error.message : String(error) });
    return null;
  } finally {
    clearTimeout(timer);
  }
}

/** The lists of the three harnesses, asked once a minute at most for each harness, account and folder. */
export function createSkills(deps: SkillsDeps = realDeps()): Skills {
  const kept = new Map<string, { at: number; list: Promise<SkillList> }>();
  const list: Skills['list'] = (harness, configDir, { fresh = false } = {}) => {
    const key = JSON.stringify([harness, configDir ?? null, deps.folder]);
    const now = deps.now();
    const old = kept.get(key);
    if (!fresh && old && now - old.at < cacheMs) return old.list;
    const read = (async (): Promise<SkillList> => {
      const given = await listFromHarness(deps, harness, configDir);
      if (given) return { skills: given, approximate: false, at: now };
      return { skills: await listFromFolders(deps, harness, configDir), approximate: true, at: now };
    })();
    kept.set(key, { at: now, list: read });
    return read;
  };
  return {
    list,
    has: async (harness, configDir, name) => {
      const { skills, approximate } = await list(harness, configDir);
      const { plugin, skill } = splitName(name);
      const held = skills.some((listed) => (plugin === undefined ? splitName(listed.name).skill === skill : listed.name === name));
      return held ? 'present' : approximate ? 'cannot-tell' : 'absent';
    },
  };
}

/** The reader of Claude Code's `commands`, over the SDK's `query` and the user's own `claude` binary (both replaceable by a test). It starts Claude Code with a prompt that never yields, so no turn and no model call, with the account's `CLAUDE_CONFIG_DIR`, hooks off and `--strict-mcp-config` so neither a `SessionStart` hook nor an MCP server of the account or the folder runs. */
export function claudeCommandsOver(query: typeof sdkQuery, binary: () => string): SkillsDeps['claudeCommands'] {
  return async (configDir, folder, signal) => {
    const abortController = new AbortController();
    signal.addEventListener('abort', () => abortController.abort(), { once: true });
    async function* neverYields(): AsyncGenerator<never> {
      await new Promise<never>(() => {});
    }
    const started = query({
      prompt: neverYields(),
      options: {
        cwd: existsSync(folder) ? folder : undefined,
        env: configDir ? { ...process.env, [configDirVariable.claude]: configDir } : process.env,
        pathToClaudeCodeExecutable: binary(),
        settings: { disableAllHooks: true },
        strictMcpConfig: true,
        abortController,
      },
    });
    try {
      return (await started.initializationResult()).commands;
    } finally {
      started.close();
    }
  };
}

/** The reader of Codex's `skills/list`, over the user's own `codex` binary: `app-server` started as the account (`CODEX_HOME`) from the folder, sent `initialize` and `skills/list` and nothing else. It opens no thread, so no turn runs and no hook of the account does (docs/research/skill-listing-hooks-and-antigravity.md). The process is stopped when it has answered, fails or is told to give up. */
export function codexSkillsOver(binary: () => string): SkillsDeps['codexSkills'] {
  return (configDir, folder, signal) =>
    new Promise((resolve, reject) => {
      const env = configDir ? { ...process.env, [configDirVariable.codex]: configDir } : process.env;
      const child = spawn(binary(), ['app-server'], { cwd: existsSync(folder) ? folder : undefined, env, stdio: ['pipe', 'pipe', 'ignore'] });
      const lines = createInterface({ input: child.stdout });
      const done = (error: Error | undefined, result?: unknown) => {
        signal.removeEventListener('abort', onAbort);
        lines.close();
        child.kill();
        if (error) reject(error);
        else resolve(result);
      };
      const onAbort = () => done(new Error('given up'));
      const send = (message: object) => child.stdin.write(`${JSON.stringify(message)}\n`);
      signal.addEventListener('abort', onAbort, { once: true });
      child.on('error', (error) => done(error));
      child.on('exit', (code) => done(new Error(`codex app-server exited with ${code} before it answered`)));
      child.stdin.on('error', (error) => done(error));
      lines.on('line', (line) => {
        let message: { id?: unknown; result?: unknown; error?: { message?: string } };
        try {
          message = JSON.parse(line);
        } catch {
          return; // not a message of the protocol
        }
        if (message.id === 1 && message.error) return done(new Error(`initialize failed: ${message.error.message}`));
        if (message.id === 1) {
          send({ method: 'initialized' });
          send({ id: 2, method: 'skills/list', params: { cwds: [folder] } });
        }
        if (message.id === 2) done(message.error ? new Error(`skills/list failed: ${message.error.message}`) : undefined, message.result);
      });
      send({ id: 1, method: 'initialize', params: { clientInfo: { name: 'carrier', title: 'Carrier', version: '0.0.0' } } });
    });
}

const realDeps = (): SkillsDeps => ({
  home: homedir(),
  folder: carrierHome(),
  now: Date.now,
  timeoutMs: 20_000,
  claudeCommands: claudeCommandsOver(sdkQuery, () => resolveBinary('claude')),
  codexSkills: codexSkillsOver(() => resolveBinary('codex')),
  codexSystemSkills: '/etc/codex/skills',
  agyPluginList: (folder) =>
    new Promise((resolve, reject) => {
      const cwd = existsSync(folder) ? folder : undefined;
      execFile('agy', ['plugin', 'list', '--json'], { cwd, timeout: 20_000, maxBuffer: 10 * 1024 * 1024 }, (error, stdout) => (error ? reject(error) : resolve(stdout)));
    }),
  pluginList: (configDir, folder) =>
    new Promise((resolve, reject) => {
      const env = configDir ? { ...process.env, [configDirVariable.claude]: configDir } : process.env;
      const cwd = existsSync(folder) ? folder : undefined;
      execFile('claude', ['plugin', 'list', '--json'], { env, cwd, timeout: 20_000, maxBuffer: 10 * 1024 * 1024 }, (error, stdout) => (error ? reject(error) : resolve(stdout)));
    }),
});
