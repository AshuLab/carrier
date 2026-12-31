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
import { defaultLabels, GitHubRejected, GitHubUnavailable } from '../orchestration/github.ts';
import { FakeGitHub } from '../orchestration/fake.ts';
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
  listLabels: async () => ['solve:epic', 'solve:ready', 'solve:triage:needs-human', 'solve:triage:needs-shaping'],
  createClaim: async () => true,
  deleteClaim: async () => {},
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
    'forge agent artanis-agent can claim issues in AshuLab/carrier',
    'AshuLab/carrier author can use the skill triage',
    'AshuLab/carrier author can use the skill sharpen',
    'AshuLab/carrier author can use the skill to-spec',
    'AshuLab/carrier author can use the skill to-tickets',
    'AshuLab/carrier author can use the skill ship',
    'AshuLab/carrier author can use the skill code-resolve',
    'AshuLab/carrier reviewer can use the skill code-review',
    'AshuLab/carrier reviewer can use the skill code-post',
  ]);
  expect(JSON.stringify(checks)).not.toContain('secret-token');
});

test('a projects.json that cannot be read fails once, with its reason', async () => {
  const checks = await doctor(config(), deps({ projects: () => ({ ok: false, error: '(file): is not valid JSON' }) }));
  expect(failed(checks)).toMatchObject([{ name: 'projects.json is readable', detail: '(file): is not valid JSON', detailCode: 'doctor.projectsUnreadable' }]);
});

const sharedGh = { profiles: { a: { kind: 'gh' }, b: { kind: 'gh' } } };
const noForge = (command: string) => command !== 'agent-forge';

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
  ['no installation', () => fixOf(config(), { mint: async () => Promise.reject(new Error('could not mint a token for artanis-agent: has no installations')) }), 'install the GitHub App of that agent on AshuLab', ['doctor.fix.installApp', { owner: 'AshuLab' }]],
  ['an unreadable key', () => fixOf(config(), { mint: async () => Promise.reject(new Error('could not mint a token for artanis-agent: Private key for x not found or unreadable')) }), 'check privateKeyPath of that agent in your Forge registry', ['doctor.fix.privateKey', {}]],
  ['any other mint error', () => fixOf(config(), { mint: async () => Promise.reject(new Error('boom')) }), 'run: agent-forge token --agent artanis-agent from a clone of the repo to see the full error', ['doctor.fix.mintOther', { agent: 'artanis-agent' }]],
  ['a 401 on the repo', () => fixOf(config(), { listLabels: async () => Promise.reject(new Error('GitHub answered HTTP 401: Bad credentials')) }), "the identity's credentials were rejected: for gh run gh auth login, for a bot check its App in Forge", ['doctor.fix.credentialsRejected', {}]],
])('fix: %s', async (_, run, expected, [code, params]) => {
  const check = await run();
  expect([check?.fix, check?.fixCode, check?.fixParams]).toEqual([expected, code, params]);
});

// The login of each Claude and Codex provider; the answer is faked, no test starts a real CLI.
const withDirs = { providers: { claude: { harness: 'claude', configDir: '/home/me/.claude-work' }, codex: { harness: 'codex', configDir: '/home/me/.codex-alt' }, spare: { harness: 'claude', configDir: '/home/me/.claude-spare' }, agy: { harness: 'agy' } } };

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

test('a Codex provider that is not logged in has the Codex remedy, and one without a folder says so', async () => {
  const checks = await doctor(config(withDirs), deps({ loggedIn: async (harness) => harness !== 'codex' }));
  expect(failed(checks)).toMatchObject([{ name: 'codex provider codex is logged in', detail: 'not logged in at /home/me/.codex-alt', fix: 'log in with: CODEX_HOME=/home/me/.codex-alt codex login' }]);
  const inherited = failed(await doctor(config(), deps({ loggedIn: async () => false })));
  expect(inherited.map((c) => c.detail)).toEqual(['not logged in in the environment Carrier runs in', 'not logged in in the environment Carrier runs in']);
  expect(inherited.map((c) => c.fix)).toEqual(['log in with: claude /login', 'log in with: codex login']);
});

// The Antigravity login: agy has no status command, so the check reads the first stderr line of `agy -p /usage`.
afterEach(() => vi.useRealTimers());
const agyChecks = (checks: Check[]) => checks.filter((c) => c.name.startsWith('agy provider'));
const onlyAgy = { providers: { agy: { harness: 'agy' } }, agents: { author: { profile: 'a', provider: 'agy', model: 'm' }, reviewer: { profile: 'b', provider: 'agy', model: 'm' } } };

test('an Antigravity provider that is not a role provider only warns when logged out', async () => {
  const spare = { providers: { ...base.providers, agy: { harness: 'agy' } } };
  const checks = await doctor(config(spare), deps({ startAgy: () => fakeAgy({ stderr: 'Authentication required\n' }) }));
  expect(failed(checks)).toEqual([]);
  expect(agyChecks(checks)).toMatchObject([{ status: 'warn', detail: 'not logged in', fix: 'log in with: agy' }]);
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
      expect(Date.now() - started).toBeLessThan(6000); // the stubs sleep 8 s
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

const skillChecks = (checks: Check[]) => checks.filter((check) => / can use the skill /.test(check.name));

test('every repo\'s roles are checked on the list of their account, whether or not the repo is a project', async () => {
  const skills = new FakeSkills();
  const cfg = config({ repos: [{ name: 'AshuLab/one' }, { name: 'AshuLab/two' }] });
  const checks = await runDoctor(cfg, folder, deps({ skills, projects: () => ({ ok: true, has: (repo) => repo === 'AshuLab/one', clone: (repo) => (repo === 'AshuLab/one' ? '/elsewhere/one' : undefined) }) }));
  expect(skillChecks(checks).map((check) => check.repo)).toEqual([...Array(8).fill('AshuLab/one'), ...Array(8).fill('AshuLab/two')]);
});

test('a skill the person named that is absent is a failure with a remedy', async () => {
  const skills = new FakeSkills();
  skills.answers['my-ship'] = 'absent';
  const checks = await doctor(config({ skills: { ship: 'my-ship' } }), deps({ skills }));
  expect(failed(checks)).toMatchObject([{ name: 'AshuLab/carrier author can use the skill my-ship', detail: expect.stringContaining('does not find it'), fix: expect.stringContaining('my-ship') }]);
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
    ['AshuLab/carrier author can use the skill triage', 'ok'],
    ['AshuLab/carrier author can use the skill sharpen', 'ok'],
    ['AshuLab/carrier author can use the skill to-spec', 'ok'],
    ['AshuLab/carrier author can use the skill to-tickets', 'ok'],
    ['AshuLab/carrier author can use the skill ship', 'ok'],
    ['AshuLab/carrier author can use the skill code-resolve', 'ok'],
    ['AshuLab/carrier reviewer can use the skill code-review', 'ok'],
    ['AshuLab/carrier reviewer can use the skill g-post', 'ok'],
    ['AshuLab/carrier seguridad-api can use the skill my-review', 'ok'],
    ['AshuLab/carrier usabilidad can use the skill code-review', 'ok'],
    ['AshuLab/carrier usabilidad can use the skill g-post', 'ok'],
    ['AshuLab/carrier lead can use the skill my-lead', 'ok'],
  ]);
  expect(skills.asked.map((asked) => [asked.harness, asked.configDir, asked.name]).slice(8)).toEqual([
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
  ['a server that is down', () => detailOf(local(), { localModels: async () => Promise.reject(new Error('ECONNREFUSED')) }), 'doctor.serverNotAnswering', { server: 'LM Studio', url: 'http://localhost:1234' }],
  ['a command that does not run', () => detailOf(config({ providers: { claude: { harness: 'claude', command: '/opt/gone' }, codex: { harness: 'codex' } } }), { commandRuns: async () => false }), 'doctor.commandNotRunnable', { command: '/opt/gone' }],
  ['a login check that cannot run in a folder', () => detailOf(config(withDirs), { loggedIn: async () => Promise.reject(new Error('x')) }), 'doctor.loginCheckFailedAt', { harness: 'claude', configDir: '/home/me/.claude-work' }],
  ['a login check that cannot run in the environment', () => detailOf(config(), { loggedIn: async () => Promise.reject(new Error('x')) }), 'doctor.loginCheckFailedInEnvironment', { harness: 'claude' }],
  ['an agy that cannot start', () => detailOf(config(onlyAgy), { startAgy: () => { throw new Error('EACCES'); } }), 'doctor.agyNotRunnable', {}],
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
  ['a label the person named', () => detailOf(config({ labels: { ...defaultLabels, ready: 'carrier:go' } }), { listLabels: async () => ['solve:epic'] }), 'doctor.fix.ownLabels', { labels: 'carrier:go', count: 1, epic: 'solve:epic', ready: 'solve:ready' }],
  ['a skill that is absent', () => detailOf(config({ skills: { ship: 'my-ship' } }), { skills: absent }), 'doctor.fix.skill', { skill: 'my-ship' }],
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

test('a repo without the triage labels, set up by an older Solve, is told which ones and how to get them', async () => {
  const check = failed(await doctor(config(), deps({ listLabels: async () => ['solve:epic', 'solve:ready'] })))[0];
  expect(check).toMatchObject({ detail: 'missing solve:triage:needs-human, solve:triage:needs-shaping', fixCode: 'doctor.fix.solveSetup' });
});

const claimsOn = (github: FakeGitHub, over: Partial<DoctorDeps> = {}) =>
  deps({ createClaim: (_, repo) => github.createClaim(repo, 0, 'doctor'), deleteClaim: (_, repo) => github.deleteClaim(repo, 0), ...over });
const claimCheck = async (d: DoctorDeps) => (await doctor(config(), d)).find((check) => check.name.includes('can claim issues'));

test('a test claim is made and deleted, also one another doctor made, and the listing never has it', async () => {
  const github = new FakeGitHub();
  expect(await claimCheck(claimsOn(github))).toMatchObject({ status: 'ok', repo: 'AshuLab/carrier', profiles: ['a'] });
  expect(github.claims).toEqual({});
  await github.createClaim('AshuLab/carrier', 0, 'another');
  expect(await claimCheck(claimsOn(github))).toMatchObject({ status: 'ok' });
  expect(github.claims).toEqual({});
});

test.each([403, 404])('a write refused with HTTP %i says which repo needs which access', async (status) => {
  const github = new FakeGitHub();
  github.createClaimUnavailable = new GitHubRejected('refused', status);
  github.deleteClaimUnavailable = github.createClaimUnavailable;
  const check = await claimCheck(claimsOn(github));
  expect(check).toMatchObject({ status: 'fail', detail: 'cannot write claims: it needs write access to the contents of AshuLab/carrier', detailCode: 'doctor.claimRefused', fixCode: 'doctor.fix.claimAccess' });
});

test.each(['rate_limited', 'server_error', 'timeout'] as const)('GitHub unavailable (%s) is not a missing permission, and the claim is deleted', async (kind) => {
  const github = new FakeGitHub();
  // The call that failed had created the ref.
  github.claims['AshuLab/carrier#0'] = 'doctor';
  github.createClaimUnavailable = new GitHubUnavailable(kind, 'x');
  expect(await claimCheck(claimsOn(github))).toMatchObject({ status: 'warn', detailCode: 'doctor.claimUnknown' });
  expect(github.claims).toEqual({});
});

test('a test claim that cannot be deleted is reported with how to delete it', async () => {
  const github = new FakeGitHub();
  github.deleteClaimUnavailable = new GitHubUnavailable('network', 'x');
  expect(await claimCheck(claimsOn(github))).toMatchObject({ status: 'warn', detailCode: 'doctor.claimNotDeleted', fixCode: 'doctor.fix.deleteClaim' });
  github.createClaimUnavailable = new GitHubRejected('GitHub answered HTTP 422: x', 422);
  expect(await claimCheck(claimsOn(github))).toMatchObject({ status: 'fail', detailCode: 'doctor.claimFailed' });
  expect((await claimCheck(claimsOn(github)))?.fixCode).toBeUndefined(); // nothing was created
  github.createClaimUnavailable = new GitHubUnavailable('timeout', 'x');
  expect(await claimCheck(claimsOn(github))).toMatchObject({ status: 'warn', detailCode: 'doctor.claimUnknown', fixCode: 'doctor.fix.deleteClaim' });
});

test('a repo that cannot be read gets no test claim', async () => {
  const createClaim = vi.fn(async () => true);
  await doctor(config(), deps({ createClaim, listLabels: async () => Promise.reject(new Error('404')) }));
  expect(createClaim).not.toHaveBeenCalled();
});
