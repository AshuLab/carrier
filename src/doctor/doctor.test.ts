import { chmodSync, mkdtempSync, rmSync, writeFileSync } from 'node:fs';
import { tmpdir } from 'node:os';
import { join } from 'node:path';
import { EventEmitter } from 'node:events';
import { PassThrough } from 'node:stream';
import { afterEach, expect, test, vi } from 'vitest';
import { loadWithProviders } from '../config/testing.ts';
import type { Config } from '../config/schema.ts';
import { doctorCommand } from '../terminal/cli/commands/doctor.ts';
import { agyLogin, cliLoggedIn, runDoctor, type Check, type DoctorDeps } from './doctor.ts';
import { defaultLabels } from '../orchestration/github.ts';
import { FakeSkills } from '../harnesses/fake-skills.ts';

const folder = '/tmp/carrier-doctor';
const doctor = (cfg: Config, ...rest: Parameters<typeof runDoctor> extends [unknown, unknown, ...infer Rest] ? Rest : never) => runDoctor(cfg, folder, ...rest);

const base = {
  repos: [{ name: 'AshuLab/carrier' }],
  profiles: { a: { kind: 'forge', agent: 'artanis-agent' }, b: { kind: 'forge', agent: 'tassadar-agent' } },
  orchestratorProfile: 'a',
  providers: { claude: { harness: 'claude' }, codex: { harness: 'codex' } },
  agents: {
    author: { profile: 'a', provider: 'claude', model: 'm' },
    reviewer: { profile: 'b', provider: 'codex', model: 'm' },
  },
};

const config = (overrides: Record<string, unknown> = {}): Config => {
  const result = loadWithProviders({ ...base, ...overrides });
  if (!result.ok) throw new Error(JSON.stringify(result.errors));
  return result.config;
};

// A stand-in for the agy process: prints what it is told and ends only when `end` says so.
function fakeAgy({ stdout = '', stderr = '', end = false }: { stdout?: string; stderr?: string; end?: boolean }) {
  const process = Object.assign(new EventEmitter(), { stdout: new PassThrough(), stderr: new PassThrough(), kill: vi.fn(() => { process.emit('close'); }) });
  setImmediate(() => {
    if (stdout) process.stdout.write(stdout);
    if (stderr) process.stderr.write(stderr);
    if (end) process.emit('close');
  });
  return process;
}

const deps = (overrides: Partial<DoctorDeps> = {}): DoctorDeps => ({
  which: () => true,
  mint: async () => 'secret-token',
  listLabels: async () => ['solve:epic', 'solve:epic:ready'],
  localModels: async () => [],
  loggedIn: async () => true,
  commandRuns: async () => true,
  startAgy: () => fakeAgy({ stdout: '{"status":"SUCCESS"}', end: true }),
  skills: new FakeSkills(),
  projects: () => ({ ok: true, has: () => true, clone: (repo) => `/projects/${repo}` }),
  ...overrides,
});

const failed = (checks: Check[]) => checks.filter((check) => check.status === 'fail');

test('everything in place: all checks pass and no token reaches the report', async () => {
  const checks = await doctor(config(), deps());
  expect(failed(checks)).toEqual([]);
  expect(checks.map((c) => c.name)).toEqual([
    'AshuLab/carrier is a project',
    'git installed',
    'gh installed',
    'claude installed',
    'codex installed',
    'agent-forge installed',
    'claude provider claude is logged in',
    'codex provider codex is logged in',
    'forge agent artanis-agent can mint a token for AshuLab/carrier',
    'forge agent tassadar-agent can mint a token for AshuLab/carrier',
    'forge agent artanis-agent can read AshuLab/carrier',
    'AshuLab/carrier has the Solve labels',
    'AshuLab/carrier author can use the skill ship',
    'AshuLab/carrier author can use the skill code-resolve',
    'AshuLab/carrier reviewer can use the skill code-review',
    'AshuLab/carrier reviewer can use the skill code-post',
  ]);
  expect(JSON.stringify(checks)).not.toContain('secret-token');
});

test('a repo with no project fails with the reason that says to add it as a project, and a repo with one passes', async () => {
  const checks = await doctor(config({ repos: [{ name: 'AshuLab/one' }, { name: 'AshuLab/two' }] }), deps({ projects: () => ({ ok: true, has: (repo) => repo === 'AshuLab/one', clone: (repo) => (repo === 'AshuLab/one' ? '/projects/AshuLab/one' : undefined) }) }));
  expect(checks.filter((c) => c.name.endsWith(' is a project'))).toEqual([
    { name: 'AshuLab/one is a project', status: 'ok' },
    {
      name: 'AshuLab/two is a project',
      status: 'fail',
      detail: 'AshuLab/two is not a project: add it as a project, then turn on its Carrier switch',
      detailCode: 'doctor.notAProject',
      detailParams: { repo: 'AshuLab/two' },
      fix: 'add AshuLab/two as a project (Settings > Projects, or open its folder in a session), then turn on its Carrier switch',
      fixCode: 'doctor.fix.addProject',
      fixParams: { repo: 'AshuLab/two' },
    },
  ]);
});

test('a projects.json that cannot be read fails once, with its reason', async () => {
  const checks = await doctor(config(), deps({ projects: () => ({ ok: false, error: '(file): is not valid JSON' }) }));
  expect(failed(checks)).toMatchObject([{ name: 'projects.json is readable', detail: '(file): is not valid JSON', detailCode: 'doctor.projectsUnreadable' }]);
});

test('a Carrier folder whose socket path does not fit is a warning with a shorter folder as the remedy', async () => {
  const root = `/tmp/${'é'.repeat(40)}`; // 45 characters, 85 bytes: 111 with /engine/state/control.sock
  const checks = await runDoctor(config(), root, deps());
  expect(failed(checks)).toEqual([]);
  expect(checks.filter((check) => check.status === 'warn')).toMatchObject([
    { name: 'control socket path fits', detail: expect.stringContaining(`${root}/engine/state/control.sock is 111 bytes`), fix: expect.stringContaining('shorter') },
  ]);
});

test('a Carrier folder whose socket path fits, up to 103 bytes, reports nothing about it', async () => {
  const root = `/tmp/${'r'.repeat(103 - '/engine/state/control.sock'.length - 5)}`;
  const checks = await runDoctor(config(), root, deps());
  expect(checks.map((check) => check.name)).not.toContain('control socket path fits');
});

test('a missing harness CLI fails once, by name', async () => {
  const checks = await doctor(config(), deps({ which: (command) => command !== 'claude' }));
  expect(failed(checks)).toMatchObject([{ name: 'claude installed', status: 'fail', detail: 'not found on PATH' }]);
});

test('only the harnesses in use are required', async () => {
  const which = vi.fn(() => true);
  await doctor(config({ agents: { author: { profile: 'a', provider: 'claude', model: 'm' }, reviewer: { profile: 'b', provider: 'claude', model: 'm' } } }), deps({ which }));
  expect(which).not.toHaveBeenCalledWith('codex');
});

test('without agent-forge the forge profiles are not minted or read, only reported once', async () => {
  const mint = vi.fn(async () => 't');
  const listLabels = vi.fn(async () => []);
  const checks = await doctor(config(), deps({ which: (command) => command !== 'agent-forge', mint, listLabels }));
  expect(failed(checks).map((c) => c.name)).toEqual(['agent-forge installed']);
  expect(mint).not.toHaveBeenCalled();
  expect(listLabels).not.toHaveBeenCalled();
});

test('without gh nothing that needs it runs', async () => {
  const mint = vi.fn(async () => 't');
  const checks = await doctor(config(), deps({ which: (command) => command !== 'gh', mint }));
  expect(failed(checks).map((c) => c.name)).toEqual(['gh installed']);
  expect(mint).not.toHaveBeenCalled();
});

const sharedGh = { profiles: { a: { kind: 'gh' }, b: { kind: 'gh' } } };
const noForge = (command: string) => command !== 'agent-forge';
const noIdentityCheck = (checks: Check[]) => expect(checks.map((c) => c.name).filter((name) => name.includes('different identities'))).toEqual([]);

test.each([
  ['two names for the same bot', { profiles: { a: { kind: 'forge', agent: 'bot' }, b: { kind: 'forge', agent: 'bot' } } }, undefined],
  ['two names for the person\'s own login', sharedGh, noForge],
  [
    'the lead reviewer on the author\'s account',
    {
      profiles: { a: { kind: 'gh' }, b: { kind: 'forge', agent: 'rev' }, c: { kind: 'gh' } },
      agents: { author: { profile: 'a', provider: 'claude', model: 'm' }, reviewer: { profile: 'b', provider: 'codex', model: 'm' }, leadReviewer: { profile: 'c', provider: 'claude', model: 'm' } },
    },
    undefined,
  ],
  [
    'a repo override that makes the roles one account',
    {
      profiles: { a: { kind: 'forge', agent: 'artanis-agent' }, b: { kind: 'forge', agent: 'tassadar-agent' }, c: { kind: 'forge', agent: 'artanis-agent' } },
      repos: [{ name: 'AshuLab/one' }, { name: 'AshuLab/two', agents: { reviewer: { profile: 'c' } } }],
    },
    undefined,
  ],
])('%s fails nothing and the doctor says nothing about it', async (_, overrides, which) => {
  const checks = await doctor(config(overrides), deps(which ? { which } : {}));
  expect(failed(checks)).toEqual([]);
  noIdentityCheck(checks);
});

test('a shared login that cannot get a token or read a repo still fails', async () => {
  const noToken = await doctor(config(sharedGh), deps({ which: noForge, mint: async () => { throw new Error('no login'); } }));
  expect(failed(noToken).map((c) => c.name)).toEqual(['your gh login can mint a token for AshuLab/carrier']);
  const noRead = await doctor(config(sharedGh), deps({ which: noForge, listLabels: async () => { throw new Error('404'); } }));
  expect(failed(noRead).map((c) => c.name)).toEqual(['your gh login can read AshuLab/carrier']);
});

test('a token that cannot be minted fails for that repo only', async () => {
  const mint = async (profile: { kind: string; agent?: string }, repo: string) => {
    if (repo === 'AshuLab/two' && profile.agent === 'tassadar-agent') throw new Error('Agent not found: tassadar-agent');
    return 't';
  };
  const checks = await doctor(config({ repos: [{ name: 'AshuLab/one' }, { name: 'AshuLab/two' }] }), deps({ mint }));
  expect(failed(checks)).toMatchObject([{ name: 'forge agent tassadar-agent can mint a token for AshuLab/two', status: 'fail', detail: 'Agent not found: tassadar-agent' }]);
});

test('a repo GitHub answers 404 for fails with the error', async () => {
  const listLabels = async () => {
    throw new Error('GitHub answered HTTP 404: Not Found');
  };
  const checks = await doctor(config(), deps({ listLabels }));
  expect(failed(checks)).toMatchObject([{ name: 'forge agent artanis-agent can read AshuLab/carrier', status: 'fail', detail: 'GitHub answered HTTP 404: Not Found' }]);
});

test('each identity is minted once per repo, however many roles it has', async () => {
  const mint = vi.fn(async (_profile: unknown, _repo: string) => 't');
  await doctor(config({ repos: [{ name: 'AshuLab/one' }, { name: 'AshuLab/two' }] }), deps({ mint }));
  expect(mint.mock.calls.map(([profile, repo]) => `${(profile as { agent: string }).agent}@${repo}`)).toEqual([
    'artanis-agent@AshuLab/one',
    'tassadar-agent@AshuLab/one',
    'artanis-agent@AshuLab/two',
    'tassadar-agent@AshuLab/two',
  ]);
});

test('two profile names for the same bot are one mint check that stands for both', async () => {
  const mint = vi.fn(async () => 't');
  const checks = await doctor(config({ profiles: { a: { kind: 'forge', agent: 'bot' }, b: { kind: 'forge', agent: 'bot' } } }), deps({ mint }));
  expect(mint).toHaveBeenCalledTimes(1);
  expect(checks.filter((c) => c.name.includes('can mint'))).toEqual([
    { name: 'forge agent bot can mint a token for AshuLab/carrier', status: 'ok', repo: 'AshuLab/carrier', profiles: ['a', 'b'] },
  ]);
});

test('the checks about a repo carry it with their profiles, the others carry neither, and never one without the other', async () => {
  const checks = await doctor(config({ repos: [{ name: 'AshuLab/one' }, { name: 'AshuLab/two', agents: { author: { profile: 'b' }, reviewer: { profile: 'a' } } }] }), deps());
  const about = checks.filter((c) => c.repo !== undefined && !c.name.includes(' can use the skill ')).map((c) => [c.name, c.repo, c.profiles]);
  expect(about).toEqual([
    ['forge agent artanis-agent can mint a token for AshuLab/one', 'AshuLab/one', ['a']],
    ['forge agent tassadar-agent can mint a token for AshuLab/one', 'AshuLab/one', ['b']],
    ['forge agent artanis-agent can read AshuLab/one', 'AshuLab/one', ['a']],
    ['AshuLab/one has the Solve labels', 'AshuLab/one', ['a']],
    ['forge agent tassadar-agent can mint a token for AshuLab/two', 'AshuLab/two', ['b']],
    ['forge agent artanis-agent can mint a token for AshuLab/two', 'AshuLab/two', ['a']],
    ['forge agent artanis-agent can read AshuLab/two', 'AshuLab/two', ['a']],
    ['AshuLab/two has the Solve labels', 'AshuLab/two', ['a']],
  ]);
  for (const c of checks) expect('repo' in c).toBe('profiles' in c);
  expect(checks.filter((c) => c.repo === undefined).map((c) => c.name)).not.toContain('author and reviewer are different identities');
});

test('a failing read check carries the orchestrator profile', async () => {
  const checks = await doctor(config(), deps({ listLabels: async () => Promise.reject(new Error('boom')) }));
  expect(failed(checks)).toMatchObject([{ status: 'fail', repo: 'AshuLab/carrier', profiles: ['a'] }]);
});

test.each([
  ['both labels present', ['solve:epic', 'solve:epic:ready', 'bug'], 'ok', undefined],
  ['the ready label missing', ['solve:epic'], 'fail', 'missing solve:epic:ready'],
  ['the epic label missing', ['solve:epic:ready'], 'fail', 'missing solve:epic'],
  ['both missing', ['bug'], 'fail', 'missing solve:epic, solve:epic:ready'],
])('the Solve check with %s', async (_, labels, status, detail) => {
  const listLabels = vi.fn(async () => labels);
  const checks = await doctor(config(), deps({ listLabels }));
  expect(listLabels).toHaveBeenCalledTimes(1);
  const solve = checks.find((c) => c.name === 'AshuLab/carrier has the Solve labels');
  expect(solve).toMatchObject({ status, repo: 'AshuLab/carrier', profiles: ['a'] });
  expect(solve?.detail).toBe(detail);
  expect(solve?.fix).toBe(status === 'ok' ? undefined : 'run solve:setup in the repo, it creates them');
});

test('the Solve check looks for the configured ready label, and its remedy says the person creates it', async () => {
  const present = (await doctor(config({ labels: { ...defaultLabels, ready: 'carrier:go' } }), deps({ listLabels: async () => ['solve:epic', 'carrier:go'] }))).find((c) => c.name === 'AshuLab/carrier has the Solve labels');
  expect(present).toMatchObject({ status: 'ok' });
  const missing = (await doctor(config({ labels: { ...defaultLabels, ready: 'carrier:go' } }), deps({ listLabels: async () => ['solve:epic', 'solve:epic:ready'] }))).find((c) => c.name === 'AshuLab/carrier has the Solve labels');
  expect(missing).toMatchObject({ status: 'fail', detail: 'missing carrier:go' });
  expect(missing?.fix).toContain('create "carrier:go"');
});

test('the Solve check compares label names without case, as GitHub does, and a custom epic label is the person\'s to create', async () => {
  const same = (await doctor(config({ labels: { ...defaultLabels, epic: 'Carrier:Epic', ready: 'CARRIER:GO' } }), deps({ listLabels: async () => ['carrier:epic', 'carrier:go'] }))).find((c) => c.name === 'AshuLab/carrier has the Solve labels');
  expect(same).toMatchObject({ status: 'ok' });
  const missing = (await doctor(config({ labels: { ...defaultLabels, epic: 'carrier:epic' } }), deps({ listLabels: async () => ['solve:epic:ready'] }))).find((c) => c.name === 'AshuLab/carrier has the Solve labels');
  expect(missing).toMatchObject({ status: 'fail', detail: 'missing carrier:epic' });
  expect(missing?.fix).toContain('create "carrier:epic"');
});

test('listLabels is called once per repo', async () => {
  const listLabels = vi.fn(async () => ['solve:epic', 'solve:epic:ready']);
  await doctor(config({ repos: [{ name: 'AshuLab/one' }, { name: 'AshuLab/two' }] }), deps({ listLabels }));
  expect(listLabels).toHaveBeenCalledTimes(2);
});

test('when the read check fails there is no Solve check for that repo', async () => {
  const checks = await doctor(config(), deps({ listLabels: async () => Promise.reject(new Error('boom')) }));
  expect(checks.map((c) => c.name)).not.toContain('AshuLab/carrier has the Solve labels');
});

test('onCheck sees every check as it finishes, in the order of the result', async () => {
  const seen: Check[] = [];
  const checks = await doctor(config(), deps(), (check) => seen.push(check));
  expect(seen).toEqual(checks);
});

const local = (over: Record<string, unknown> = {}) => config({ providers: { ...base.providers, local: { harness: 'codex', provider: 'lmstudio', ...over } }, agents: { ...base.agents, reviewer: { ...base.agents.reviewer, provider: 'local', model: 'google/gemma-4-12b' } } });

test('a local model passes when its server has it', async () => {
  const checks = await doctor(local(), deps({ localModels: async () => ['google/gemma-4-12b'] }));
  expect(failed(checks)).toEqual([]);
  expect(checks.map((c) => c.name)).toContain('LM Studio has google/gemma-4-12b');
});

test('a local model fails with what the server does have, or when the server is down', async () => {
  const missing = failed(await doctor(local(), deps({ localModels: async () => ['other'] })));
  expect(missing).toMatchObject([{ name: 'LM Studio has google/gemma-4-12b', status: 'fail', detail: 'not downloaded there (it has: other)' }]);
  const down = failed(await doctor(local(), deps({ localModels: async () => Promise.reject(new Error('ECONNREFUSED')) })));
  expect(down[0]?.detail).toBe('LM Studio is not answering at http://localhost:1234; start its server');
});

// The remedy of each family of failures; it only names what the check already knew.
const gh = { a: { kind: 'gh' }, b: { kind: 'forge', agent: 'bot' } };
const fixOf = async (cfg: Config, d: Partial<DoctorDeps>) => failed(await doctor(cfg, deps(d)))[0];

test.each([
  ['a missing tool', () => fixOf(config(), { which: (c) => c !== 'gh' }), 'install the GitHub CLI (https://cli.github.com) and run: gh auth login', ['doctor.fix.install', { tool: 'gh' }]],
  ['agent-forge missing', () => fixOf(config(), { which: (c) => c !== 'agent-forge' }), 'install it: pnpm add -g @ashulab/agent-forge (https://github.com/AshuLab/agent-forge)', ['doctor.fix.install', { tool: 'agent-forge' }]],
  ['an unknown Forge agent', () => fixOf(config(), { mint: async () => Promise.reject(new Error('could not mint a token for artanis-agent: Agent not found: artanis-agent')) }), 'agent-forge --list shows your agents; add one with: agent-forge add', ['doctor.fix.agentNotFound', {}]],
  ['no installation', () => fixOf(config(), { mint: async () => Promise.reject(new Error('could not mint a token for artanis-agent: has no installations')) }), 'install the GitHub App of that agent on AshuLab', ['doctor.fix.installApp', { owner: 'AshuLab' }]],
  ['an unreadable key', () => fixOf(config(), { mint: async () => Promise.reject(new Error('could not mint a token for artanis-agent: Private key for x not found or unreadable')) }), 'check privateKeyPath of that agent in your Forge registry', ['doctor.fix.privateKey', {}]],
  ['any other mint error', () => fixOf(config(), { mint: async () => Promise.reject(new Error('boom')) }), 'run: agent-forge token --agent artanis-agent from a clone of the repo to see the full error', ['doctor.fix.mintOther', { agent: 'artanis-agent' }]],
  ['a gh login that cannot mint', () => fixOf(config({ profiles: gh, orchestratorProfile: 'b', agents: { author: { profile: 'a', provider: 'claude', model: 'm' }, reviewer: { profile: 'b', provider: 'codex', model: 'm' } } }), { mint: async (p) => (p.kind === 'gh' ? Promise.reject(new Error('x')) : 't') }), 'run: gh auth login', ['doctor.fix.ghLogin', {}]],
  ['a 404 on the repo', () => fixOf(config(), { listLabels: async () => Promise.reject(new Error('GitHub answered HTTP 404: Not Found')) }), 'the repo does not exist or this identity cannot see it: install the App on AshuLab and give it access to AshuLab/carrier, or let Carrier read as another identity: orchestratorProfile in engine.json (Settings > Engine > GitHub identity)', ['doctor.fix.repoNotVisible', { owner: 'AshuLab', repo: 'AshuLab/carrier' }]],
  ['a 401 on the repo', () => fixOf(config(), { listLabels: async () => Promise.reject(new Error('GitHub answered HTTP 401: Bad credentials')) }), "the identity's credentials were rejected: for gh run gh auth login, for a bot check its App in Forge", ['doctor.fix.credentialsRejected', {}]],
  ['a local server that is down', () => fixOf(local(), { localModels: async () => Promise.reject(new Error('ECONNREFUSED')) }), 'start the server (LM Studio: lms server start, Ollama: ollama serve) and download the model', ['doctor.fix.serverDown', {}]],
  ['a missing local model', () => fixOf(local(), { localModels: async () => ['other'] }), 'download it in LM Studio / ollama pull google/gemma-4-12b', ['doctor.fix.modelMissing', { model: 'google/gemma-4-12b' }]],
])('fix: %s', async (_, run, expected, [code, params]) => {
  const check = await run();
  expect([check?.fix, check?.fixCode, check?.fixParams]).toEqual([expected, code, params]);
});

test('an unlisted read failure has no fix, and passing checks never do', async () => {
  const checks = await doctor(config(), deps({ listLabels: async () => Promise.reject(new Error('GitHub answered HTTP 422: x')) }));
  expect(failed(checks)[0]).not.toHaveProperty('fix');
  expect((await doctor(config(), deps())).filter((c) => 'fix' in c)).toEqual([]);
});

test('onStart announces each check, in the order and with the name of the check that follows', async () => {
  const events: string[] = [];
  const checks = await doctor(config(), deps({ mint: async () => 'secret-token' }), (c) => events.push(`done:${c.name}`), (name) => events.push(`start:${name}`));
  expect(events).toEqual(checks.flatMap((c) => [`start:${c.name}`, `done:${c.name}`]));
  expect(JSON.stringify(checks)).not.toContain('secret-token');
});

test('checks skipped because a prerequisite failed announce nothing', async () => {
  const started: string[] = [];
  const checks = await doctor(config(), deps({ which: (c) => c !== 'gh' }), () => {}, (name) => started.push(name));
  expect(started).toEqual(checks.map((c) => c.name)); // no start for the mints and reads that were skipped
});

// The login of each Claude and Codex provider; the answer is faked, no test starts a real CLI.
const withDirs = { providers: { claude: { harness: 'claude', configDir: '/home/me/.claude-work' }, codex: { harness: 'codex', configDir: '/home/me/.codex-alt' }, spare: { harness: 'claude', configDir: '/home/me/.claude-spare' }, agy: { harness: 'agy' } } };

test('every Claude and Codex provider is asked with its folder, role or not, and agy is left out', async () => {
  const loggedIn = vi.fn(async (_harness: string, _dir: string | undefined) => true);
  const checks = await doctor(config(withDirs), deps({ loggedIn }));
  expect(loggedIn.mock.calls).toEqual([['claude', '/home/me/.claude-work'], ['codex', '/home/me/.codex-alt'], ['claude', '/home/me/.claude-spare']]);
  expect(failed(checks)).toEqual([]);
});

test('an account whose command does not exist or does not run fails, naming the account; its login is not asked', async () => {
  const withCommand = { providers: { claude: { harness: 'claude', command: '/opt/claude' }, work: { harness: 'claude', command: '/opt/gone/claude' }, codex: { harness: 'codex' } } };
  const commandRuns = vi.fn(async (command: string) => command !== '/opt/gone/claude');
  const loggedIn = vi.fn(async (_harness: string, _dir: string | undefined, _command?: string) => true);
  const checks = await doctor(config(withCommand), deps({ commandRuns, loggedIn }));
  expect(failed(checks)).toMatchObject([{ name: 'claude provider work command runs', detail: '/opt/gone/claude does not exist or does not run', fix: expect.stringContaining('work') }]);
  expect(commandRuns.mock.calls).toEqual([['/opt/claude'], ['/opt/gone/claude']]);
  expect(loggedIn.mock.calls).toEqual([['claude', undefined, '/opt/claude'], ['codex', undefined]]);
  const throwing = await doctor(config(withCommand), deps({ commandRuns: async () => { throw new Error('spawn ENOENT'); } }));
  expect(failed(throwing).map((c) => c.name)).toEqual(['claude provider claude command runs', 'claude provider work command runs']);
});

test('a provider without a folder is checked in the process environment', async () => {
  const loggedIn = vi.fn(async (_harness: string, _dir: string | undefined) => true);
  await doctor(config(), deps({ loggedIn }));
  expect(loggedIn.mock.calls).toEqual([['claude', undefined], ['codex', undefined]]);
});

test('a role provider that is not logged in fails, a spare one only warns, both name the provider and folder and carry the login remedy', async () => {
  const checks = await doctor(config(withDirs), deps({ loggedIn: async (_harness, dir) => dir !== '/home/me/.claude-work' && dir !== '/home/me/.claude-spare' }));
  const logins = checks.filter((c) => c.name.endsWith('is logged in'));
  expect(logins.filter((c) => c.status !== 'ok')).toMatchObject([
    { name: 'claude provider claude is logged in', status: 'fail', detail: 'not logged in at /home/me/.claude-work', fix: 'log in with: CLAUDE_CONFIG_DIR=/home/me/.claude-work claude /login' },
    { name: 'claude provider spare is logged in', status: 'warn', detail: 'not logged in at /home/me/.claude-spare', fix: 'log in with: CLAUDE_CONFIG_DIR=/home/me/.claude-spare claude /login' },
  ]);
});

test('a Codex provider that is not logged in has the Codex remedy, and one without a folder says so', async () => {
  const checks = await doctor(config(withDirs), deps({ loggedIn: async (harness) => harness !== 'codex' }));
  expect(failed(checks)).toMatchObject([{ name: 'codex provider codex is logged in', detail: 'not logged in at /home/me/.codex-alt', fix: 'log in with: CODEX_HOME=/home/me/.codex-alt codex login' }]);
  const inherited = failed(await doctor(config(), deps({ loggedIn: async () => false })));
  expect(inherited.map((c) => c.detail)).toEqual(['not logged in in the environment Carrier runs in', 'not logged in in the environment Carrier runs in']);
  expect(inherited.map((c) => c.fix)).toEqual(['log in with: claude /login', 'log in with: codex login']);
});

test('a login check that cannot run is reported by provider, and an email never reaches the report', async () => {
  const loggedIn = async () => {
    throw new Error('spawnSync claude ENOENT me@example.com');
  };
  const checks = await doctor(config(), deps({ loggedIn }));
  expect(failed(checks)).toMatchObject([{ name: 'claude provider claude is logged in' }, { name: 'codex provider codex is logged in' }]);
  expect(JSON.stringify(checks)).not.toContain('me@example.com');
});

test('a provider whose CLI is not installed is not asked for its login', async () => {
  const loggedIn = vi.fn(async () => true);
  await doctor(config(), deps({ which: (command) => command !== 'claude', loggedIn }));
  expect(loggedIn).toHaveBeenCalledTimes(1);
});

// The Antigravity login: agy has no status command, so the check reads the first stderr line of `agy -p /usage`.
afterEach(() => vi.useRealTimers());
const agyChecks = (checks: Check[]) => checks.filter((c) => c.name.startsWith('agy provider'));
const onlyAgy = { providers: { agy: { harness: 'agy' } }, agents: { author: { profile: 'a', provider: 'agy', model: 'm' }, reviewer: { profile: 'b', provider: 'agy', model: 'm' } } };

test('an Antigravity provider whose /usage answers SUCCESS is logged in', async () => {
  const startAgy = vi.fn(() => fakeAgy({ stdout: '{"status":"SUCCESS"}', end: true }));
  const checks = await doctor(config(onlyAgy), deps({ startAgy }));
  expect(startAgy).toHaveBeenCalledTimes(1);
  expect(agyChecks(checks)).toEqual([{ name: 'agy provider agy is logged in', status: 'ok' }]);
});

test('Authentication required on the first stderr line is logged out at once: the process is killed, not waited for, and the login URL stays out', async () => {
  const process = fakeAgy({ stderr: 'Authentication required. Open https://accounts.example/login?code=SECRET\n' }); // never ends by itself
  const checks = await doctor(config(onlyAgy), deps({ startAgy: () => process }));
  expect(process.kill).toHaveBeenCalledTimes(1);
  expect(agyChecks(checks)).toEqual([{ name: 'agy provider agy is logged in', status: 'fail', detail: 'not logged in', detailCode: 'doctor.loginMissing', detailParams: {}, fix: 'log in with: agy', fixCode: 'doctor.fix.loginAgy', fixParams: {} }]);
  expect(JSON.stringify(checks)).not.toContain('SECRET');
});

test('an Antigravity provider that is not a role provider only warns when logged out', async () => {
  const spare = { providers: { ...base.providers, agy: { harness: 'agy' } } };
  const checks = await doctor(config(spare), deps({ startAgy: () => fakeAgy({ stderr: 'Authentication required\n' }) }));
  expect(failed(checks)).toEqual([]);
  expect(agyChecks(checks)).toMatchObject([{ status: 'warn', detail: 'not logged in', fix: 'log in with: agy' }]);
});

test('an agy that neither succeeds nor asks for login within the time limit is killed and only a warning, even for a role option', async () => {
  vi.useFakeTimers();
  const process = fakeAgy({});
  const done = doctor(config(onlyAgy), deps({ startAgy: () => process }));
  await vi.advanceTimersByTimeAsync(60_000);
  const checks = await done;
  expect(process.kill).toHaveBeenCalled();
  expect(failed(checks)).toEqual([]);
  expect(agyChecks(checks)).toMatchObject([{ status: 'warn', detail: expect.stringContaining('could not tell') }]);
});

test('an agy that ends without SUCCESS or the login line could not be told, and one that cannot start is reported too', async () => {
  const ended = await doctor(config(onlyAgy), deps({ startAgy: () => fakeAgy({ stdout: 'garbage', end: true }) }));
  expect(agyChecks(ended)).toMatchObject([{ status: 'warn', detail: expect.stringContaining('could not tell') }]);
  const broken = await doctor(config(onlyAgy), deps({ startAgy: () => { throw new Error('spawn agy EACCES'); } }));
  expect(agyChecks(broken)).toMatchObject([{ status: 'warn', detail: expect.stringContaining('could not run agy') }]);
});

test('an Antigravity option whose CLI is not installed is not started', async () => {
  const startAgy = vi.fn(() => fakeAgy({ end: true }));
  await doctor(config(onlyAgy), deps({ which: (command) => command !== 'agy', startAgy }));
  expect(startAgy).not.toHaveBeenCalled();
});

// The login probe runs the real CLI: a stand-in on the PATH answers, and the event loop is free while it does.
test('cliLoggedIn reads the verdict of the CLI with the option\'s folder, without blocking, and a CLI that does not answer in time rejects', async () => {
  const bin = mkdtempSync(join(tmpdir(), 'carrier-login-'));
  const script = (name: string, body: string) => {
    writeFileSync(join(bin, name), `#!/bin/sh\n${body}\n`);
    chmodSync(join(bin, name), 0o755);
  };
  const path = process.env.PATH;
  process.env.PATH = `${bin}:${path}`;
  try {
    script('claude', '[ "$CLAUDE_CONFIG_DIR" = /cfg ] && echo \'{"loggedIn":true}\' || echo \'{"loggedIn":false}\'');
    script('codex', '[ "$CODEX_HOME" = /cfg ]');
    const answers = await Promise.all([cliLoggedIn('claude', '/cfg'), cliLoggedIn('claude', undefined), cliLoggedIn('codex', '/cfg'), cliLoggedIn('codex', undefined)]);
    expect(answers).toEqual([true, false, true, false]);
    script('claude', 'echo not json');
    await expect(cliLoggedIn('claude', undefined)).rejects.toThrow('could not read');
    process.env.PATH = '/nonexistent';
    await expect(cliLoggedIn('codex', undefined)).rejects.toThrow();
  } finally {
    process.env.PATH = path;
    rmSync(bin, { recursive: true, force: true });
  }
});

test('cliLoggedIn gives up on time on a CLI that ignores SIGTERM and one whose child holds the pipe, and kills them', async () => {
  const bin = mkdtempSync(join(tmpdir(), 'carrier-login-hang-'));
  const path = process.env.PATH;
  process.env.PATH = `${bin}:${path}`;
  const stub = (name: string, body: string) => {
    writeFileSync(join(bin, name), `#!/bin/sh\n${body}\n`);
    chmodSync(join(bin, name), 0o755);
  };
  try {
    stub('codex', "trap '' TERM; sleep 8");
    stub('claude', 'sleep 8; true');
    for (const harness of ['codex', 'claude'] as const) {
      const started = Date.now();
      await expect(cliLoggedIn(harness, undefined, 200)).rejects.toThrow('did not answer');
      expect(Date.now() - started).toBeLessThan(3000);
    }
  } finally {
    process.env.PATH = path;
    rmSync(bin, { recursive: true, force: true });
  }
});

// doctorCommand writes to process.stdout; capture it whole.
async function printed(run: () => Promise<number>) {
  let out = '';
  const write = vi.spyOn(process.stdout, 'write').mockImplementation((chunk) => ((out += String(chunk)), true));
  try {
    return { code: await run(), out };
  } finally {
    write.mockRestore();
  }
}

test('--json prints the checks as one JSON array and nothing else, with the exit code the terminal report has', async () => {
  for (const which of [() => true, (command: string) => command !== 'gh']) {
    const overrides = deps({ which });
    const terminal = await printed(() => doctorCommand(config(), folder, false, overrides));
    const json = await printed(() => doctorCommand(config(), folder, true, overrides));
    const checks = JSON.parse(json.out) as Check[]; // the whole of stdout parses: no summary line, no progress
    expect(json.out.trimEnd().split('\n')).toHaveLength(1);
    expect(checks).toEqual(await doctor(config(), overrides));
    expect(json.code).toBe(terminal.code);
    expect(json.code).toBe(checks.some((c) => c.status === 'fail') ? 1 : 0);
    for (const check of checks) expect(Object.keys(check).every((key) => ['name', 'status', 'detail', 'detailCode', 'detailParams', 'fix', 'fixCode', 'fixParams', 'repo', 'profiles', 'role', 'skill'].includes(key))).toBe(true);
    // A reader that ignores repo, profiles, role and skill sees what it saw before the fields existed.
    const bare = (list: Check[]) => list.map(({ repo: _repo, profiles: _profiles, role: _role, skill: _skill, ...rest }) => rest);
    expect(bare(checks).map((c) => c.name)).toEqual(checks.map((c) => c.name));
    expect(bare(checks).every((c) => !('repo' in c) && !('profiles' in c))).toBe(true);
  }
});

test('--json carries no token and no email', async () => {
  const { out } = await printed(() => doctorCommand(config(), folder, true, deps({ mint: async () => 'secret-token' })));
  expect(out).not.toContain('secret-token');
});

test('without --json the report is the summary line, not an array', async () => {
  const { code, out } = await printed(() => doctorCommand(config(), folder, false, deps()));
  expect([code, out]).toEqual([0, expect.stringMatching(/All \d+ checks passed\n$/)]);
  expect(out.trimStart().startsWith('[')).toBe(false);
});

const skillChecks = (checks: Check[]) => checks.filter((check) => / can use the skill /.test(check.name));

test('each skill a role invokes is asked of its harness, for its account', async () => {
  const skills = new FakeSkills();
  const cfg = config({ providers: { claude: { harness: 'claude', configDir: '/tmp/acct' }, codex: { harness: 'codex' } } });
  const checks = await runDoctor(cfg, folder, deps({ skills }));
  expect(skillChecks(checks).map((check) => [check.status, check.repo, check.profiles])).toEqual(Array(4).fill(['ok', 'AshuLab/carrier', expect.any(Array)]));
  expect(skills.asked).toEqual([
    { harness: 'claude', configDir: '/tmp/acct', name: 'ship' },
    { harness: 'claude', configDir: '/tmp/acct', name: 'code-resolve' },
    { harness: 'codex', configDir: undefined, name: 'code-review' },
    { harness: 'codex', configDir: undefined, name: 'code-post' },
  ]);
});

test('every repo\'s roles are checked on the list of their account, whether or not the repo is a project', async () => {
  const skills = new FakeSkills();
  const cfg = config({ repos: [{ name: 'AshuLab/one' }, { name: 'AshuLab/two' }] });
  const checks = await runDoctor(cfg, folder, deps({ skills, projects: () => ({ ok: true, has: (repo) => repo === 'AshuLab/one', clone: (repo) => (repo === 'AshuLab/one' ? '/elsewhere/one' : undefined) }) }));
  expect(skillChecks(checks).map((check) => check.repo)).toEqual(['AshuLab/one', 'AshuLab/one', 'AshuLab/one', 'AshuLab/one', 'AshuLab/two', 'AshuLab/two', 'AshuLab/two', 'AshuLab/two']);
});

test('a skill the person named that is absent is a failure with a remedy', async () => {
  const skills = new FakeSkills();
  skills.answers['my-ship'] = 'absent';
  const checks = await doctor(config({ skills: { ship: 'my-ship' } }), deps({ skills }));
  expect(failed(checks)).toMatchObject([{ name: 'AshuLab/carrier author can use the skill my-ship', detail: expect.stringContaining('does not find it'), fix: expect.stringContaining('my-ship') }]);
});

test('a skill that is Solve\'s default and absent is only a warning', async () => {
  const skills = new FakeSkills();
  skills.answers['code-review'] = 'absent';
  const checks = await doctor(config(), deps({ skills }));
  expect(failed(checks)).toEqual([]);
  expect(skillChecks(checks).filter((check) => check.status === 'warn')).toMatchObject([{ name: 'AshuLab/carrier reviewer can use the skill code-review', detail: expect.stringContaining('default') }]);
});

test('a skill the check cannot tell about is a warning, named or not', async () => {
  const skills = new FakeSkills();
  skills.answers['my-ship'] = 'cannot-tell';
  skills.answers['code-post'] = 'cannot-tell';
  const checks = await doctor(config({ skills: { ship: 'my-ship' } }), deps({ skills }));
  expect(failed(checks)).toEqual([]);
  expect(skillChecks(checks).filter((check) => check.status === 'warn').map((check) => check.name)).toEqual(['AshuLab/carrier author can use the skill my-ship', 'AshuLab/carrier reviewer can use the skill code-post']);
});

test.each([['codex', 'Codex'], ['agy', 'Antigravity']] as const)('the three answers are shown for a %s role as for a Claude one', async (harness, label) => {
  const skills = new FakeSkills();
  skills.answers['code-review'] = 'absent';
  skills.answers['code-post'] = 'cannot-tell';
  const cfg = config({ providers: { claude: { harness: 'claude' }, other: { harness } }, agents: { author: { profile: 'a', provider: 'claude', model: 'm' }, reviewer: { profile: 'b', provider: 'other', model: 'm' } } });
  const checks = skillChecks(await doctor(cfg, deps({ skills })));
  expect(skills.asked.map((asked) => asked.harness)).toEqual(['claude', 'claude', harness, harness]);
  expect(checks.map((check) => [check.name, check.status])).toEqual([
    ['AshuLab/carrier author can use the skill ship', 'ok'],
    ['AshuLab/carrier author can use the skill code-resolve', 'ok'],
    ['AshuLab/carrier reviewer can use the skill code-review', 'warn'],
    ['AshuLab/carrier reviewer can use the skill code-post', 'warn'],
  ]);
  expect(checks[2]!.detail).toBe(`${label} does not find it for the account of the reviewer (it is Solve's default, so the epic runs anyway)`);
  expect(checks[3]!.detail).toBe(`could not tell whether ${label} finds it: it did not give its list of skills, so they were read from folders, which may miss some`);
  expect(checks[3]!.fix).toContain('check that the harness starts and answers');
});

test('a review that does not publish with another skill has no check for it', async () => {
  const checks = await doctor(config({ skills: { review: { publish: null } } }), deps());
  expect(skillChecks(checks).map((check) => check.name)).not.toContain('AshuLab/carrier reviewer can use the skill code-post');
  expect(skillChecks(checks)).toHaveLength(3);
});

// --- extra reviewers and the lead ---

/** The extra reviewers as the map the config has: each entry under its key, with the name the person gave it. */
const extrasMap = (entries: Record<string, unknown>[]) => Object.fromEntries(entries.map((entry, i) => [['seguridad-api', 'usabilidad', 'rendimiento'][i]!, { type: 'general', name: ['Seguridad API', 'Usabilidad', 'Rendimiento'][i]!, ...entry }]));

const withExtras = (extra: Record<string, unknown>[], more: Record<string, unknown> = {}) => config({
  profiles: { ...base.profiles, c: { kind: 'forge', agent: 'rev-two' } },
  providers: { ...base.providers, second: { harness: 'claude', configDir: '/tmp/second' }, local: { harness: 'codex', provider: 'lmstudio' }, agy: { harness: 'agy' } },
  agents: { ...base.agents, extraReviewers: extrasMap(extra) },
  ...more,
});

test('each extra reviewer of each repo has its harness, local model, login and token checked as the other roles do', async () => {
  const cfg = withExtras([{ profile: 'c', provider: 'agy', model: 'g' }, { profile: 'c', provider: 'local', model: 'gemma' }, { profile: 'b', provider: 'second', model: 'm' }], { repos: [{ name: 'AshuLab/one' }, { name: 'AshuLab/two' }] });
  const mint = vi.fn(async (_profile: unknown, _repo: string) => 't');
  const checks = await doctor(cfg, deps({ mint, localModels: async () => ['gemma'], loggedIn: async (_harness, dir) => dir !== '/tmp/second' }));
  const names = checks.map((check) => check.name);
  expect(names).toContain('agy installed');
  expect(names).toContain('LM Studio has gemma');
  expect(names).toContain('forge agent rev-two can mint a token for AshuLab/one');
  expect(names).toContain('forge agent rev-two can mint a token for AshuLab/two');
  expect(names).toContain('agy provider agy is logged in');
  // the account only an extra reviewer uses is a role's provider: not logged in is a failure, not a warning
  expect(failed(checks)).toMatchObject([{ name: 'claude provider second is logged in', status: 'fail' }]);
});

test('an extra reviewer\'s missing harness, token and local model fail', async () => {
  const cfg = withExtras([{ profile: 'c', provider: 'agy', model: 'g' }, { profile: 'c', provider: 'local', model: 'gemma' }]);
  const mint = async (profile: { kind: string; agent?: string }) => { if (profile.agent === 'rev-two') throw new Error('Agent not found: rev-two'); return 't'; };
  const checks = await doctor(cfg, deps({ which: (command) => command !== 'agy', mint, localModels: async () => ['other'] }));
  expect(failed(checks).map((check) => check.name)).toEqual(['agy installed', 'LM Studio has gemma', 'forge agent rev-two can mint a token for AshuLab/carrier']);
});

test('the skills each extra reviewer and the lead invoke are asked of their own harness, the lead\'s lead skills included', async () => {
  const skills = new FakeSkills();
  const cfg = withExtras([], {
    skills: { review: { publish: 'g-post' }, lead: { review: 'my-lead', publish: null } },
    agents: { ...base.agents, extraReviewers: extrasMap([{ profile: 'c', provider: 'second', model: 'm', skills: { review: { review: 'my-review', publish: null } } }, { profile: 'b', provider: 'codex', model: 'm' }]), leadReviewer: { profile: 'c', provider: 'agy', model: 'g' } },
  });
  const checks = skillChecks(await doctor(cfg, deps({ skills })));
  expect(checks.map((check) => [check.name, check.status])).toEqual([
    ['AshuLab/carrier author can use the skill ship', 'ok'],
    ['AshuLab/carrier author can use the skill code-resolve', 'ok'],
    ['AshuLab/carrier reviewer can use the skill code-review', 'ok'],
    ['AshuLab/carrier reviewer can use the skill g-post', 'ok'],
    ['AshuLab/carrier seguridad-api can use the skill my-review', 'ok'],
    ['AshuLab/carrier usabilidad can use the skill code-review', 'ok'],
    ['AshuLab/carrier usabilidad can use the skill g-post', 'ok'],
    ['AshuLab/carrier lead can use the skill my-lead', 'ok'],
  ]);
  expect(skills.asked.map((asked) => [asked.harness, asked.configDir, asked.name]).slice(4)).toEqual([
    ['claude', '/tmp/second', 'my-review'], ['codex', undefined, 'code-review'], ['codex', undefined, 'g-post'], ['agy', undefined, 'my-lead'],
  ]);
});

test('a skill an extra reviewer or the lead named that is absent fails, and a default that is absent only warns', async () => {
  const skills = new FakeSkills();
  skills.answers['my-review'] = 'absent';
  skills.answers['my-lead'] = 'absent';
  skills.answers['code-post'] = 'absent';
  const cfg = withExtras([], {
    agents: { ...base.agents, extraReviewers: extrasMap([{ profile: 'c', provider: 'second', model: 'm', skills: { review: { review: 'my-review' } } }]), leadReviewer: { profile: 'c', provider: 'claude', model: 'm', skills: { lead: { review: 'my-lead' } } } },
  });
  const checks = skillChecks(await doctor(cfg, deps({ skills })));
  const byStatus = (status: string) => checks.filter((check) => check.status === status).map((check) => check.name);
  expect(byStatus('fail')).toEqual(['AshuLab/carrier seguridad-api can use the skill my-review', 'AshuLab/carrier lead can use the skill my-lead']);
  expect(byStatus('warn')).toEqual(['AshuLab/carrier reviewer can use the skill code-post', 'AshuLab/carrier seguridad-api can use the skill code-post', 'AshuLab/carrier lead can use the skill code-post']);
  expect(checks.find((check) => check.status === 'fail')).toMatchObject({ detail: expect.stringContaining('does not find it for the account of the Seguridad API'), fix: expect.stringContaining('my-review') });
  expect(checks.find((check) => check.status === 'fail')).toMatchObject({ name: 'AshuLab/carrier seguridad-api can use the skill my-review', role: 'seguridad-api', skill: 'my-review', repo: 'AshuLab/carrier', detailParams: { role: 'Seguridad API' } }); // the check is labelled by the key, its words name the reviewer
});

// The code and parameters of each detail, beside its words ([ADR 0055](../../docs/adr/design/0055-a-refusal-carries-a-code-and-its-parameters-and-its-english-words-are-the-fallback.md)).
const detailOf = async (cfg: Config, d: Partial<DoctorDeps>, only = (c: Check) => c.status !== 'ok') => (await doctor(cfg, deps(d))).find(only);
const absent = new FakeSkills();
absent.answers['code-review'] = 'absent';
absent.answers['my-ship'] = 'absent';
absent.answers['code-post'] = 'cannot-tell';

test.each([
  ['a tool that is not on the PATH', () => detailOf(config(), { which: (c) => c !== 'git' }), 'doctor.notOnPath', {}],
  ['a mint that fails', () => detailOf(config(), { mint: async () => Promise.reject(new Error('boom')) }), 'doctor.mintFailed', { error: 'boom' }],
  ['a read that fails', () => detailOf(config(), { listLabels: async () => Promise.reject(new Error('GitHub answered HTTP 422: x')) }), 'doctor.readFailed', { error: 'GitHub answered HTTP 422: x' }],
  ['labels that are missing', () => detailOf(config(), { listLabels: async () => ['bug'] }), 'doctor.labelsMissing', { labels: 'solve:epic, solve:epic:ready', count: 2 }],
  ['a model that is not downloaded', () => detailOf(local(), { localModels: async () => ['other', 'more'] }), 'doctor.modelNotDownloaded', { have: 'other, more' }],
  ['a server that is down', () => detailOf(local(), { localModels: async () => Promise.reject(new Error('ECONNREFUSED')) }), 'doctor.serverNotAnswering', { server: 'LM Studio', url: 'http://localhost:1234' }],
  ['a command that does not run', () => detailOf(config({ providers: { claude: { harness: 'claude', command: '/opt/gone' }, codex: { harness: 'codex' } } }), { commandRuns: async () => false }), 'doctor.commandNotRunnable', { command: '/opt/gone' }],
  ['a login missing in a folder', () => detailOf(config(withDirs), { loggedIn: async () => false }), 'doctor.loginMissingAt', { configDir: '/home/me/.claude-work' }],
  ['a login missing in the environment', () => detailOf(config(), { loggedIn: async () => false }), 'doctor.loginMissingInEnvironment', {}],
  ['a login check that cannot run in a folder', () => detailOf(config(withDirs), { loggedIn: async () => Promise.reject(new Error('x')) }), 'doctor.loginCheckFailedAt', { harness: 'claude', configDir: '/home/me/.claude-work' }],
  ['a login check that cannot run in the environment', () => detailOf(config(), { loggedIn: async () => Promise.reject(new Error('x')) }), 'doctor.loginCheckFailedInEnvironment', { harness: 'claude' }],
  ['an agy that is logged out', () => detailOf(config(onlyAgy), { startAgy: () => fakeAgy({ stderr: 'Authentication required\n' }) }), 'doctor.loginMissing', {}],
  ['an agy that gives no answer', () => detailOf(config(onlyAgy), { startAgy: () => fakeAgy({ stdout: 'garbage', end: true }) }), 'doctor.agyLoginUnknown', {}],
  ['an agy that cannot start', () => detailOf(config(onlyAgy), { startAgy: () => { throw new Error('EACCES'); } }), 'doctor.agyNotRunnable', {}],
  ['a skill the person named that is absent', () => detailOf(config({ skills: { ship: 'my-ship' } }), { skills: absent }), 'doctor.skillNotFound', { harness: 'Claude Code', role: 'author' }],
  ['a default skill that is absent', () => detailOf(config(), { skills: absent }, (c) => c.status === 'warn' && c.name.endsWith('code-review')), 'doctor.skillNotFoundDefault', { harness: 'Codex', role: 'reviewer' }],
  ['a skill that cannot be told about', () => detailOf(config(), { skills: absent }, (c) => c.status === 'warn' && c.name.endsWith('code-post')), 'doctor.skillUnreadable', { harness: 'Codex' }],
])('detail: %s has its code and params beside its words', async (_, run, code, params) => {
  const check = await run();
  expect(check?.detail).toBeTruthy();
  expect([check?.detailCode, check?.detailParams]).toEqual([code, params]);
});

test('the socket path warning has its code and params, and a check with no remedy has no code for it', async () => {
  const root = `/tmp/${'é'.repeat(40)}`;
  const socket = (await runDoctor(config(), root, deps())).find((check) => check.status === 'warn');
  expect([socket?.detailCode, socket?.detailParams, socket?.fixCode, socket?.fixParams]).toEqual(['doctor.socketPathTooLong', { path: `${root}/engine/state/control.sock`, bytes: 111, max: 103 }, 'doctor.fix.socketPath', { max: 77 }]);
  const unlisted = failed(await doctor(config(), deps({ listLabels: async () => Promise.reject(new Error('GitHub answered HTTP 422: x')) })))[0]!;
  expect(unlisted).toHaveProperty('detailCode');
  expect(unlisted).not.toHaveProperty('fixCode');
  expect(unlisted).not.toHaveProperty('fixParams');
  for (const check of await doctor(config(), deps())) expect(Object.keys(check).filter((key) => /Code$|Params$/.test(key))).toEqual([]);
});

test.each([
  ['the labels Solve creates', () => detailOf(config(), { listLabels: async () => ['bug'] }), 'doctor.fix.solveSetup', {}],
  ['a label the person named', () => detailOf(config({ labels: { ...defaultLabels, ready: 'carrier:go' } }), { listLabels: async () => ['solve:epic'] }), 'doctor.fix.ownLabels', { labels: 'carrier:go', count: 1, epic: 'solve:epic', ready: 'solve:epic:ready' }],
  ['a login in a folder', () => detailOf(config(withDirs), { loggedIn: async () => false }), 'doctor.fix.loginAt', { harness: 'claude', variable: 'CLAUDE_CONFIG_DIR', configDir: '/home/me/.claude-work' }],
  ['a login in the environment', () => detailOf(config(), { loggedIn: async () => false }), 'doctor.fix.login', { harness: 'claude' }],
  ['a login of agy', () => detailOf(config(onlyAgy), { startAgy: () => fakeAgy({ stderr: 'Authentication required\n' }) }), 'doctor.fix.loginAgy', {}],
  ['a command that does not run', () => detailOf(config({ providers: { claude: { harness: 'claude', command: '/opt/gone' }, codex: { harness: 'codex' } } }), { commandRuns: async () => false }), 'doctor.fix.command', { provider: 'claude' }],
  ['a skill that is absent', () => detailOf(config({ skills: { ship: 'my-ship' } }), { skills: absent }), 'doctor.fix.skill', { skill: 'my-ship' }],
  ['a skill that cannot be told about', () => detailOf(config(), { skills: absent }, (c) => c.status === 'warn' && c.name.endsWith('code-post')), 'doctor.fix.skillUnread', {}],
  ['an agy that cannot start', () => detailOf(config(onlyAgy), { startAgy: () => { throw new Error('EACCES'); } }), 'doctor.fix.install', { tool: 'agy' }],
])('fix code: %s', async (_, run, code, params) => {
  const check = await run();
  expect([check?.fixCode, check?.fixParams]).toEqual([code, params]);
});

test('the Antigravity login is asked of the account\'s own agy, and a probe that is too slow is unknown and ends the process', async () => {
  const asked: (string | undefined)[] = [];
  const started = { kill: vi.fn() };
  const slow = () => {
    const process = fakeAgy({});
    process.kill = vi.fn(() => { process.emit('close'); });
    started.kill = process.kill;
    return process;
  };
  expect(await agyLogin({ startAgy: (command) => (asked.push(command), fakeAgy({ stderr: 'Authentication required\n' })) }, { command: '/opt/agy' })).toBe('out');
  expect(asked).toEqual(['/opt/agy']);
  expect(await agyLogin({ startAgy: slow }, { timeoutMs: 20 })).toBe('unknown');
  expect(started.kill).toHaveBeenCalled();
});

test('the doctor asks the Antigravity login of the account\'s own agy', async () => {
  const asked: (string | undefined)[] = [];
  const withCommand = { ...onlyAgy, providers: { agy: { harness: 'agy', command: '/opt/agy' } } };
  await doctor(config(withCommand), deps({ commandRuns: async () => true, startAgy: (command) => (asked.push(command), fakeAgy({ stderr: 'Authentication required\n' })) }));
  expect(asked).toEqual(['/opt/agy']);
});
