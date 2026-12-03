import { execFile, spawnSync } from 'node:child_process';
import { existsSync, readdirSync, readFileSync, statSync } from 'node:fs';
import { homedir } from 'node:os';
import { join } from 'node:path';
import { promisify } from 'node:util';
import { saveEngineConfig } from '../../config/engine-edit.ts';
import { enginePlacesOf } from '../../config/places.ts';
import { saveAccounts } from '../../config/providers-edit.ts';
import type { Config } from '../../config/schema.ts';
import { repoNamePattern } from '../../config/schema.ts';
import { defaults } from '../../config/load.ts';
import { realMachine, type Machine } from '../../doctor/detect.ts';
import { cliLoggedIn, runDoctor } from '../../doctor/doctor.ts';
import { listAvailableRepos } from '../../integrations/available-repos.ts';
import { aliasedRepo, projectClone } from '../../config/project-origin.ts';
import { forgeCwd } from '../../integrations/forge-cwd.ts';
import { GhGitHub } from '../../integrations/github.ts';
import { hasLabel } from '../../orchestration/github.ts';
import type { Option } from '../prompts/types.ts';
import { readForgeAgents, type ForgeAgent } from './forge-registry.ts';

const execFileAsync = promisify(execFile);

/** A value or a promise of it: tests answer at once, the real machine takes its time. */
type Maybe<T> = T | Promise<T>;

/** Everything that touches the machine, replaceable for tests. */
export interface InitDeps {
  which: (command: string) => boolean;
  forgeAgents: () => ForgeAgent[];
  ghLogin: () => Maybe<string | undefined>;
  /** `owner/name` of the repos the gh login can push to on that page (1 is the first), most recently pushed first, and whether GitHub has more pages. Throws when it cannot list. */
  listRepos: (page: number) => Maybe<{ names: string[]; hasMore: boolean }>;
  originRepo: () => string | undefined;
  codexModel: () => string | undefined;
  /** The models Codex itself lists as available (its local cache); empty when it has none. */
  codexModels: () => Option<string>[];
  /** The models `agy models` lists; empty when it cannot. */
  agyModels: () => Maybe<Option<string>[]>;
  /** What the detector asks of the Mac: the agent CLIs, their logins and the local model servers. */
  machine: Machine;
  /** The config folders of that harness found in the home folder (`~/.claude`, `~/.claude-*`, `~/.codex`), absolute. */
  configFolders: (harness: 'claude' | 'codex') => string[];
  /** Whether that harness is logged in with that config folder (the environment when none); throws when its CLI cannot run. */
  loggedIn: typeof cliLoggedIn;
  exists: (path: string) => boolean;
  /** Writes the accounts to `providers.json` in the Carrier folder and the engine's config to `file` (`engine.json`, or what `--out` names), both through the config writing code, which checks each first; throws the refusal's words. */
  writeConfig: (config: { engine: Record<string, unknown>; file: string; providers: Record<string, unknown>; folder: string }) => void;
  doctor: typeof runDoctor;
  /** The user's config at `path`, parsed; throws when unreadable. */
  readConfig: (path: string) => unknown;
  /** Runs `agent-forge add` on the terminal; true when it ended well. */
  forgeAdd: () => boolean;
  /** Epics labeled ready now, per repo; undefined for a repo that cannot be read. */
  readyEpics: (config: Config, folder: string) => Promise<Record<string, number | undefined>>;
}


export const realDeps: InitDeps = {
  which: (command) => spawnSync('which', [command], { stdio: 'ignore' }).status === 0,
  forgeAgents: () => readForgeAgents(),
  // The slow ones below are asynchronous: a synchronous call would freeze the spinner that tells the person it is working.
  ghLogin: async () => {
    try {
      const { stdout } = await execFileAsync('gh', ['api', 'user', '--jq', '.login'], { encoding: 'utf8', timeout: defaults.limits.githubCallTimeoutSeconds * 1000 });
      return stdout.trim() || undefined;
    } catch {
      return undefined; // not logged in or no gh: the doctor reports it, here it only means no hint
    }
  },
  listRepos: async (page) => {
    // no config yet at init: the default bounds the call
    const { repos, hasMore } = await listAvailableRepos(page, defaults.limits.githubCallTimeoutSeconds * 1000);
    return { names: repos.map((repo) => repo.name), hasMore };
  },
  originRepo: () => {
    const url = spawnSync('git', ['remote', 'get-url', 'origin'], { encoding: 'utf8' }).stdout.trim();
    const repo = /github\.com[:/]([\w.-]+\/[\w.-]+?)(?:\.git)?$/.exec(url)?.[1] ?? aliasedRepo(url) ?? undefined; // an ssh alias of GitHub counts, as for a project
    return repo !== undefined && repoNamePattern.test(repo) ? repo : undefined;
  },
  codexModel: () => {
    try {
      return /^model\s*=\s*"([^"]+)"/m.exec(readFileSync(join(process.env.CODEX_HOME ?? join(homedir(), '.codex'), 'config.toml'), 'utf8'))?.[1];
    } catch {
      return undefined;
    }
  },
  codexModels: () => {
    try {
      const cache = JSON.parse(readFileSync(join(process.env.CODEX_HOME ?? join(homedir(), '.codex'), 'models_cache.json'), 'utf8')) as { models?: { slug?: string; description?: string; visibility?: string }[] };
      return (cache.models ?? []).flatMap((m) => (m.visibility === 'list' && m.slug ? [{ value: m.slug, label: m.slug, hint: m.description }] : []));
    } catch {
      return []; // no cache yet: the model is typed
    }
  },
  agyModels: async () => {
    try {
      // "Fetching available models..." then `id<TAB>label` per line.
      const { stdout: out } = await execFileAsync('agy', ['models'], { encoding: 'utf8', timeout: 20_000 });
      return out.split('\n').flatMap((line) => {
        const [id, label] = line.split('\t');
        return id && label ? [{ value: id, label: id, hint: label }] : [];
      });
    } catch {
      return []; // not installed, not logged in or offline: the model is typed
    }
  },
  machine: realMachine,
  configFolders: (harness) => {
    const home = homedir();
    const isFolder = (path: string) => {
      try {
        return statSync(path).isDirectory();
      } catch {
        return false; // a dangling link
      }
    };
    return readdirSync(home)
      .filter((name) => (harness === 'claude' ? name === '.claude' || name.startsWith('.claude-') : name === '.codex') && isFolder(join(home, name)))
      .sort()
      .map((name) => join(home, name));
  },
  loggedIn: cliLoggedIn,
  exists: existsSync,
  // the accounts first: the engine's file is checked against the ones on disk
  writeConfig: ({ engine, file, providers, folder }) => {
    saveAccounts(providers, folder);
    saveEngineConfig(engine, file, folder);
  },
  doctor: runDoctor,
  readConfig: (path) => JSON.parse(readFileSync(path, 'utf8')),
  forgeAdd: () => spawnSync('agent-forge', ['add'], { stdio: 'inherit' }).status === 0,
  readyEpics: async (config, folder) => {
    const github = new GhGitHub({ profile: () => config.profiles[config.orchestratorProfile]!, cwd: forgeCwd(enginePlacesOf(folder), projectClone(folder)), timeoutMs: () => config.limits.githubCallTimeoutSeconds * 1000 });
    return Object.fromEntries(await Promise.all(config.repos.map(async (repo) => [repo.name, await github.listOpenEpics(repo.name, config.labels.epic).then((epics) => epics.filter(({ labels }) => hasLabel(labels, config.labels.ready)).length, () => undefined)] as const)));
  },
};
