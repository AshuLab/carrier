import { mkdtempSync, readdirSync, readFileSync, rmSync, writeFileSync } from 'node:fs';
import { tmpdir } from 'node:os';
import { join } from 'node:path';
import { fileURLToPath } from 'node:url';
import { afterEach, beforeEach, describe, expect, test, vi } from 'vitest';
import { antigravityModel, defaultChoice } from '../harnesses/starting-model.ts';
import { engineCreateRequest, type EngineCreateSource } from './engine-create.ts';
import { ConfigRefused } from './engine-edit.ts';
import { loadConfigFile } from '../terminal/cli/config-file.ts';
import { engineConfigPathOf, providersPathOf } from './places.ts';
import { addProjects } from './testing.ts';

let folder: string;
beforeEach(() => {
  folder = mkdtempSync(join(tmpdir(), 'ec-'));
  addProjects(folder, ['acme/web', 'acme/api']);
  // the bots a role may sign as: the Agent Forge registry (one of them named like the person's own profile, which is refused)
  writeFileSync(join(folder, 'agents.json'), JSON.stringify({ agents: [{ name: 'nova' }, { name: 'artanis-agent' }, { name: 'gh' }] }));
  vi.stubEnv('AGENT_FORGE_CONFIG', join(folder, 'agents.json'));
});
afterEach(() => {
  vi.unstubAllEnvs();
  rmSync(folder, { recursive: true, force: true });
});

const source = (over: Partial<EngineCreateSource> = {}): EngineCreateSource => ({
  codexModel: () => undefined,
  codexModels: () => [{ value: 'gpt-5-codex' }],
  agyModels: () => [],
  localModels: async () => ['qwen3-coder', 'other'],
  ...over,
});
const accountsFile = (providers: Record<string, unknown>) => writeFileSync(providersPathOf(folder), JSON.stringify({ providers }));
const gh = { kind: 'gh' } as const;
const forge = (agent: string) => ({ kind: 'forge', agent }) as const;
const refusal = async (run: Promise<unknown>) => {
  try {
    await run;
  } catch (error) {
    if (error instanceof ConfigRefused) return [error.code, error.params];
    throw error;
  }
  throw new Error('expected a refusal');
};

type Start = [what: string, providers: Record<string, unknown>, expected: { model: string; effort?: string } | undefined, over?: Partial<EngineCreateSource>];
describe('the starting model of each account', () => {
  test.each<Start>([
    ['a Claude account', { claude: { harness: 'claude' } }, { model: 'sonnet', effort: 'high' }],
    ['a Codex account with a model of its own config', { codex: { harness: 'codex' } }, { model: 'from-config', effort: 'high' }, { codexModel: () => 'from-config' }],
    ['a Codex account with only the models it lists', { codex: { harness: 'codex' } }, { model: 'gpt-5-codex', effort: 'high' }],
    ['a Codex account with no model to start from', { codex: { harness: 'codex' } }, undefined, { codexModels: () => [] }],
    ['an Antigravity account whose list has the model Carrier names', { agy: { harness: 'agy' } }, { model: antigravityModel }, { agyModels: () => [{ value: 'a' }, { value: antigravityModel }] }],
    ['an Antigravity account whose list does not', { agy: { harness: 'agy' } }, { model: 'a' }, { agyModels: () => [{ value: 'a' }] }],
    ['an Antigravity account that lists nothing', { agy: { harness: 'agy' } }, { model: antigravityModel }],
    ['a local account: the first model its server has', { local: { harness: 'claude', provider: 'ollama' } }, { model: 'qwen3-coder', effort: 'high' }],
    ['a local account whose server is not running', { local: { harness: 'claude', provider: 'ollama' } }, undefined, { localModels: async () => [] }],
  ])('%s', async (_what, providers, expected, over) => {
    accountsFile(providers);
    const name = Object.keys(providers)[0]!;
    const input = { author: { identity: gh, provider: name }, reviewer: { identity: { kind: 'forge' as const, agent: 'nova' }, provider: name }, repos: ['acme/web'] };
    if (expected === undefined) {
      expect(await refusal(engineCreateRequest(input, folder, source(over)))).toEqual(['config.problem', { path: 'agents.author.model', problem: 'empty' }]);
      expect(readdirSync(folder).sort()).toEqual(['agents.json', 'projects', 'projects.json', 'providers.json']);
      return;
    }
    const { saved, engine } = await engineCreateRequest(input, folder, source(over));
    expect(engine).toBe('notRunning');
    expect(saved.agents.author).toEqual({ profile: 'gh', provider: name, ...expected });
    expect(saved.agents.reviewer).toEqual({ profile: 'nova', provider: name, ...expected });
    expect(loadConfigFile(engineConfigPathOf(folder), folder).agents.author.model).toBe(expected.model); // the engine loads what was written
  });
});

describe('the file it makes', () => {
  test('the Orchestrator signs as the Author, and there is no extra reviewer, failover, skill or persona', async () => {
    const lead = { identity: { kind: 'forge' as const, agent: 'artanis-agent' }, provider: 'codex' };
    const { saved } = await engineCreateRequest({ author: { identity: { kind: 'forge', agent: 'nova' }, provider: 'claude' }, reviewer: { identity: gh, provider: 'codex' }, leadReviewer: lead, repos: ['acme/web', 'acme/api'] }, folder, source());
    expect(saved.orchestratorProfile).toBe('nova');
    expect(saved.repos).toEqual([{ name: 'acme/web' }, { name: 'acme/api' }]);
    expect(Object.keys(saved.agents).sort()).toEqual(['author', 'leadReviewer', 'reviewer']);
    expect(Object.keys(saved)).not.toContain('failover');
    expect(JSON.parse(readFileSync(engineConfigPathOf(folder), 'utf8'))).toEqual(saved);
  });

  test('no repo is fine: Fleet watches nothing yet', async () => {
    const { saved } = await engineCreateRequest({ author: { identity: gh, provider: 'claude' }, reviewer: { identity: gh, provider: 'codex' }, repos: [] }, folder, source());
    expect(saved.repos).toEqual([]);
  });

  test('a second request is refused and the first file stays byte for byte as it was', async () => {
    const input = { author: { identity: gh, provider: 'claude' }, reviewer: { identity: gh, provider: 'codex' }, repos: ['acme/web'] };
    await engineCreateRequest(input, folder, source());
    const first = readFileSync(engineConfigPathOf(folder), 'utf8');
    expect(await refusal(engineCreateRequest({ ...input, repos: ['acme/api'] }, folder, source()))).toEqual(['config.problem', { path: '(file)', problem: 'alreadySetUp' }]);
    expect(readFileSync(engineConfigPathOf(folder), 'utf8')).toBe(first);
    expect(readdirSync(folder).filter((name) => name.endsWith('.tmp'))).toEqual([]);
  });

  test.each([
    ['a repo that is not a project', { repos: ['no/project'] }, 'repos[0]', 'notAProject'],
    ['a repo that is not owner/name', { repos: ['nope'] }, 'repos[0]', 'notARepo'],
    ['a repo twice', { repos: ['acme/web', 'ACME/web'] }, 'repos[1]', 'alreadyWatched'],
    ['an Author account that is not there', { author: { identity: gh, provider: 'ghost' } }, 'agents.author.provider', 'invalid'],
    ['a Reviewer account that is not there', { reviewer: { identity: gh, provider: 'constructor' } }, 'agents.reviewer.provider', 'invalid'],
    ['a lead reviewer account that is not there', { leadReviewer: { identity: gh, provider: 'ghost' } }, 'agents.leadReviewer.provider', 'invalid'],
    ['an Author bot the registry does not list', { author: { identity: forge('ghost'), provider: 'claude' } }, 'agents.author.profile', 'botNotListed'],
    ['a Reviewer bot the registry does not list', { reviewer: { identity: forge('ghost'), provider: 'codex' } }, 'agents.reviewer.profile', 'botNotListed'],
    ['a lead reviewer bot the registry does not list', { leadReviewer: { identity: forge('ghost'), provider: 'claude' } }, 'agents.leadReviewer.profile', 'botNotListed'],
    // `gh` is what the person's own login is called: a bot of that name would make the Reviewer, signed as the login, sign as the Author's bot
    ['an Author bot named gh, with the Reviewer signing as the login', { author: { identity: forge('gh'), provider: 'claude' } }, 'agents.author.profile', 'invalid'],
    ['a lead reviewer bot named gh', { leadReviewer: { identity: forge('gh'), provider: 'claude' } }, 'agents.leadReviewer.profile', 'invalid'],
  ])('%s is refused with its key path and kind, and nothing is written', async (_what, over, path, kind) => {
    const input = { author: { identity: gh, provider: 'claude' }, reviewer: { identity: gh, provider: 'codex' }, repos: ['acme/web'], ...over };
    expect(await refusal(engineCreateRequest(input, folder, source()))).toEqual(['config.problem', { path, problem: kind }]);
    expect(readdirSync(folder).sort()).toEqual(['agents.json', 'projects', 'projects.json']);
  });

  test('a providers.json that does not match is refused as such', async () => {
    writeFileSync(providersPathOf(folder), '{"providers":{"x":{"harness":"nope"}}}');
    const input = { author: { identity: gh, provider: 'x' }, reviewer: { identity: gh, provider: 'x' }, repos: [] };
    expect(await refusal(engineCreateRequest(input, folder, source()))).toEqual(['config.problem', { path: '(providers.json)', problem: 'invalid' }]);
  });
});

// The choices Fleet's setup offers first (the Author the first account and the first profile, the Reviewer another of each when there is one, the lead one that is not the Reviewer's) are written
// here by hand, checked against `defaultChoice`, and written to the fixture the app asserts its own against. The profiles are the registry's bots in its order and then the login (`gh`), as `carrier init` lists them.
// `login` is what `gh` says; it does not change a default, the own login is offered whether or not it is known.
type Case = { name: string; accounts: { name: string; harness: string; provider?: string }[]; bots: string[]; login: string | null; expect: { authorProvider: string; reviewerProvider: string; leadProvider: string; authorIdentity: string; reviewerIdentity: string; leadIdentity: string } };
const claude = { name: 'claude', harness: 'claude' };
const codex = { name: 'codex', harness: 'codex' };
const agy = { name: 'agy', harness: 'agy' };
const cases: Case[] = [
  { name: 'one account and no bot: everything is shared', accounts: [claude], bots: [], login: 'diego', expect: { authorProvider: 'claude', reviewerProvider: 'claude', leadProvider: 'claude', authorIdentity: 'gh', reviewerIdentity: 'gh', leadIdentity: 'gh' } },
  { name: 'two accounts and no bot: the Reviewer is on the other account', accounts: [claude, codex], bots: [], login: 'diego', expect: { authorProvider: 'claude', reviewerProvider: 'codex', leadProvider: 'claude', authorIdentity: 'gh', reviewerIdentity: 'gh', leadIdentity: 'gh' } },
  { name: 'the order of providers.json decides the Author', accounts: [codex, claude], bots: [], login: null, expect: { authorProvider: 'codex', reviewerProvider: 'claude', leadProvider: 'codex', authorIdentity: 'gh', reviewerIdentity: 'gh', leadIdentity: 'gh' } },
  { name: 'three accounts: the lead is not the Reviewer', accounts: [claude, codex, agy], bots: [], login: 'diego', expect: { authorProvider: 'claude', reviewerProvider: 'codex', leadProvider: 'claude', authorIdentity: 'gh', reviewerIdentity: 'gh', leadIdentity: 'gh' } },
  { name: 'one bot: the Author is the bot and the Reviewer the login', accounts: [claude, codex], bots: ['nova'], login: 'diego', expect: { authorProvider: 'claude', reviewerProvider: 'codex', leadProvider: 'claude', authorIdentity: 'forge:nova', reviewerIdentity: 'gh', leadIdentity: 'forge:nova' } },
  { name: 'two bots: the Author the first, the Reviewer the second', accounts: [claude, codex], bots: ['artanis-agent', 'nova'], login: 'diego', expect: { authorProvider: 'claude', reviewerProvider: 'codex', leadProvider: 'claude', authorIdentity: 'forge:artanis-agent', reviewerIdentity: 'forge:nova', leadIdentity: 'forge:artanis-agent' } },
  { name: 'a local account counts as an account', accounts: [claude, { name: 'ollama-claude', harness: 'claude', provider: 'ollama' }], bots: [], login: 'diego', expect: { authorProvider: 'claude', reviewerProvider: 'ollama-claude', leadProvider: 'claude', authorIdentity: 'gh', reviewerIdentity: 'gh', leadIdentity: 'gh' } },
  { name: 'one account and two bots, no login known', accounts: [codex], bots: ['a', 'b'], login: null, expect: { authorProvider: 'codex', reviewerProvider: 'codex', leadProvider: 'codex', authorIdentity: 'forge:a', reviewerIdentity: 'forge:b', leadIdentity: 'forge:a' } },
];
const fixture = fileURLToPath(new URL('../../macos/Tests/Fixtures/fleet-defaults.json', import.meta.url));

test('the choices offered first follow the rule of carrier init, and are the table in fleet-defaults.json that the app asserts', () => {
  for (const { name, accounts, bots, expect: want } of cases) {
    const providers = accounts.map((account) => account.name);
    const profiles = [...bots.map((bot) => `forge:${bot}`), 'gh'];
    const [authorProvider, authorIdentity] = [defaultChoice(providers), defaultChoice(profiles)];
    const [reviewerProvider, reviewerIdentity] = [defaultChoice(providers, authorProvider), defaultChoice(profiles, authorIdentity)];
    const [leadProvider, leadIdentity] = [defaultChoice(providers, reviewerProvider), defaultChoice(profiles, reviewerIdentity)];
    expect({ authorProvider, reviewerProvider, leadProvider, authorIdentity, reviewerIdentity, leadIdentity }, name).toEqual(want);
  }
  const json = `${JSON.stringify(cases, null, 2)}\n`;
  if (process.env.UPDATE_FIXTURES === '1') writeFileSync(fixture, json);
  expect(json).toBe(readFileSync(fixture, 'utf8'));
});
