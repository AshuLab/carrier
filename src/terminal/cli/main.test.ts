import { spawn, spawnSync } from 'node:child_process';
import { once } from 'node:events';
import { existsSync, mkdirSync, mkdtempSync, readdirSync, readFileSync, realpathSync, rmSync, symlinkSync, writeFileSync } from 'node:fs';
import { createServer } from 'node:net';
import { tmpdir } from 'node:os';
import { dirname, join } from 'node:path';
import { afterAll, expect, test, vi } from 'vitest';
import { addProjects, underBun } from '../../config/testing.ts';
import { acquireLock } from '../../storage/lock.ts';
import { connectControl } from './control-client.ts';
import { pidAt } from './detached.ts';

// Most tests here run the real command in another process: on a machine busy with other work that takes far longer than usual.
vi.setConfig({ testTimeout: 120_000 });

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

test.skipIf(underBun)('a valid config starts the engine over Forge, shows the panel as plain lines, and Ctrl+C stops it cleanly', async () => {
  home = withAccounts(join(dir, 'run'));
  writeFileSync(calls, ''); // the log is shared by the tests of this file: the first call here is the first one of this engine
  const config = write('ok.json', { ...valid, pollIntervalMinutes: 0.001, logLevel: 'debug', profiles: { a: { kind: 'forge', agent: 'artanis-agent' }, b: { kind: 'gh' } } });
  const child = spawn(process.execPath, [main, '--config', config], { cwd: dir, env: { ...process.env, CARRIER_HOME: home, PATH: `${bin}:${process.env.PATH}` }, stdio: ['ignore', 'pipe', 'pipe'] });
  let stdout = '';
  let stderr = '';
  child.stdout.on('data', (chunk) => (stdout += chunk));
  child.stderr.on('data', (chunk) => (stderr += chunk));
  const closed = once(child, 'close');
  try {
    // The engine reached GitHub as the orchestrator's profile, from the project's folder, which the repo's project points at.
    // the log is shared with any Carrier another test left running: only the calls made from this one's project folder count
    const project = realpathSync(join(home, 'projects', 'AshuLab', 'carrier'));
    const ownCalls = () => readFileSync(calls, 'utf8').trim().split('\n').filter(Boolean).map((line) => JSON.parse(line)).filter((call) => realpathSync(call.cwd) === project);
    await vi.waitFor(() => expect(ownCalls().length).toBeGreaterThan(0), { timeout: 15_000 });
    const [first] = ownCalls();
    expect(first.args.slice(0, 4)).toEqual(['gh', 'artanis-agent', 'api', '-i']);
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

test('invalid config lists every error and exits non-zero', () => {
  const result = run('--config', write('bad.json', { ...valid, limits: { maxConcurrentEpics: 0 }, orchestratorProfile: 'x' }));
  expect(result.status).not.toBe(0);
  expect(result.stdout).toBe('');
  expect(result.stderr).toContain('limits.maxConcurrentEpics');
  expect(result.stderr).toContain('orchestratorProfile');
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

test.skipIf(underBun)('init --yes puts no JSON log line on the screen: the checks log to the Carrier folder instead', () => {
  const folder = join(dir, 'init-logs');
  const result = runInitWithStubs(folder, '--yes', '--out', join(dir, 'init-logs.json'));
  const lines = `${result.stdout}\n${result.stderr}`.split('\n');
  expect(lines.filter((line) => line.trimStart().startsWith('{'))).toEqual([]);
  expect(result.stdout).toContain('This is what will be saved'); // it did run the checks, and printed what it chose before
  expect(readFileSync(join(folder, 'engine', 'logs', 'orchestrator.log'), 'utf8')).toContain('Claude Code did not list its skills');
}, 30_000);

test('reload against a carrier that does not list it says it is too old, and exits 1', async () => {
  home = withAccounts(join(dir, 'ol'));
  mkdirSync(join(home, 'engine', 'state'), { recursive: true });
  const server = createServer((socket) => socket.end(`${JSON.stringify({ event: 'hello', protocol: 2, pid: 1, startedAt: 1, version: '0.1.0', capabilities: [] })}\n`));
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
  const server = createServer((socket) => socket.end(`${JSON.stringify({ event: 'hello', protocol: 3, pid: 1, startedAt: 1, version: '9.0.0', capabilities: [] })}\n`));
  await new Promise<void>((resolve) => server.listen(join(home, 'engine', 'state', 'control.sock'), resolve));
  try {
    const result = await new Promise<{ status: number | null; stderr: string }>((resolve) => {
      const child = spawn(process.execPath, [main, 'status'], { cwd: dir, env: { ...process.env, CARRIER_HOME: home }, stdio: ['ignore', 'ignore', 'pipe'] });
      let stderr = '';
      child.stderr.on('data', (chunk) => (stderr += chunk));
      child.on('close', (status) => resolve({ status, stderr }));
    });
    expect(result.status).toBe(2);
    expect(result.stderr).toMatch(/is newer than this carrier \(protocol 3, this carrier speaks 2\)/);
  } finally {
    server.close();
  }
});
test('a Carrier that speaks another protocol makes the commands exit 2', async () => {
  home = withAccounts(join(dir, 'p'));
  mkdirSync(join(home, 'engine', 'state'), { recursive: true });
  const server = createServer((connection) => connection.write(`${JSON.stringify({ event: 'hello', protocol: 3 })}\n`));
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

test('restart without a Carrier running says so and exits 1', async () => {
  home = withAccounts(join(dir, 'r4'));
  expect(await runAsync('restart', 'AshuLab/carrier#5')).toEqual({ status: 1, stdout: '', stderr: 'Carrier is not running\n' });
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
  const first = start(config);
  const pid = pidOf(first.stdout);
  started.push(pid);
  const log = join(home, 'engine', 'logs', 'start.log');
  expect([first.status, first.stderr]).toEqual([0, '']);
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

test('a start that cannot come up prints the end of the log and exits 1 once the child is gone', () => {
  home = withAccounts(join(dir, 's2'));
  mkdirSync(join(home, 'engine', 'state', 'carrier.db'), { recursive: true }); // the engine cannot open a database that is a folder
  const result = start(write('start-bad.json', valid));
  expect(result.status).toBe(1);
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

test.skipIf(underBun)('chat --list starts a real detached host from the Carrier folder alone, a second one starts no other, an engine in the same folder keeps running, and chat --stop ends only the host', async () => {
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
