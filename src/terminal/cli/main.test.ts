import { spawn, spawnSync } from 'node:child_process';
import { once } from 'node:events';
import { existsSync, mkdirSync, mkdtempSync, readdirSync, readFileSync, realpathSync, rmSync, symlinkSync, writeFileSync } from 'node:fs';
import { createServer } from 'node:net';
import { tmpdir } from 'node:os';
import { dirname, join } from 'node:path';
import { afterAll, expect, test, vi } from 'vitest';
import { addProjects } from '../../config/testing.ts';
import { acquireLock } from '../../storage/lock.ts';
import { connectControl } from './control-client.ts';
import { pidAt } from './detached.ts';

const main = join(import.meta.dirname, 'main.ts');
// `args`, not `comm`: Linux cuts `comm` to 15 characters ("carrier-sessions-ho")
const processName = (pid: number) => spawnSync('ps', ['-p', String(pid), '-o', 'args='], { encoding: 'utf8' }).stdout.trim().split(/\s/)[0];
const dir = mkdtempSync(join(tmpdir(), 'carrier-cli-'));
afterAll(() => rmSync(dir, { recursive: true, force: true }));

const valid = {
  repos: [{ name: 'AshuLab/carrier' }],
  profiles: { a: { kind: 'gh' }, b: { kind: 'gh' } },
  orchestratorProfile: 'a',
  agents: {
    author: { profile: 'a', provider: 'claude', model: 'm' },
    reviewer: { profile: 'b', provider: 'codex', model: 'm' },
  },
};

// The accounts the config's roles name live in providers.json in the Carrier folder, wherever --config points.
function withAccounts(folder: string) {
  mkdirSync(folder, { recursive: true });
  writeFileSync(join(folder, 'providers.json'), JSON.stringify({ providers: { claude: { harness: 'claude' }, codex: { harness: 'codex' } } }));
  addProjects(folder, ['AshuLab/carrier']);
  return folder;
}

// Runs from another working directory on purpose: nothing may depend on cwd.
// CARRIER_HOME keeps the tests away from the real ~/.carrier.
let home = withAccounts(join(dir, 'carrier-home')); // each test that starts or reaches an engine gets its own
const run = (...args: string[]) => spawnSync(process.execPath, [main, ...args], { cwd: dir, encoding: 'utf8', env: { ...process.env, CARRIER_HOME: home } });
// These two run the real `init`, which ends in the doctor: it needs the agent CLIs, `agent-forge` and their logins on the machine. A CI runner has none of them.
const hasInitTools = ['claude', 'codex', 'agent-forge'].every((tool) => spawnSync('which', [tool], { stdio: 'ignore' }).status === 0);
const write = (name: string, content: unknown) => {
  const file = join(dir, name);
  writeFileSync(file, JSON.stringify(content));
  return file;
};

// A stand-in for `agent-forge` that answers every GitHub call with an empty 200, so the real process runs the
// real startup (lock, logging, engine, Forge adapter, panel) without GitHub, Forge or any agent.
const bin = join(dir, 'bin');
mkdirSync(bin);
const calls = join(dir, 'forge-calls.log');
writeFileSync(
  join(bin, 'agent-forge'),
  `#!/usr/bin/env node\nrequire('node:fs').appendFileSync(${JSON.stringify(calls)}, JSON.stringify({ args: process.argv.slice(2), cwd: process.cwd() }) + '\\n');\nprocess.stdout.write('HTTP/2.0 200 OK\\ncontent-type: application/json\\n\\n[]');\n`,
  { mode: 0o755 },
);

test('a valid config starts the engine over Forge, shows the panel as plain lines, and Ctrl+C stops it cleanly', async () => {
  home = withAccounts(join(dir, 'run'));
  const config = write('ok.json', { ...valid, pollIntervalMinutes: 0.001, logLevel: 'debug', profiles: { a: { kind: 'forge', agent: 'artanis-agent' }, b: { kind: 'gh' } } });
  const child = spawn(process.execPath, [main, '--config', config], { cwd: dir, env: { ...process.env, CARRIER_HOME: home, PATH: `${bin}:${process.env.PATH}` }, stdio: ['ignore', 'pipe', 'pipe'] });
  let stdout = '';
  let stderr = '';
  child.stdout.on('data', (chunk) => (stdout += chunk));
  child.stderr.on('data', (chunk) => (stderr += chunk));
  const closed = once(child, 'close');
  try {
    // The engine reached GitHub as the orchestrator's profile, from the project's folder, which the repo's project points at.
    await vi.waitFor(() => expect(readFileSync(calls, 'utf8')).toContain('/issues?'), { timeout: 15_000 });
    const [first] = readFileSync(calls, 'utf8').trim().split('\n').map((line) => JSON.parse(line));
    expect(first.args.slice(0, 4)).toEqual(['gh', 'artanis-agent', 'api', '-i']);
    expect(realpathSync(first.cwd)).toBe(realpathSync(join(home, 'projects', 'AshuLab', 'carrier')));
    expect(stdout).toContain('slots 0/3');
    expect(stdout).not.toContain('\x1b['); // not a terminal: plain lines
    expect(processName(child.pid!)).toBe('carrier-engine'); // not `node`: it can be told from other node processes
  } finally {
    child.kill('SIGINT');
  }
  const [code] = await closed;
  expect([code, stderr]).toEqual([0, '']);
  expect(readFileSync(join(home, 'engine', 'logs', 'orchestrator.log'), 'utf8')).toContain('[info] {"message":"[cli] carrier started"');
  const lock = acquireLock(join(home, 'engine', 'state'));
  expect(lock.ok).toBe(true);
  if (lock.ok) lock.release();
});

test('a relative --config path resolves against the working directory', () => {
  write('rel-bad.json', { ...valid, orchestratorProfile: 'x' });
  expect(run('--config', 'rel-bad.json').stderr).toMatch(/Invalid config \/.*carrier-cli-.*\/rel-bad\.json/); // resolved to an absolute path
});

test('missing --config exits non-zero with usage', () => {
  const result = run();
  expect(result.status).not.toBe(0);
  expect(result.stderr).toContain('Usage: carrier --config');
});

test('invalid config lists every error and exits non-zero', () => {
  const result = run('--config', write('bad.json', { ...valid, limits: { maxConcurrentEpics: 0 }, orchestratorProfile: 'x' }));
  expect(result.status).not.toBe(0);
  expect(result.stdout).toBe('');
  expect(result.stderr).toContain('limits.maxConcurrentEpics');
  expect(result.stderr).toContain('orchestratorProfile');
});

test('a providers.json that does not match stops it with the key named, and an engine.json with providers is told where they go', () => {
  home = join(dir, 'bad-accounts');
  mkdirSync(home, { recursive: true });
  writeFileSync(join(home, 'providers.json'), JSON.stringify({ providers: { claude: { harness: 'claude', displayName: '' } } }));
  const mismatch = run('--config', write('accounts.json', valid));
  expect([mismatch.status, mismatch.stdout, mismatch.stderr]).toEqual([1, '', expect.stringContaining('providers.claude.displayName')]);
  home = withAccounts(join(dir, 'moved-accounts'));
  const moved = run('--config', write('moved.json', { ...valid, providers: {} }));
  expect([moved.status, moved.stderr]).toEqual([1, expect.stringContaining('accounts live in providers.json in the Carrier folder, not in engine.json')]);
});

test('a second carrier on the same Carrier folder reports it and exits non-zero without printing config', async () => {
  home = withAccounts(join(dir, 'busy'));
  const config = write('busy.json', valid);
  const holder = spawn(process.execPath, [join(import.meta.dirname, '../../storage/lock-holder.fixture.ts'), join(home, 'engine', 'state')]);
  try {
    await once(holder.stdout, 'data');
    const result = run('--config', config);
    expect(result.status).not.toBe(0);
    expect(result.stderr).toContain('already running');
    expect(result.stdout).toBe('');
  } finally {
    holder.kill();
  }
});

test('--config chooses the file and not the engine\'s folder', async () => {
  home = withAccounts(join(dir, 'elsewhere'));
  const config = write('elsewhere.json', { ...valid, pollIntervalMinutes: 0.001, profiles: { a: { kind: 'forge', agent: 'artanis-agent' }, b: { kind: 'gh' } } });
  const child = spawn(process.execPath, [main, '--config', config], { cwd: dir, env: { ...process.env, CARRIER_HOME: home, PATH: `${bin}:${process.env.PATH}` }, stdio: 'ignore' });
  const closed = once(child, 'close');
  try {
    await vi.waitFor(() => expect(existsSync(join(home, 'engine', 'state', 'carrier.db'))).toBe(true), { timeout: 15_000 });
    expect(existsSync(join(dirname(config), 'engine'))).toBe(false); // the file's folder is not the engine's
  } finally {
    child.kill('SIGINT');
  }
  await closed;
  expect(readdirSync(home).sort()).toEqual(['engine', 'projects', 'projects.json', 'providers.json']); // the config sits outside the Carrier folder, the accounts and projects do not, and nothing else appeared in it
});

test('missing file exits non-zero', () => {
  expect(run('--config', join(dir, 'nope.json')).status).not.toBe(0);
});

test('schema prints the JSON Schema of the config as the user writes it', () => {
  const result = run('schema');
  expect(result.status).toBe(0);
  const schema = JSON.parse(result.stdout);
  expect(schema.properties.repos).not.toHaveProperty('minItems'); // none yet is allowed: repos are added later, in the file or in the app
  expect(schema.required).toEqual(expect.arrayContaining(['repos', 'profiles', 'agents']));
  expect(schema.properties).not.toHaveProperty('root');
  expect(schema.properties.limits.required ?? []).toEqual([]);
});

test('an unknown command or flag exits 2 with the usage', () => {
  for (const args of [['frobnicate'], ['--nope']]) {
    const result = run(...args);
    expect([result.status, result.stderr]).toEqual([2, expect.stringContaining('carrier init [flags]')]);
  }
});

test('init --yes with no --repo exits 1 saying --repo, and a wrong flag is named before anything is looked at or written', () => {
  home = join(dir, 'init-flag-home'); // no folder: a write would make one
  for (const [args, flag] of [[['--yes', '--out', join(dir, 'never.json')], '--repo'], [['--repo', 'AshuLab/carrier', '--author-effort', 'turbo'], '--author-effort "turbo"'], [['--repo', 'nope'], '--repo "nope"'], [['--repo', 'A/b', '--reviewer-failover', 'codex:'], '--reviewer-failover "codex:"']] as const) {
    const result = run('init', ...args);
    expect([result.status, result.stderr]).toEqual([1, expect.stringContaining(flag)]);
    expect(result.stdout).not.toContain('Looking at this Mac');
    expect(existsSync(home)).toBe(false);
  }
});

// Stand-ins for the CLIs `init` looks at, so these tests need no real tool: claude is signed in and its plugin list is unreadable (the doctor's skill check logs a warning), the rest answer a version.
const stubs = join(dir, 'init-bin');
mkdirSync(stubs);
writeFileSync(
  join(stubs, 'stub.js'),
  `#!/usr/bin/env node
const name = require('node:path').basename(process.argv[1]);
const args = process.argv.slice(2).join(' ');
if (name === 'claude' && args.startsWith('auth status')) process.stdout.write('{"loggedIn":true}');
else if (name === 'claude' && args.startsWith('plugin list')) process.stdout.write('[{}]');
else if (name === 'gh' && args.startsWith('api user')) process.stdout.write('someone\\n');
else if (name === 'git' && args.startsWith('remote get-url')) process.stdout.write('https://github.com/AshuLab/carrier.git\\n');
else if (name === 'git' && args.startsWith('rev-parse --show-prefix')) process.stdout.write('\\n'); // the project's folder is the top of its repository
else process.stdout.write('1.0.0\\n');
`,
  { mode: 0o755 },
);
for (const tool of ['claude', 'codex', 'git', 'gh']) symlinkSync(join(stubs, 'stub.js'), join(stubs, tool));
const runInitWithStubs = (folder: string, ...args: string[]) =>
  spawnSync(process.execPath, [main, 'init', '--repo', 'AshuLab/carrier', '--author-profile', 'gh', '--reviewer-profile', 'gh', '--author', 'claude:sonnet', '--reviewer', 'codex:gpt-test', ...args], {
    cwd: dir,
    encoding: 'utf8',
    env: { ...process.env, CARRIER_HOME: folder, PATH: `${stubs}:${dirname(process.execPath)}:/usr/bin:/bin` },
  });

test('init --yes puts no JSON log line on the screen: the checks log to the Carrier folder instead', () => {
  const folder = join(dir, 'init-logs');
  const result = runInitWithStubs(folder, '--yes', '--out', join(dir, 'init-logs.json'));
  const lines = `${result.stdout}\n${result.stderr}`.split('\n');
  expect(lines.filter((line) => line.trimStart().startsWith('{'))).toEqual([]);
  expect(result.stdout).toContain('This is what will be saved'); // it did run the checks, and printed what it chose before
  expect(readFileSync(join(folder, 'engine', 'logs', 'orchestrator.log'), 'utf8')).toContain('Claude Code did not list its skills');
}, 30_000);

test('init that stops before Save, on a flag the machine refuses or a tool it lacks, leaves no Carrier folder behind: the log starts with the checks', () => {
  const refused = join(dir, 'init-refused');
  const result = runInitWithStubs(refused, '--yes', '--out', join(dir, 'refused.json'), '--author-failover', 'nosuch');
  expect([result.status, result.stderr]).toEqual([1, expect.stringContaining('--author-failover "nosuch"')]);
  expect(existsSync(refused)).toBe(false);

  const lacking = join(dir, 'init-lacking');
  const bare = spawnSync(process.execPath, [main, 'init', '--repo', 'AshuLab/carrier', '--yes', '--out', join(dir, 'lacking.json')], { cwd: dir, encoding: 'utf8', env: { ...process.env, CARRIER_HOME: lacking, PATH: dirname(process.execPath) } });
  expect([bare.status, bare.stderr]).toEqual([1, expect.stringContaining('Carrier needs these before it can run')]);
  expect(existsSync(lacking)).toBe(false);
}, 30_000);

test('init with no terminal and no --yes on a file that is already there exits 1 and says to use --yes or --out', () => {
  const folder = join(dir, 'init-there');
  mkdirSync(folder, { recursive: true });
  writeFileSync(join(folder, 'engine.json'), '{}');
  const result = runInitWithStubs(folder);
  expect([result.status, result.stderr]).toEqual([1, expect.stringContaining('already exists: pass --yes to replace it, or --out to write another file')]);
  expect(readFileSync(join(folder, 'engine.json'), 'utf8')).toBe('{}');
}, 30_000);

test.skipIf(!hasInitTools)('init with --lead-reviewer flags forwards them and configures the lead reviewer', () => {
  const out = join(dir, 'init-lead.json');
  addProjects(home, ['AshuLab/carrier']); // init ends in the doctor, which fails on a repo that is not a project
  const result = run(
    'init',
    '--repo', 'AshuLab/carrier',
    '--author-profile', 'forge:artanis-agent',
    '--reviewer-profile', 'gh',
    '--author', 'claude:sonnet',
    '--reviewer', 'codex:gpt-test',
    '--lead-reviewer', 'claude:opus',
    '--lead-reviewer-profile', 'gh',
    '--lead-reviewer-persona-name', 'Architect',
    '--lead-reviewer-persona-prompt', 'Be rigorous.',
    '--out', out,
    '--yes',
  );
  expect(result.status).toBe(0);
  const config = JSON.parse(readFileSync(out, 'utf8'));
  expect(config.agents.leadReviewer).toEqual({
    profile: 'gh',
    provider: 'claude',
    model: 'opus',
    effort: 'high',
    persona: { name: 'Architect', prompt: 'Be rigorous.' },
  });
}, 30_000);

test('doctor refuses an invalid config like the run command does', () => {
  const result = run('doctor', '--config', write('doctor-bad.json', { ...valid, orchestratorProfile: 'x' }));
  expect(result.status).toBe(1);
  expect(result.stderr).toContain('orchestratorProfile');
  expect(run('doctor').stderr).toContain('Usage: carrier doctor --config');
});

test('a repo with no project is refused by start with the reason, and the doctor still loads the config to report it', () => {
  home = withAccounts(join(dir, 'no-project'));
  rmSync(join(home, 'projects.json'));
  const config = write('no-project.json', valid);
  const started = run('start', '--config', config);
  expect([started.status, started.stderr]).toEqual([1, expect.stringContaining('AshuLab/carrier is not a project: add it as a project, then turn on its Carrier switch')]);
  const empty = join(dir, 'no-project-path');
  mkdirSync(empty);
  const doctor = spawnSync(process.execPath, [main, 'doctor', '--config', config, '--json'], { cwd: dir, encoding: 'utf8', env: { ...process.env, CARRIER_HOME: home, PATH: empty } });
  expect(JSON.parse(doctor.stdout)).toContainEqual(expect.objectContaining({ name: 'AshuLab/carrier is a project', status: 'fail', detailCode: 'doctor.notAProject' }));
  expect(existsSync(join(home, 'projects.json'))).toBe(false); // the engine only reads it
});

test('doctor --json prints only the checks as a JSON array on stdout and exits like the report: 1 when a check failed', () => {
  home = withAccounts(join(dir, 'doctor-json'));
  const config = write('doctor-json.json', valid);
  const empty = join(dir, 'empty-path'); // no which, no git: every installed check fails, and nothing reaches the network
  mkdirSync(empty);
  const env = { ...process.env, CARRIER_HOME: home, PATH: empty };
  const json = spawnSync(process.execPath, [main, 'doctor', '--config', config, '--json'], { cwd: dir, encoding: 'utf8', env });
  const checks = JSON.parse(json.stdout);
  expect(json.status).toBe(1);
  expect(checks).toContainEqual({ name: 'git installed', status: 'fail', detail: 'not found on PATH', detailCode: 'doctor.notOnPath', detailParams: {}, fix: expect.any(String), fixCode: 'doctor.fix.install', fixParams: { tool: 'git' } });
  const plain = spawnSync(process.execPath, [main, 'doctor', '--config', config], { cwd: dir, encoding: 'utf8', env });
  expect(plain.status).toBe(1);
  expect(plain.stdout).toContain('checks failed');
});

test('without --config the global file is used when it exists, and init is suggested when it does not', () => {
  home = join(dir, 'global');
  const missing = run('doctor');
  expect([missing.status, missing.stderr]).toEqual([2, expect.stringContaining(`No config at ${join(home, 'engine.json')}: run "carrier init"`)]);
  withAccounts(home);
  writeFileSync(join(home, 'engine.json'), JSON.stringify({ ...valid, orchestratorProfile: 'x' }));
  const found = run('doctor');
  expect([found.status, found.stderr]).toEqual([1, expect.stringContaining(`Invalid config ${join(home, 'engine.json')}`)]);
});

test.each([
  ['is not there', undefined, 'No config at'],
  ['is not valid JSON', '{ nope', 'Cannot read config'],
  ['does not pass the schema', '{"pollIntervalMinutes":-1}', 'Invalid config'],
])('start refuses an engine.json that %s, so it never detaches (the sessions service, by contrast, starts on it: host.test.ts)', (_name, text, message) => {
  home = withAccounts(join(dir, 'refuse'));
  rmSync(join(home, 'engine.json'), { force: true });
  if (text !== undefined) writeFileSync(join(home, 'engine.json'), text);
  const result = run('start');
  expect([result.status === 0, result.stdout, result.stderr]).toEqual([false, '', expect.stringContaining(message)]);
});

test('status prints the panel of the running carrier, plain when piped, and exits 0; with none running it says so and exits 1', async () => {
  home = withAccounts(join(dir, 'st'));
  const config = write('status.json', { ...valid, pollIntervalMinutes: 0.001, profiles: { a: { kind: 'forge', agent: 'artanis-agent' }, b: { kind: 'gh' } } });
  const none = run('status');
  expect([none.status, none.stdout, none.stderr]).toEqual([1, '', expect.stringMatching(/not running.*carrier start/)]);

  const child = spawn(process.execPath, [main, '--config', config], { cwd: dir, env: { ...process.env, CARRIER_HOME: home, PATH: `${bin}:${process.env.PATH}` }, stdio: 'ignore' });
  const closed = once(child, 'close');
  try {
    await vi.waitFor(() => expect(run('status').status).toBe(0), { timeout: 15_000 });
    const shown = run('status');
    expect(shown.stdout).toContain('CARRIER');
    expect(shown.stdout).toContain('Slots');
    expect(shown.stdout).not.toContain('\x1b[');
  } finally {
    child.kill('SIGINT');
  }
  await closed;
});

test('watch prints plain lines when piped and leaves on Ctrl+C with Carrier still running; with none running it says so and exits 1; when the Carrier stops it says so and exits 1', async () => {
  home = withAccounts(join(dir, 'w'));
  const config = write('watch.json', { ...valid, pollIntervalMinutes: 0.001, profiles: { a: { kind: 'forge', agent: 'artanis-agent' }, b: { kind: 'gh' } } });
  const began = Date.now();
  const none = run('watch');
  expect([none.status, none.stdout, none.stderr]).toEqual([1, '', expect.stringMatching(/not running.*carrier start/)]);
  expect(Date.now() - began).toBeLessThan(5000);

  const carrier = spawn(process.execPath, [main, '--config', config], { cwd: dir, env: { ...process.env, CARRIER_HOME: home, PATH: `${bin}:${process.env.PATH}` }, stdio: 'ignore' });
  const carrierClosed = once(carrier, 'close');
  const watch = () => {
    const child = spawn(process.execPath, [main, 'watch'], { cwd: dir, env: { ...process.env, CARRIER_HOME: home }, stdio: ['ignore', 'pipe', 'pipe'] });
    const seen = { stdout: '', stderr: '' };
    child.stdout.on('data', (chunk) => (seen.stdout += chunk));
    child.stderr.on('data', (chunk) => (seen.stderr += chunk));
    return { child, seen, closed: once(child, 'close') };
  };
  try {
    await vi.waitFor(() => expect(run('status').status).toBe(0), { timeout: 15_000 });

    const leaving = watch();
    await vi.waitFor(() => expect(leaving.seen.stdout).toContain('slots 0/3'), { timeout: 15_000 });
    expect(leaving.seen.stdout).not.toContain('\x1b[');
    leaving.child.kill('SIGINT');
    expect((await leaving.closed)[0]).toBe(0);
    expect(run('status').status).toBe(0); // leaving did not stop it

    const watching = watch();
    await vi.waitFor(() => expect(watching.seen.stdout).toContain('slots 0/3'), { timeout: 15_000 });
    carrier.kill('SIGINT');
    expect((await watching.closed)[0]).toBe(1);
    expect(watching.seen.stderr).toBe('Carrier stopped.\n');
  } finally {
    carrier.kill('SIGINT');
  }
  await carrierClosed;
});

test('reload against a carrier that does not list it says it is too old, and exits 1', async () => {
  home = withAccounts(join(dir, 'ol'));
  mkdirSync(join(home, 'engine', 'state'), { recursive: true });
  const server = createServer((socket) => socket.end(`${JSON.stringify({ event: 'hello', protocol: 1, pid: 1, startedAt: 1, version: '0.1.0', capabilities: [] })}\n`));
  await new Promise<void>((resolve) => server.listen(join(home, 'engine', 'state', 'control.sock'), resolve));
  try {
    const result = await new Promise<{ status: number | null; stdout: string; stderr: string }>((resolve) => {
      const child = spawn(process.execPath, [main, 'reload'], { cwd: dir, env: { ...process.env, CARRIER_HOME: home }, stdio: ['ignore', 'pipe', 'pipe'] });
      let stdout = '';
      let stderr = '';
      child.stdout.on('data', (chunk) => (stdout += chunk));
      child.stderr.on('data', (chunk) => (stderr += chunk));
      child.on('close', (status) => resolve({ status, stdout, stderr }));
    });
    expect([result.status, result.stdout, result.stderr]).toEqual([1, '', 'The running Carrier is too old to reload: restart it to apply the settings.\n']);
  } finally {
    server.close();
  }
});

test('status against a carrier that speaks another protocol exits 2 naming both', async () => {
  home = withAccounts(join(dir, 'sp'));
  mkdirSync(join(home, 'engine', 'state'), { recursive: true });
  const server = createServer((socket) => socket.end(`${JSON.stringify({ event: 'hello', protocol: 2, pid: 1, startedAt: 1, version: '9.0.0', capabilities: [] })}\n`));
  await new Promise<void>((resolve) => server.listen(join(home, 'engine', 'state', 'control.sock'), resolve));
  try {
    const result = await new Promise<{ status: number | null; stderr: string }>((resolve) => {
      const child = spawn(process.execPath, [main, 'status'], { cwd: dir, env: { ...process.env, CARRIER_HOME: home }, stdio: ['ignore', 'ignore', 'pipe'] });
      let stderr = '';
      child.stderr.on('data', (chunk) => (stderr += chunk));
      child.on('close', (status) => resolve({ status, stderr }));
    });
    expect(result.status).toBe(2);
    expect(result.stderr).toMatch(/protocol 1.*protocol 2/);
  } finally {
    server.close();
  }
});

test('pause, resume, check and stop act on a running Carrier; a second stop and the others without one say so', async () => {
  home = withAccounts(join(dir, 's')); // short: a socket path holds 103 bytes on macOS
  const config = write('control.json', { ...valid, profiles: { a: { kind: 'forge', agent: 'artanis-agent' }, b: { kind: 'gh' } } });
  const socket = join(home, 'engine', 'state', 'control.sock');
  const control = (command: string) => run(command);

  // none running yet
  for (const command of ['pause', 'resume', 'check', 'reload']) {
    const result = control(command);
    expect([result.status, result.stdout, result.stderr]).toEqual([1, '', 'Carrier is not running\n']);
  }

  const child = spawn(process.execPath, [main, '--config', config], { cwd: dir, env: { ...process.env, CARRIER_HOME: home, PATH: `${bin}:${process.env.PATH}` }, stdio: 'ignore' });
  const closed = once(child, 'close');
  try {
    await vi.waitFor(() => expect(existsSync(socket)).toBe(true), { timeout: 15_000 });
    const paused = async () => {
      const client = await connectControl(socket);
      try {
        return ((await client.request('snapshot')) as { paused: boolean }).paused;
      } finally {
        client.close();
      }
    };
    expect(await paused()).toBe(false);
    expect(control('pause')).toMatchObject({ status: 0, stdout: 'Intake paused\n', stderr: '' });
    await vi.waitFor(async () => expect(await paused()).toBe(true));
    expect(control('resume')).toMatchObject({ status: 0, stdout: 'Intake resumed\n', stderr: '' });
    await vi.waitFor(async () => expect(await paused()).toBe(false));
    expect(control('check')).toMatchObject({ status: 0, stdout: 'Checking GitHub now\n', stderr: '' });

    // a reload reads the file again: confirmed when it is valid, the problem with its key and exit 1 when it is not
    const snapshot = async () => {
      const client = await connectControl(socket);
      try {
        return ((await client.request('snapshot')) as { engine: { pollIntervalMs: number } }).engine.pollIntervalMs;
      } finally {
        client.close();
      }
    };
    write('control.json', { ...valid, pollIntervalMinutes: 9, profiles: { a: { kind: 'forge', agent: 'artanis-agent' }, b: { kind: 'gh' } } });
    expect(control('reload')).toMatchObject({ status: 0, stdout: 'Reloaded\n', stderr: '' });
    expect(await snapshot()).toBe(9 * 60_000);
    write('control.json', { ...valid, pollIntervalMinutes: 'soon', profiles: { a: { kind: 'forge', agent: 'artanis-agent' }, b: { kind: 'gh' } } });
    const refused = control('reload');
    expect([refused.status, refused.stdout]).toEqual([1, '']);
    expect(refused.stderr).toContain('pollIntervalMinutes');
    expect(await snapshot()).toBe(9 * 60_000);

    expect(control('stop')).toMatchObject({ status: 0, stdout: 'Carrier stopped\n', stderr: '' });
    expect(existsSync(socket)).toBe(false);
    expect(child.exitCode === null ? (await closed)[0] : child.exitCode).toBe(0);
  } finally {
    child.kill('SIGINT');
  }
  expect(control('stop')).toMatchObject({ status: 0, stdout: 'Carrier is not running\n', stderr: '' });
});

test('a Carrier that speaks another protocol makes the commands exit 2', async () => {
  home = withAccounts(join(dir, 'p'));
  mkdirSync(join(home, 'engine', 'state'), { recursive: true });
  const server = createServer((connection) => connection.write(`${JSON.stringify({ event: 'hello', protocol: 2 })}\n`));
  await new Promise<void>((resolve) => server.listen(join(home, 'engine', 'state', 'control.sock'), resolve));
  try {
    const result = await new Promise<{ status: number | null; stderr: string }>((resolve) => {
      const child = spawn(process.execPath, [main, 'pause'], { cwd: dir, env: { ...process.env, CARRIER_HOME: home }, stdio: ['ignore', 'ignore', 'pipe'] });
      let stderr = '';
      child.stderr.on('data', (chunk) => (stderr += chunk));
      child.on('close', (status) => resolve({ status, stderr }));
    });
    expect(result.status).toBe(2);
    expect(result.stderr).toContain('protocol');
  } finally {
    server.close();
  }
});

// A stand-in for a running Carrier in the folder `home`: says hello, records every request and answers `reply(request)`; `ok` is the answer, an Error refuses it.
async function fakeCarrier(home: string, { capabilities = ['resumeEpic'], reply = (): unknown => undefined }: { capabilities?: string[]; reply?: (request: any) => unknown } = {}) {
  mkdirSync(join(home, 'engine', 'state'), { recursive: true });
  const requests: any[] = [];
  const server = createServer((connection) => {
    connection.write(`${JSON.stringify({ event: 'hello', protocol: 1, pid: 1, startedAt: 0, version: 'x', capabilities })}\n`);
    connection.on('data', (chunk) => {
      for (const line of String(chunk).split('\n').filter(Boolean)) {
        const request = JSON.parse(line);
        requests.push(request);
        const answer = reply(request);
        connection.write(`${JSON.stringify(answer instanceof Error ? { id: request.id, ok: false, error: answer.message, code: (answer as Error & { code?: string }).code, params: {} } : { id: request.id, ok: true, data: answer })}\n`);
      }
    });
  });
  await new Promise<void>((resolve) => server.listen(join(home, 'engine', 'state', 'control.sock'), resolve));
  return { requests, close: () => server.close() };
}
// Not spawnSync: the fake Carrier answers from this process.
const runAsync = (...args: string[]) =>
  new Promise<{ status: number | null; stdout: string; stderr: string }>((resolve) => {
    const child = spawn(process.execPath, [main, ...args], { cwd: dir, env: { ...process.env, CARRIER_HOME: home }, stdio: ['ignore', 'pipe', 'pipe'] });
    let stdout = '';
    let stderr = '';
    child.stdout.on('data', (chunk) => (stdout += chunk));
    child.stderr.on('data', (chunk) => (stderr += chunk));
    child.on('close', (status) => resolve({ status, stdout, stderr }));
  });

test('restart asks a running Carrier to resume the epic on the options named, prints one line and exits 0', async () => {
  home = withAccounts(join(dir, 'r1'));
  const carrier = await fakeCarrier(home);
  try {
    expect(await runAsync('restart', 'AshuLab/carrier#5', '--author', 'codex')).toEqual({ status: 0, stdout: 'Restarting AshuLab/carrier#5…\nRestarted AshuLab/carrier#5\n', stderr: '' });
    expect(await runAsync('restart', 'AshuLab/carrier#6', '--reviewer', 'claude', '--author', 'claude')).toMatchObject({ status: 0, stdout: 'Restarting AshuLab/carrier#6…\nRestarted AshuLab/carrier#6\n' });
    // without flags and without a terminal each role keeps its option: neither is sent
    expect(await runAsync('restart', 'AshuLab/carrier#7')).toMatchObject({ status: 0, stdout: 'Restarting AshuLab/carrier#7…\nRestarted AshuLab/carrier#7\n' });
    expect(carrier.requests.map(({ id, ...request }) => request)).toEqual([
      { cmd: 'resumeEpic', repo: 'AshuLab/carrier', issue: 5, author: 'codex' },
      { cmd: 'resumeEpic', repo: 'AshuLab/carrier', issue: 6, author: 'claude', reviewer: 'claude' },
      { cmd: 'resumeEpic', repo: 'AshuLab/carrier', issue: 7 },
    ]);
  } finally {
    carrier.close();
  }
});

test.each([
  ['epic.unknown', 'Carrier does not know AshuLab/carrier#5. Use the owner/repo#issue that carrier status shows.'],
  ['resume.notStopped', 'AshuLab/carrier#5 is not stopped, so there is nothing to restart.'],
  ['github.unavailable', 'GitHub did not answer, so nothing changed. Try again in a moment.'],
  ['resume.didNotRestart', 'The ready label is back on the issue, but the epic did not start within 30 seconds. The next check will take it.'],
  ['resume.optionUnknown', 'That account is not declared in providers.json. Use a name declared there.'],
  ['internal error', 'Carrier refused: internal error'],
])('restart refused with the code %s says what it means and exits 1', async (code, words) => {
  home = withAccounts(join(dir, 'r2'));
  const carrier = await fakeCarrier(home, { reply: () => Object.assign(new Error('internal error'), { code }) });
  try {
    const result = await runAsync('restart', 'AshuLab/carrier#5');
    expect([result.status, result.stdout, result.stderr]).toEqual([1, 'Restarting AshuLab/carrier#5…\n', `${words}\n`]);
  } finally {
    carrier.close();
  }
});

test('restart without a Carrier running says so and exits 1; against another protocol it exits 2', async () => {
  home = withAccounts(join(dir, 'r4'));
  expect(await runAsync('restart', 'AshuLab/carrier#5')).toEqual({ status: 1, stdout: '', stderr: 'Carrier is not running\n' });

  home = withAccounts(join(dir, 'r5'));
  mkdirSync(join(home, 'engine', 'state'), { recursive: true });
  const server = createServer((connection) => connection.write(`${JSON.stringify({ event: 'hello', protocol: 2 })}\n`));
  await new Promise<void>((resolve) => server.listen(join(home, 'engine', 'state', 'control.sock'), resolve));
  try {
    const result = await runAsync('restart', 'AshuLab/carrier#5');
    expect(result.status).toBe(2);
    expect(result.stderr).toContain('protocol');
  } finally {
    server.close();
  }
});

test('restart with an argument that is not owner/name#N is a usage error and sends nothing to Carrier', async () => {
  home = withAccounts(join(dir, 'r6'));
  const carrier = await fakeCarrier(home);
  try {
    for (const args of [['restart'], ['restart', 'AshuLab/carrier'], ['restart', 'AshuLab/carrier#0'], ['restart', 'carrier#5']]) {
      const result = await runAsync(...args);
      expect([result.status, result.stdout, result.stderr]).toEqual([2, '', expect.stringContaining('owner/name#N')]);
    }
    expect(carrier.requests).toEqual([]);
  } finally {
    carrier.close();
  }
});

// `start` leaves a Carrier behind on purpose, so each test registers what it started and the afterAll below stops it.
const started: number[] = [];
const alive = (pid: number) => {
  try {
    process.kill(pid, 0);
    return true;
  } catch {
    return false;
  }
};
afterAll(() => {
  for (const pid of started) if (alive(pid)) process.kill(pid, 'SIGINT');
});
const start = (config: string) => spawnSync(process.execPath, [main, 'start', '--config', config], { cwd: dir, encoding: 'utf8', env: { ...process.env, CARRIER_HOME: home, PATH: `${bin}:${process.env.PATH}` } });
const pidOf = (stdout: string) => Number(/pid (\d+)/.exec(stdout)?.[1]);

test('start returns once Carrier answers on its socket and leaves it running without the terminal', async () => {
  home = withAccounts(join(dir, 's1'));
  const config = write('start.json', { ...valid, pollIntervalMinutes: 0.001, profiles: { a: { kind: 'forge', agent: 'artanis-agent' }, b: { kind: 'gh' } } });
  const began = Date.now();
  const first = start(config);
  const pid = pidOf(first.stdout);
  started.push(pid);
  const log = join(home, 'engine', 'logs', 'start.log');
  expect([first.status, first.stderr]).toEqual([0, '']);
  expect(Date.now() - began).toBeLessThan(15_000);
  expect(first.stdout).toContain(log);
  expect(alive(pid)).toBe(true); // `start` has returned and its own process is gone
  const client = await connectControl(join(home, 'engine', 'state', 'control.sock'));
  expect(client.hello.pid).toBe(pid);
  client.close();
  await vi.waitFor(() => expect(readFileSync(log, 'utf8')).toContain('slots 0/3'), { timeout: 15_000 }); // what the engine wrote

  const second = start(config);
  expect([second.status, second.stderr, second.stdout]).toEqual([0, '', expect.stringContaining(`already running (pid ${pid})`)]);
  expect(readFileSync(log, 'utf8')).toContain('slots 0/3'); // the second start did not replace the log

  process.kill(pid, 'SIGINT');
  await vi.waitFor(() => expect(alive(pid)).toBe(false), { timeout: 15_000 });
});

test('a start that cannot come up prints the end of the log and exits 1 as soon as the child is gone', () => {
  home = withAccounts(join(dir, 's2'));
  mkdirSync(join(home, 'engine', 'state', 'carrier.db'), { recursive: true }); // the engine cannot open a database that is a folder
  const began = Date.now();
  const result = start(write('start-bad.json', valid));
  expect(result.status).toBe(1);
  expect(Date.now() - began).toBeLessThan(10_000);
  expect(result.stderr).toContain('Carrier exited before it was ready');
  expect(result.stderr).toContain('carrier failed to start');
  expect(result.stderr).toContain(join(home, 'engine', 'logs', 'start.log'));
});

test('--help lists chat and sessions-host, and neither takes --config', () => {
  const out = run('--help').stdout;
  expect(out).toContain('carrier chat ');
  expect(out).toContain('carrier sessions-host');
  for (const line of out.split('\n').filter((l) => l.includes('carrier chat'))) expect(line).not.toContain('--config');
});

test('--help lists usage, which takes no --config; a bad --days or --source is refused before any host is started', () => {
  expect(run('--help').stdout).toContain('carrier usage ');
  const folder = mkdtempSync(join(tmpdir(), 'cm-'));
  try {
    const withConfig = chatRun(folder, 'usage', '--config', join(dir, 'ok.json'));
    expect(withConfig.status).toBe(2);
    expect(withConfig.stderr).toContain('takes no --config');
    for (const flag of [['--days', '10'], ['--source', 'cli'], ['--provider', 'gemini']]) {
      const refused = chatRun(folder, 'usage', ...flag);
      expect(refused.status).toBe(2);
      expect(refused.stderr).toContain(`${flag[0]} is one of`);
    }
    expect(existsSync(join(folder, 'sessions'))).toBe(false); // no host was started
  } finally {
    rmSync(folder, { recursive: true, force: true });
  }
});

test('--version prints the package version, the one the hello carries, with no config', () => {
  const { version } = JSON.parse(readFileSync(join(import.meta.dirname, '../../../package.json'), 'utf8'));
  const result = run('--version');
  expect(result.status).toBe(0);
  expect(result.stdout).toBe(`${version}\n`);
  expect(result.stderr).toBe('');
  expect(run('-v').stdout).toBe(`${version}\n`);
  expect(run('--help').stdout).toContain('--version');
});

// the sessions service needs only the Carrier folder: no engine config exists in these, and the folder is short because a socket path holds 103 bytes on macOS.
const chatRun = (folder: string, ...args: string[]) => spawnSync(process.execPath, [main, ...args], { cwd: dir, encoding: 'utf8', env: { ...process.env, CARRIER_HOME: folder } });

test('chat --list starts a real detached host from the Carrier folder alone, a second one starts no other, an engine in the same folder keeps running, and chat --stop ends only the host', async () => {
  const folder = mkdtempSync(join(tmpdir(), 'cm-'));
  const socket = join(folder, 'sessions', 'state', 'sessions.sock');
  const engine = acquireLock(join(folder, 'engine', 'state')); // an engine holding its lock in the same folder
  expect(engine.ok).toBe(true);
  try {
    const first = chatRun(folder, 'chat', '--list');
    expect(first.stdout).toBe('No chat sessions.\n');
    expect(chatRun(folder, 'chat', '--list').stdout).toBe('No chat sessions.\n');
    expect(existsSync(socket)).toBe(true);
    expect(existsSync(join(folder, 'sessions', 'logs', 'sessions-host.log'))).toBe(true);
    expect(processName((await pidAt(socket))!)).toBe('carrier-sessions-host'); // not `node`
    expect(chatRun(folder, 'chat', '--stop').stdout).toBe('Sessions service stopped\n');
    expect(existsSync(socket)).toBe(false);
    expect(chatRun(folder, 'chat', '--stop').stdout).toBe('No sessions service is running\n');
    expect(readdirSync(folder).sort()).toEqual(['engine', 'sessions']); // nothing outside the folder's own subfolders
  } finally {
    chatRun(folder, 'chat', '--stop');
    if (engine.ok) engine.release();
    rmSync(folder, { recursive: true, force: true });
  }
}, 30_000);

test('chat and sessions-host take no --config, and a sessions.json that is wrong stops sessions-host with the file and the key, and no socket', () => {
  const folder = mkdtempSync(join(tmpdir(), 'cm-'));
  try {
    for (const command of ['chat', 'sessions-host']) {
      const refused = chatRun(folder, command, '--list', '--config', join(dir, 'ok.json'));
      expect(refused.status).toBe(2);
      expect(refused.stderr).toContain('takes no --config');
    }
    mkdirSync(join(folder, 'sessions'));
    writeFileSync(join(folder, 'sessions.json'), JSON.stringify({ githubCallTimeoutSeconds: 0 }));
    const bad = chatRun(folder, 'sessions-host');
    expect(bad.status).toBe(1);
    expect(bad.stderr).toContain(join(folder, 'sessions.json'));
    expect(bad.stderr).toContain('githubCallTimeoutSeconds');
    expect(existsSync(join(folder, 'sessions', 'state'))).toBe(false);
    const listed = chatRun(folder, 'chat', '--list'); // a client that starts the host shows why it did not come up
    expect(listed.status).toBe(1);
    expect(listed.stderr).toContain('githubCallTimeoutSeconds');
  } finally {
    rmSync(folder, { recursive: true, force: true });
  }
}, 30_000);

test('init refuses --config, with and without --yes, writes nothing and says init writes with --out', () => {
  home = join(dir, 'init-config-home'); // no folder: a write would make one
  for (const args of [['init', '--config', join(dir, 'x.json')], ['init', '--config', join(dir, 'x.json'), '--yes']]) {
    const result = run(...args);
    expect([result.status, result.stderr]).toEqual([2, expect.stringContaining('carrier init takes no --config: it writes the config with --out')]);
    expect(existsSync(join(dir, 'x.json'))).toBe(false);
    expect(existsSync(home)).toBe(false);
  }
});
