import { chmodSync, existsSync, mkdirSync, mkdtempSync, readFileSync, realpathSync, rmSync, symlinkSync, writeFileSync } from 'node:fs';
import { tmpdir } from 'node:os';
import { join } from 'node:path';
import { afterEach, beforeEach, expect, test, vi } from 'vitest';
import { FakeClock } from '../orchestration/fake.ts';
import { connectControl } from '../terminal/cli/control-client.ts';
import { LOCK_WORDS } from '../execution/git-lock.ts';
import { FakeChatRunner, FakeGit, fakeProjects } from './fake.ts';
import { retryingOnLock } from './git.ts';
import { startSessionsHost } from './host.ts';
import { createProject, createProjects } from './projects.ts';
import { ChatRefused } from './runner.ts';
import { underBun } from '../config/testing.ts';

// The clone engine behind `cloneProject` (`cloneRepo` of `createProjects`) and the folder `newProject` makes, with a fake git and a fake `gh` token; the requests of the socket are further down.
let root: string;
let stops: (() => Promise<void>)[];
let git: FakeGit;
let token: () => Promise<string>;
const sessionsJson = () => join(root, 'sessions.json');
const writeConfig = (chat: object = {}) => writeFileSync(sessionsJson(), JSON.stringify(chat));
beforeEach(() => {
  root = mkdtempSync(join(tmpdir(), 'pr-')); // short: a socket path holds 103 bytes on macOS
  vi.stubEnv('CARRIER_HOME', root);
  stops = [];
  hosted = false;
  git = new FakeGit();
  token = async () => 'ghp_secrettoken';
  writeConfig();
});
afterEach(async () => {
  for (const stop of stops) await stop();
  rmSync(root, { recursive: true, force: true });
  vi.unstubAllEnvs();
});

/** The engine `cloneProject` runs on, shared by every `engineClient` as the host's is. */
let engine: ReturnType<typeof createProjects>;
beforeEach(() => void (engine = createProjects({ git, clock: new FakeClock(), token: () => token(), github: { repos: async () => ({ repos: [], hasMore: false }), login: async () => 'me', branches: async () => ({ default: 'main', branches: ['main'], hasMore: false }) } })));
/** One who asks the engine to clone, as a request on a connection did: closing it aborts what it waits for. */
function engineClient() {
  const gone = new AbortController();
  return {
    request: (cmd: 'cloneRepo' | 'createProject', fields: { repo?: string; name?: string }) => (cmd === 'cloneRepo' ? engine.cloneRepo({ repo: fields.repo! }, gone.signal) : createProject(git, fields.name!)),
    close: () => gone.abort(),
  };
}

let hosted = false;
async function connect() {
  if (hosted === false) await start();
  return connectControl(join(root, 'sessions', 'state', 'sessions.sock'));
}
async function start() {
  hosted = true;
  const started = await startSessionsHost({ installLogging: () => {}, clock: new FakeClock(), exit: vi.fn(), signals: false, runners: { claude: new FakeChatRunner() }, git, token: () => token(), binaryFound: () => true });
  stops.push(started.stop);
}
const projects = () => join(root, 'projects');
const clones = () => git.calls.filter((call) => call.args[0] === 'clone');

test('the token reaches git in the environment and in no argument, and a failure never tells what git said', async () => {
  const client = engineClient();
  git.failures.set(`clone -- https://github.com/acme/app.git ${join(projects(), 'acme', 'app')}`, { ok: false, code: 128, stderr: 'fatal: unable to access https://x:ghp_secrettoken@github.com/acme/app.git/' });
  const error = await client.request('cloneRepo', { repo: 'acme/app' }).catch((e: Error) => e.message);
  expect(error).not.toContain('ghp_secrettoken');
  expect(error).toBe('GitHub could not be reached; check the network connection');
  const [call] = clones();
  expect(JSON.stringify(call!.args)).not.toContain('secrettoken');
  expect(call!.env).toMatchObject({ GIT_CONFIG_COUNT: '1', GIT_CONFIG_KEY_0: 'http.extraHeader' });
  expect(call!.env!.GIT_CONFIG_VALUE_0).toBe(`Authorization: Basic ${Buffer.from('x-access-token:ghp_secrettoken').toString('base64')}`);
  client.close();
});

test('a repository already there (a .git whose origin is it) is fetched, with the token and the limit, and the reply says so', async () => {
  const dest = join(projects(), 'acme', 'app');
  mkdirSync(join(dest, '.git'), { recursive: true });
  git.repos.set(dest, { head: 'main', branches: ['main'], origin: 'git@github.com:Acme/App.git' });
  const client = engineClient();
  expect(await client.request('cloneRepo', { repo: 'acme/app' })).toEqual({ folder: dest, repo: 'acme/app', fetched: true });
  expect(clones()).toHaveLength(0);
  const fetch = git.calls.find((call) => call.args[0] === 'fetch')!;
  expect(fetch).toMatchObject({ folder: dest, args: ['fetch', 'origin', '--prune'], timeoutMs: 600_000 });
  expect(fetch.env!.GIT_CONFIG_COUNT).toBe('1');
  client.close();
});

test('a repository already there whose origin is an ssh alias of GitHub is fetched too, and one whose alias goes elsewhere is not', async () => {
  const dest = join(projects(), 'acme', 'app');
  mkdirSync(join(dest, '.git'), { recursive: true });
  git.sshHosts = { 'github.com-emu': 'github.com', 'gitlab-me': 'gitlab.com' };
  git.repos.set(dest, { head: 'main', branches: ['main'], origin: 'git@github.com-emu:Acme/App.git' });
  const client = engineClient();
  expect(await client.request('cloneRepo', { repo: 'acme/app' })).toEqual({ folder: dest, repo: 'acme/app', fetched: true });
  expect(clones()).toHaveLength(0);
  git.repos.set(dest, { head: 'main', branches: ['main'], origin: 'git@gitlab-me:acme/app.git' });
  await expect(client.request('cloneRepo', { repo: 'acme/app' })).rejects.toThrow('not a clone of acme/app');
  client.close();
});

test('anything else at the path stops the request with a reason and is left untouched', async () => {
  const dest = join(projects(), 'acme', 'app');
  mkdirSync(dest, { recursive: true });
  writeFileSync(join(dest, 'mine.txt'), 'mine');
  const client = engineClient();
  await expect(client.request('cloneRepo', { repo: 'acme/app' })).rejects.toThrow('not a clone of acme/app');
  mkdirSync(join(dest, '.git'));
  git.repos.set(dest, { head: 'main', branches: ['main'], origin: 'https://github.com/acme/other.git' });
  await expect(client.request('cloneRepo', { repo: 'acme/app' })).rejects.toThrow('not a clone of acme/app');
  git.repos.set(dest, { head: 'main', branches: ['main'] }); // no origin
  await expect(client.request('cloneRepo', { repo: 'acme/app' })).rejects.toThrow('not a clone of acme/app');
  expect(existsSync(join(dest, 'mine.txt'))).toBe(true);
  expect(git.calls.filter((call) => ['clone', 'fetch'].includes(call.args[0]!))).toHaveLength(0);
  client.close();
});

test('a repo that is empty, has a .. part or has more or fewer than two parts never reaches git', async () => {
  const client = engineClient();
  for (const repo of ['', '../x', 'a/..', 'a/b/c', 'solo', '/a', 'a//b']) await expect(client.request('cloneRepo', { repo } as never)).rejects.toThrow('is not a repository');
  expect(git.calls).toHaveLength(0);
  client.close();
});

test.each([
  ['no network', { ok: false, code: 128, stderr: 'fatal: Could not resolve host: github.com' }, 'GitHub could not be reached; check the network connection'],
] as const)('%s comes back as its own sentence and leaves nothing behind', async (_name, failure, sentence) => {
  const client = engineClient();
  git.failures.set(`clone -- https://github.com/acme/app.git ${join(projects(), 'acme', 'app')}`, failure);
  await expect(client.request('cloneRepo', { repo: 'acme/app' })).rejects.toThrow(new RegExp(`^${sentence}$`));
  expect(existsSync(join(projects(), 'acme', 'app'))).toBe(false);
  client.close();
});

test('a failed fetch keeps the clone and says so in words', async () => {
  const dest = join(projects(), 'acme', 'app');
  mkdirSync(join(dest, '.git'), { recursive: true });
  git.repos.set(dest, { head: 'main', branches: ['main'], origin: 'https://github.com/acme/app.git' });
  git.failures.set('fetch origin --prune', { ok: false, code: null, timedOut: true, stderr: 'git took too long' });
  const client = engineClient();
  await expect(client.request('cloneRepo', { repo: 'acme/app' })).rejects.toThrow('The fetch took more than ten minutes and was stopped');
  expect(existsSync(join(dest, '.git'))).toBe(true);
  client.close();
});

test('gh missing or signed out is a refusal with its own sentence, before git runs', async () => {
  const client = engineClient();
  token = async () => {
    throw new ChatRefused('github.notSignedIn', 'gh is not signed in to GitHub; run "gh auth login"');
  };
  await expect(client.request('cloneRepo', { repo: 'acme/app' })).rejects.toThrow('gh is not signed in');
  expect(clones()).toHaveLength(0);
  expect(existsSync(join(projects(), 'acme', 'app'))).toBe(false);
  client.close();
});

test('an abort during a fetch leaves the clone that was already there', async () => {
  const dest = join(projects(), 'acme', 'app');
  mkdirSync(join(dest, '.git'), { recursive: true });
  git.repos.set(dest, { head: 'main', branches: ['main'], origin: 'https://github.com/acme/app.git' });
  token = () => new Promise(() => {}); // never answers: the request is still waiting when the client leaves
  const client = engineClient();
  void client.request('cloneRepo', { repo: 'acme/app' }).catch(() => {});
  await new Promise((resolve) => setTimeout(resolve, 50));
  client.close();
  await new Promise((resolve) => setTimeout(resolve, 50));
  expect(existsSync(join(dest, '.git'))).toBe(true);
});

test('a sessions.json that cannot be read or is not valid is a refusal in words', async () => {
  const client = engineClient();
  writeFileSync(sessionsJson(), '{ nope');
  await expect(client.request('cloneRepo', { repo: 'acme/app' })).rejects.toThrow('sessions.json is not valid: (file): is not valid JSON');
  writeConfig({ projectsFolder: 'relative/dir' });
  await expect(client.request('cloneRepo', { repo: 'acme/app' })).rejects.toThrow('sessions.json is not valid: projectsFolder: must be an absolute path');
  client.close();
});

const localProject = (name: string) => join(projects(), 'local', name);

test('a git init that fails removes what the request made and says so without git\'s words', async () => {
  git.failures.set('init -b main', { ok: false, code: 1, stderr: 'fatal: something with a https://x:tok@github.com url' });
  const client = engineClient();
  await expect(client.request('createProject', { name: 'broken' })).rejects.toThrow(/^git could not start the project broken$/);
  expect(existsSync(localProject('broken'))).toBe(false);
  git.failures.clear();
  expect(await client.request('createProject', { name: 'broken' })).toEqual({ folder: localProject('broken') }); // the name is free again
  client.close();
});

test('a name that is empty, dotted or has a slash never makes a folder', async () => {
  const client = engineClient();
  for (const name of ['', '.', '..', '.hidden', 'a/b', '../escape', '/abs', 'a'.repeat(101)]) await expect(client.request('createProject', { name } as never)).rejects.toThrow('is not a plain folder name');
  expect(git.calls).toHaveLength(0);
  expect(existsSync(join(projects(), 'local'))).toBe(false);
  expect(existsSync(join(root, 'escape'))).toBe(false);
  client.close();
});

test('a new project follows the projects folder of sessions.json and refuses one inside the engine folder', async () => {
  const client = engineClient();
  const elsewhere = join(root, 'elsewhere');
  writeConfig({ projectsFolder: elsewhere });
  expect(await client.request('createProject', { name: 'x' })).toEqual({ folder: join(elsewhere, 'local', 'x') });
  writeConfig({ projectsFolder: join(root, 'engine', 'mine') });
  await expect(client.request('createProject', { name: 'y' })).rejects.toThrow("inside Carrier's own engine folder");
  expect(existsSync(join(root, 'engine'))).toBe(false);
  client.close();
});

// The progress of a clone: git's stderr, of which only its progress lines leave projects.ts, one a second at most.
test('only git\'s progress lines reach the waiter, and a line with a URL or anything else does not', async () => {
  let release!: () => void;
  git.clonePending = new Promise((resolve) => (release = resolve));
  const clock = new FakeClock();
  const lines: string[] = [];
  const cloning = fakeProjects(git, clock).cloneRepo({ repo: 'acme/app' }, new AbortController().signal, (line) => lines.push(line));
  await vi.waitFor(() => expect(clones()).toHaveLength(1));
  const said = [
    "Cloning into '/x/acme/app'...",
    'fatal: unable to access https://x:ghp_secrettoken@github.com/acme/app.git/',
    'Receiving objects: 45% (45/100), https://x:tok@github.com/ 1.2 MiB',
    'remote: Counting objects: 100% (5/5), done.',
    'Enumerating objects: 5, done.',
    'warning: Receiving objects: 10%',
    'https://github.com/acme/app Receiving objects: 10%',
  ];
  for (const line of said) {
    git.emitProgress(line);
    clock.time += 1500;
  }
  release();
  await cloning;
  expect(lines).toEqual(['Receiving objects: 45%', 'Counting objects: 100%']);
});

test('every kind of git progress passes, and at most one line a second', async () => {
  let release!: () => void;
  git.clonePending = new Promise((resolve) => (release = resolve));
  const clock = new FakeClock();
  const lines: string[] = [];
  const cloning = fakeProjects(git, clock).cloneRepo({ repo: 'acme/app' }, new AbortController().signal, (line) => lines.push(line));
  await vi.waitFor(() => expect(clones()).toHaveLength(1));
  for (const line of ['Counting objects:   1%', 'Compressing objects:   2%', 'Receiving objects:   3%', 'Resolving deltas:   4%', 'Updating files:   5%']) {
    git.emitProgress(line, 'Receiving objects: 99%'); // the second is within the same second
    clock.time += 1000;
  }
  release();
  await cloning;
  expect(lines).toEqual(['Counting objects: 1%', 'Compressing objects: 2%', 'Receiving objects: 3%', 'Resolving deltas: 4%', 'Updating files: 5%']);
});

test('a waiter that joins a clone in progress hears the latest line at once, and one that left hears nothing more', async () => {
  let release!: () => void;
  git.clonePending = new Promise((resolve) => (release = resolve));
  const clock = new FakeClock();
  const projects = fakeProjects(git, clock);
  const first = new AbortController();
  const heardFirst: string[] = [];
  const one = projects.cloneRepo({ repo: 'acme/app' }, first.signal, (line) => heardFirst.push(line));
  await vi.waitFor(() => expect(clones()).toHaveLength(1));
  git.emitProgress('Receiving objects: 10%');
  const heardSecond: string[] = [];
  const two = projects.cloneRepo({ repo: 'acme/app' }, new AbortController().signal, (line) => heardSecond.push(line));
  expect(heardSecond).toEqual(['Receiving objects: 10%']);
  first.abort();
  await expect(one).rejects.toThrow('The clone was cancelled');
  clock.time += 2000;
  git.emitProgress('Receiving objects: 50%');
  release();
  await two;
  expect(heardFirst).toEqual(['Receiving objects: 10%']);
  expect(heardSecond).toEqual(['Receiving objects: 10%', 'Receiving objects: 50%']);
  expect(clones()).toHaveLength(1);
});

test('the owner folder a failed or cancelled clone made goes with it, and one that holds another repository stays', async () => {
  const owner = join(projects(), 'acme');
  git.clonePending = new Promise(() => {});
  const abort = new AbortController();
  const cloning = fakeProjects(git).cloneRepo({ repo: 'acme/app' }, abort.signal);
  await vi.waitFor(() => expect(existsSync(join(owner, 'app'))).toBe(true));
  abort.abort();
  await expect(cloning).rejects.toThrow('The clone was cancelled');
  expect(existsSync(owner)).toBe(false);

  git.clonePending = undefined;
  mkdirSync(join(owner, 'other'), { recursive: true });
  git.failures.set(`clone -- https://github.com/acme/app.git ${join(owner, 'app')}`, { ok: false, code: 128, stderr: 'remote: Repository not found.' });
  await expect(fakeProjects(git).cloneRepo({ repo: 'acme/app' }, new AbortController().signal)).rejects.toThrow(ChatRefused);
  expect(existsSync(join(owner, 'other'))).toBe(true);
});

test('a folder that cannot be made is not reported as one that is already there', async () => {
  const owner = join(projects(), 'acme');
  mkdirSync(owner, { recursive: true });
  chmodSync(owner, 0o555); // the destination cannot be made inside it
  try {
    const error = await fakeProjects(git).cloneRepo({ repo: 'acme/app' }, new AbortController().signal).catch((e: Error) => e.message);
    expect(error).toContain('could not be made');
    expect(error).not.toContain('already there');
    expect(clones()).toHaveLength(0);
  } finally {
    chmodSync(owner, 0o755);
  }
});

// A new project from Settings (the projects requests): the host makes the folder, runs git init and registers the entry with origin created.
const projectsFile = () => join(root, 'projects.json');

test('newProject makes <projects>/local/<name> with git init and registers it with origin created', async () => {
  const client = await connect();
  const reply = await client.request('newProject', { name: 'my-app' });
  expect(reply).toEqual({ folder: localProject('my-app') });
  // the app's golden reply has the same shape (apple/Tests/Fixtures/chat-new-project.json)
  const golden = JSON.parse(readFileSync(join(import.meta.dirname, '..', '..', 'apple', 'Tests', 'Fixtures', 'chat-new-project.json'), 'utf8'));
  expect(Object.keys(golden)).toEqual(Object.keys(reply as object));
  expect(git.calls).toEqual([{ folder: localProject('my-app'), args: ['init', '-b', 'main'], timeoutMs: undefined, env: undefined }]);
  expect(JSON.parse(readFileSync(projectsFile(), 'utf8')).projects).toEqual([{ path: localProject('my-app'), origin: 'created' }]);
  client.close();
});

test('newProject with a parent makes <parent>/local/<name>, and a parent inside Carrier\'s own folder is refused with nothing written', async () => {
  const client = await connect();
  const parent = join(root, 'elsewhere');
  expect(await client.request('newProject', { name: 'x', parent })).toEqual({ folder: join(parent, 'local', 'x') });
  await expect(client.request('newProject', { name: 'y', parent: join(root, 'sessions', 'worktrees') })).rejects.toThrow("Carrier's own");
  await expect(client.request('newProject', { name: 'z', parent: 'relative' })).rejects.toThrow('absolute');
  expect(JSON.parse(readFileSync(projectsFile(), 'utf8')).projects).toEqual([{ path: join(parent, 'local', 'x'), origin: 'created' }]);
  expect(git.calls).toHaveLength(1);
  client.close();
});

test('newProject refuses a name whose folder exists, or that is already a project, and writes nothing', async () => {
  mkdirSync(localProject('mine'), { recursive: true });
  writeFileSync(join(localProject('mine'), 'mine.txt'), 'mine');
  writeFileSync(projectsFile(), JSON.stringify({ projects: [{ path: localProject('gone'), origin: 'added' }] }));
  const before = readFileSync(projectsFile(), 'utf8');
  const client = await connect();
  await expect(client.request('newProject', { name: 'mine' })).rejects.toThrow('mine is already a project; choose another name');
  await expect(client.request('newProject', { name: 'gone' })).rejects.toThrow('gone is already a project; choose another name');
  expect(readFileSync(projectsFile(), 'utf8')).toBe(before);
  expect(existsSync(join(localProject('mine'), '.git'))).toBe(false);
  expect(git.calls).toHaveLength(0);
  client.close();
});

test('newProject with a projects.json that does not match its schema makes nothing and leaves the file alone', async () => {
  writeFileSync(projectsFile(), '{"projects": 7}');
  const client = await connect();
  await expect(client.request('newProject', { name: 'fine' })).rejects.toThrow(/^projects\.json .*fix the file and try again$/);
  expect(existsSync(localProject('fine'))).toBe(false);
  expect(readFileSync(projectsFile(), 'utf8')).toBe('{"projects": 7}');
  client.close();
});

test('a newProject whose git init fails leaves nothing behind and no entry', async () => {
  git.failures.set('init -b main', { ok: false, code: 1, stderr: 'fatal: x' });
  const client = await connect();
  await expect(client.request('newProject', { name: 'broken' })).rejects.toThrow(/^git could not start the project broken$/);
  expect(existsSync(localProject('broken'))).toBe(false);
  expect(existsSync(projectsFile())).toBe(false);
  client.close();
});

// A clone started from Settings (the projects requests): it runs in the background and the folder is registered in projects.json when it ends.
const registered = () => JSON.parse(readFileSync(join(root, 'projects.json'), 'utf8')).projects;
const held = () => {
  let release!: () => void;
  git.clonePending = new Promise<void>((resolve) => (release = resolve));
  return release;
};

test('cloneProject answers at once, lists the clone with git\'s progress, and registers a project with origin cloned when it ends', async () => {
  const release = held();
  const clock = new FakeClock();
  const host = fakeProjects(git, clock);
  const dest = join(projects(), 'acme', 'app');
  expect(await host.cloneProject({ repo: 'acme/app' })).toEqual({ repo: 'acme/app', folder: dest, state: 'cloning' });
  await vi.waitFor(() => expect(clones()).toHaveLength(1));
  git.emitProgress('Receiving objects: 45% (45/100)');
  expect(host.listProjectClones()).toEqual({ clones: [{ repo: 'acme/app', folder: dest, state: 'cloning', progress: 'Receiving objects: 45%' }] });
  expect(existsSync(join(root, 'projects.json'))).toBe(false);
  release();
  await vi.waitFor(() => expect(host.listProjectClones()).toEqual({ clones: [] }));
  expect(registered()).toEqual([{ path: dest, origin: 'cloned' }]);
});

test('a second clone of the same repository while one runs is shared, even for another folder', async () => {
  const release = held();
  const host = fakeProjects(git);
  const first = await host.cloneProject({ repo: 'acme/app' });
  const second = await host.cloneProject({ repo: 'Acme/App', parent: join(root, 'elsewhere') });
  expect(second).toEqual(first);
  await vi.waitFor(() => expect(clones()).toHaveLength(1));
  release();
  await vi.waitFor(() => expect(host.listProjectClones().clones).toHaveLength(0));
  expect(clones()).toHaveLength(1);
  expect(registered()).toHaveLength(1);
});

test('two requests for one repository that overlap share one clone, also while each asks git for the origin of the projects it has', async () => {
  const release = held();
  const other = join(realpathSync(root), 'work', 'other');
  mkdirSync(other, { recursive: true });
  git.repos.set(other, { head: 'main', branches: ['main'], origin: 'https://github.com/acme/other.git' });
  writeFileSync(join(root, 'projects.json'), JSON.stringify({ projects: [{ path: other, origin: 'added' }] }));
  const host = fakeProjects(git);
  const [first, second] = await Promise.all([host.cloneProject({ repo: 'acme/app' }), host.cloneProject({ repo: 'Acme/App', parent: join(root, 'elsewhere') })]);
  expect(second).toEqual(first);
  await vi.waitFor(() => expect(clones()).toHaveLength(1));
  release();
  await vi.waitFor(() => expect(host.listProjectClones().clones).toHaveLength(0));
  expect(clones()).toHaveLength(1);
  expect(registered().map((entry: { path: string }) => entry.path)).toEqual([other, first.folder]);
});

test('a clone and an add never touch engine.json: the repositories Carrier watches stay as they were', async () => {
  const engine = join(root, 'engine.json');
  const before = JSON.stringify({ repos: [{ repo: 'acme/watched' }] });
  writeFileSync(engine, before);
  const host = fakeProjects(git);
  await host.cloneProject({ repo: 'acme/app' });
  const there = join(projects(), 'acme', 'existing');
  mkdirSync(join(there, '.git'), { recursive: true });
  git.repos.set(there, { head: 'main', branches: ['main'], origin: 'https://github.com/acme/existing.git' });
  await host.cloneProject({ repo: 'acme/existing' });
  await vi.waitFor(() => expect(registered()).toHaveLength(2));
  expect(readFileSync(engine, 'utf8')).toBe(before);
});

test('a failed clone stays listed with its reason, never what git said, until it is dismissed, and a new one can start', async () => {
  const dest = join(projects(), 'acme', 'app');
  git.failures.set(`clone -- https://github.com/acme/app.git ${dest}`, { ok: false, code: 128, stderr: 'fatal: something with https://x:ghp_secrettoken@github.com/acme/app.git/' });
  const host = fakeProjects(git);
  await host.cloneProject({ repo: 'acme/app' });
  await vi.waitFor(() => expect(host.listProjectClones().clones[0]?.state).toBe('failed'));
  expect(host.listProjectClones()).toEqual({ clones: [{ repo: 'acme/app', folder: dest, state: 'failed', error: 'git could not clone acme/app', code: 'project.gitFailed', params: { repo: 'acme/app', step: 'clone' } }] });
  expect(existsSync(join(root, 'projects.json'))).toBe(false);
  expect(host.dismissClone({ repo: 'acme/app' })).toEqual({ clones: [] });
  git.failures.clear();
  await host.cloneProject({ repo: 'acme/app' });
  await vi.waitFor(() => expect(registered()).toHaveLength(1));
});

test('dismissClone leaves a clone that is running', async () => {
  const release = held();
  const host = fakeProjects(git);
  await host.cloneProject({ repo: 'acme/app' });
  expect(host.dismissClone({ repo: 'acme/app' }).clones).toHaveLength(1);
  release();
  await vi.waitFor(() => expect(host.listProjectClones().clones).toHaveLength(0));
});

test('a repository that is already a project is refused at once, and the entries already there are kept', async () => {
  const dest = join(projects(), 'acme', 'app');
  writeFileSync(join(root, 'projects.json'), JSON.stringify({ projects: [{ path: dest, origin: 'added', name: 'Mine' }] }));
  const host = fakeProjects(git);
  await expect(host.cloneProject({ repo: 'acme/app' })).rejects.toThrow('acme/app is already a project');
  expect(clones()).toHaveLength(0);
  await host.cloneProject({ repo: 'acme/other' });
  await vi.waitFor(() => expect(registered()).toHaveLength(2));
  expect(registered()[0]).toEqual({ path: dest, origin: 'added', name: 'Mine' });
});

test('a repository that is a project by its origin, wherever its folder is, answers with that folder and clones, makes and writes nothing', async () => {
  const there = join(realpathSync(root), 'work', 'carrier-copy');
  mkdirSync(there, { recursive: true });
  git.repos.set(there, { head: 'main', branches: ['main'], origin: 'git@github.com:Acme/App.git' });
  const before = JSON.stringify({ projects: [{ path: there, origin: 'added' }] });
  writeFileSync(join(root, 'projects.json'), before);
  const host = fakeProjects(git);
  expect(await host.cloneProject({ repo: 'acme/app' })).toEqual({ repo: 'acme/app', folder: there, state: 'alreadyProject' });
  expect(await host.cloneProject({ repo: 'ACME/app', parent: join(root, 'elsewhere') })).toMatchObject({ folder: there, state: 'alreadyProject' });
  expect(clones()).toHaveLength(0);
  expect(existsSync(join(projects(), 'acme'))).toBe(false);
  expect(host.listProjectClones()).toEqual({ clones: [] });
  expect(readFileSync(join(root, 'projects.json'), 'utf8')).toBe(before);
});

test('a fetch of a clone that is there meets a lock that stays: it is tried once more, and the clone fails with the reason in words', async () => {
  const dest = join(projects(), 'acme', 'app');
  mkdirSync(join(dest, '.git'), { recursive: true });
  git.repos.set(dest, { head: 'main', branches: ['main'], origin: 'https://github.com/acme/app.git' });
  git.failures.set('fetch origin --prune', { ok: false, code: 128, stderr: "error: cannot lock ref 'refs/remotes/origin/main': Unable to create '/x/refs/remotes/origin/main.lock': File exists." });
  const waits: number[] = [];
  const host = fakeProjects(retryingOnLock(git, async (ms) => void waits.push(ms)));
  await expect(host.cloneRepo({ repo: 'acme/app' }, new AbortController().signal)).rejects.toMatchObject({ code: 'project.gitLocked', message: `git could not fetch acme/app: ${LOCK_WORDS}` });
  expect(git.calls.filter((call) => call.args[0] === 'fetch')).toHaveLength(2);
  expect(waits).toHaveLength(1);
});

test.skipIf(underBun)('a repository whose folder is a project under another spelling (~/ or a symlink) is refused, and a projects.json that does not match refuses before anything is cloned', async () => {
  const host = fakeProjects(git);
  const dest = join(projects(), 'acme', 'app');
  mkdirSync(dest, { recursive: true });
  const link = join(root, 'link');
  symlinkSync(dest, link);
  writeFileSync(join(root, 'projects.json'), JSON.stringify({ projects: [{ path: link, origin: 'added' }] }));
  await expect(host.cloneProject({ repo: 'acme/app' })).rejects.toThrow('acme/app is already a project');
  vi.stubEnv('HOME', root);
  writeFileSync(join(root, 'projects.json'), JSON.stringify({ projects: [{ path: `~/${dest.slice(root.length + 1)}`, origin: 'added' }] }));
  await expect(host.cloneProject({ repo: 'acme/app' })).rejects.toThrow('acme/app is already a project');
  writeFileSync(join(root, 'projects.json'), '{"projects": 7}');
  await expect(host.cloneProject({ repo: 'acme/other' })).rejects.toThrow(/^projects\.json .*fix the file and try again$/);
  expect(clones()).toHaveLength(0);
  expect(host.listProjectClones().clones).toEqual([]);
});

// Two folders of one repository can no longer both be projects (the origin match answers first), so the worktree clash is tested with what still shares a directory:
// a project with no GitHub origin, whose worktrees go to `local/<folder name>`, and a repository whose owner is `local`.
test('a clone whose worktree directory is another project\'s is not registered, names that project, and an owner that differs is', async () => {
  const other = join(realpathSync(root), 'elsewhere', 'app'); // a real path: the host compares real paths; with no origin its worktrees go to local/app
  mkdirSync(other, { recursive: true });
  git.repos.set(other, { head: 'main', branches: ['main'] });
  const before = JSON.stringify({ projects: [{ path: other, origin: 'added', name: 'App copy' }] });
  writeFileSync(join(root, 'projects.json'), before);
  const host = fakeProjects(git);
  await host.cloneProject({ repo: 'local/app' });
  await vi.waitFor(() => expect(host.listProjectClones().clones[0]?.state).toBe('failed'));
  expect(host.listProjectClones().clones[0]!.error).toContain('The worktrees of App copy already use the folder local/app; two projects cannot share it');
  expect(readFileSync(join(root, 'projects.json'), 'utf8')).toBe(before);
  await host.cloneProject({ repo: 'other/app' });
  await vi.waitFor(() => expect(registered()).toHaveLength(2));
});

test('a parent inside Carrier\'s own folders and a name that is not owner/name never reach git', async () => {
  const host = fakeProjects(git);
  await expect(host.cloneProject({ repo: 'acme/app', parent: join(root, 'sessions', 'worktrees') })).rejects.toThrow("Carrier's own");
  await expect(host.cloneProject({ repo: 'acme/app', parent: 'relative' })).rejects.toThrow('absolute');
  await expect(host.cloneProject({ repo: '../x' })).rejects.toThrow('not a repository');
  expect(git.calls).toHaveLength(0);
  expect(host.listProjectClones()).toEqual({ clones: [] });
});

test('stop aborts the running clones and removes what they made', async () => {
  held();
  const host = fakeProjects(git);
  await host.cloneProject({ repo: 'acme/app' });
  await vi.waitFor(() => expect(existsSync(join(projects(), 'acme', 'app'))).toBe(true));
  expect(host.cloningCount()).toBe(1);
  await host.stop();
  expect(existsSync(join(projects(), 'acme', 'app'))).toBe(false);
  expect(host.cloningCount()).toBe(0);
});
