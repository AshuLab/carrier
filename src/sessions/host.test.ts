import { existsSync, mkdirSync, mkdtempSync, readdirSync, readFileSync, realpathSync, rmSync, statSync, utimesSync, writeFileSync } from 'node:fs';
import { connect } from 'node:net';
import { tmpdir } from 'node:os';
import { join } from 'node:path';
import Database from 'better-sqlite3';
import { afterEach, beforeEach, expect, test, vi } from 'vitest';
import { connectControl } from '../terminal/cli/control-client.ts';
import { FakeClock } from '../orchestration/fake.ts';
import { acquireLock } from '../storage/lock.ts';
import type { Machine } from '../doctor/detect.ts';
import { FakeChatRunner, FakeGit } from './fake.ts';
import { SessionsConfigInvalid, HostBusy, startSessionsHost } from './host.ts';
import { IDLE_CLOSE_MS } from './sessions.ts';

let root: string;
let stops: (() => Promise<void>)[];
beforeEach(() => {
  root = mkdtempSync(join(tmpdir(), 'hs-')); // short: a socket path holds 103 bytes on macOS
  vi.stubEnv('CARRIER_HOME', root);
  stops = [];
});
afterEach(async () => {
  for (const stop of stops) await stop();
  rmSync(root, { recursive: true, force: true });
  vi.unstubAllEnvs();
});

async function host(clock = new FakeClock(), claude = new FakeChatRunner(), git = new FakeGit()) {
  const exit = vi.fn();
  const started = await startSessionsHost({ installLogging: () => {}, clock, exit, signals: false, runners: { claude }, git, binaryFound: () => true });
  stops.push(started.stop);
  return { ...started, exit, clock };
}

test('the host starts from an empty Carrier folder: state is 0700 with a 0600 socket, a lock and sessions.db, the log is in logs, and nothing else is made', async () => {
  const installLogging = vi.fn();
  const started = await startSessionsHost({ installLogging, clock: new FakeClock(), exit: vi.fn(), signals: false, runners: { claude: new FakeChatRunner() }, binaryFound: () => true });
  stops.push(started.stop);
  const state = join(root, 'sessions', 'state');
  expect(statSync(state).mode & 0o777).toBe(0o700);
  expect(statSync(join(state, 'sessions.sock')).mode & 0o777).toBe(0o600);
  expect(statSync(join(state, 'carrier.lock')).isFile()).toBe(true);
  expect(installLogging).toHaveBeenCalledWith(join(root, 'sessions', 'logs', 'sessions-host.log'), 'info');
  const db = new Database(join(state, 'sessions.db'), { readonly: true });
  expect(db.prepare("select name from sqlite_master where name = 'sessions'").all()).toHaveLength(1);
  db.close();
  const client = await connectControl(join(state, 'sessions.sock'));
  expect(client.hello.protocol).toBe(1);
  expect(await client.request('list')).toEqual({ sessions: [] });
  client.close();
  expect(readdirSync(root)).toEqual(['sessions']); // the folder is the only place touched
});

test('a sessions.json that sets agents and a log level is what the host lists and logs at', async () => {
  writeFileSync(join(root, 'sessions.json'), JSON.stringify({ agents: { mine: { account: 'claude' } }, logLevel: 'debug' }));
  const installLogging = vi.fn();
  const started = await startSessionsHost({ installLogging, clock: new FakeClock(), exit: vi.fn(), signals: false, runners: { claude: new FakeChatRunner() }, binaryFound: () => true });
  stops.push(started.stop);
  expect(installLogging).toHaveBeenCalledWith(expect.any(String), 'debug');
  const client = await connectControl(join(root, 'sessions', 'state', 'sessions.sock'));
  expect(await client.request('agents')).toEqual([{ name: 'mine', harness: 'claude', account: 'claude', found: true }]);
  client.close();
});

test.each([
  ['is not valid JSON', '{ nope', '(file)'],
  ['has an unknown key', '{"root":"/x"}', '(root)'],
  ['has a text where a number goes', '{"githubCallTimeoutSeconds":"30"}', 'githubCallTimeoutSeconds'],
  ['has a non-positive timeout', '{"githubCallTimeoutSeconds":0}', 'githubCallTimeoutSeconds'],
  ['has a session age of zero', '{"archiveAfterDays":0}', 'archiveAfterDays'],
  ['has a session age as a text', '{"deleteAfterDays":"30"}', 'deleteAfterDays'],
  ['has a delete age not above the archive age', '{"archiveAfterDays":30,"deleteAfterDays":30}', 'deleteAfterDays'],
  ['has a relative projects folder', '{"projectsFolder":"projects"}', 'projectsFolder'],
  ['has an empty projects folder', '{"projectsFolder":""}', 'projectsFolder'],
])('a sessions.json that %s stops the host with a message naming the file and the key, and no socket is made', async (_name, text, key) => {
  writeFileSync(join(root, 'sessions.json'), text);
  const error = await startSessionsHost({ installLogging: () => {}, signals: false }).catch((e) => e);
  expect(error).toBeInstanceOf(SessionsConfigInvalid);
  expect(error.message).toContain(join(root, 'sessions.json'));
  expect(error.message).toContain(key);
  expect(readdirSync(root)).toEqual(['sessions.json']); // no sessions folder: no state, no socket, no log
});

test.each([
  ['is not there', undefined, 'notFound'],
  ['is not valid JSON', '{ nope', 'notJson'],
  ['does not pass the engine schema', '{"pollIntervalMinutes":-1}', 'invalid'],
])('an engine.json that %s does not stop the host: it starts, and says so as a problem to the request that writes it (the engine still refuses to start on it, see main.test.ts)', async (_name, text, problem) => {
  if (text !== undefined) writeFileSync(join(root, 'engine.json'), text);
  const { stop } = await host();
  const client = await connectControl(join(root, 'sessions', 'state', 'sessions.sock'));
  expect(client.hello.capabilities).toContain('engineConfig');
  await expect(client.request('editBehavior', { changes: { logLevel: 'debug' } })).rejects.toMatchObject({ code: 'config.problem', params: { problem } });
  client.close();
  await stop();
});

test('the host lists the skills requests and answers them with no engine.json: a role it cannot find is a problem it reports', async () => {
  const { stop } = await host();
  const client = await connectControl(join(root, 'sessions', 'state', 'sessions.sock'));
  expect(client.hello.capabilities).toEqual(expect.arrayContaining(['skills', 'skillList', 'skillCreate']));
  await expect(client.request('listSkills', { role: 'author' })).rejects.toMatchObject({ code: 'config.problem', params: { problem: 'notFound' } });
  client.close();
  await stop();
});

test('a second host on the same root is refused, and the lock is free again after stop', async () => {
  const first = await host();
  await expect(startSessionsHost({ installLogging: () => {}, signals: false })).rejects.toThrow(HostBusy);
  await first.stop();
  const again = await host();
  expect(again.exit).not.toHaveBeenCalled();
});

test('the sessions lock and the engine lock are held together in one Carrier folder', async () => {
  await host();
  const engine = acquireLock(join(root, 'engine', 'state'));
  expect(engine.ok).toBe(true);
  expect(acquireLock(join(root, 'sessions', 'state')).ok).toBe(false); // still the host's
  if (engine.ok) engine.release();
});

test('the stop request ends the host: it exits 0, removes the socket and frees the lock', async () => {
  const { exit } = await host();
  const client = await connectControl(join(root, 'sessions', 'state', 'sessions.sock'));
  await client.request('stop');
  await vi.waitFor(() => expect(exit).toHaveBeenCalledWith(0));
  const lock = acquireLock(join(root, 'sessions', 'state'));
  expect(lock.ok).toBe(true);
  if (lock.ok) lock.release();
  expect(() => statSync(join(root, 'sessions', 'state', 'sessions.sock'))).toThrow();
});

test('the host exits a minute after its start, and a client connected keeps it up until it leaves', async () => {
  const { clock, exit } = await host();
  const client = await connectControl(join(root, 'sessions', 'state', 'sessions.sock'));
  await clock.advance(5 * 60_000);
  expect(exit).not.toHaveBeenCalled();
  client.close();
  // the leave reaches the host a moment after close(), so the minute is advanced until it has been armed
  await vi.waitFor(async () => {
    await clock.advance(60_000);
    expect(exit).toHaveBeenCalledWith(0);
  });
});

test('idleCloseMinutes of sessions.json is how long an idle session nobody names stays open, and a change in the file is used from the next list', async () => {
  writeFileSync(join(root, 'sessions.json'), '{"idleCloseMinutes":30}');
  const claude = new FakeChatRunner();
  const { clock } = await host(new FakeClock(), claude);
  const client = await connectControl(join(root, 'sessions', 'state', 'sessions.sock'));
  const work = join(root, 'w');
  mkdirSync(work);
  const { session } = (await client.request('open', { agent: 'claude', folder: work })) as { session: { id: string } };
  await clock.advance(IDLE_CLOSE_MS * 3 - 1);
  expect(claude.conversations[0]!.closed).toBe(false); // ten minutes is not what the file says
  await clock.advance(1);
  expect(claude.conversations[0]!.closed).toBe(true);

  writeFileSync(join(root, 'sessions.json'), '{"idleCloseMinutes":60}');
  await client.request('list'); // what the app does every few seconds: the host reads the file again
  await client.request('resume', { sessionId: session.id });
  await clock.advance(IDLE_CLOSE_MS * 6 - 1);
  expect(claude.conversations[1]!.closed).toBe(false);
  await clock.advance(1);
  expect(claude.conversations[1]!.closed).toBe(true);
  client.close();
});

test('the hourly clock pass takes idleCloseMinutes from sessions.json too, so a host nobody lists still follows an edit', async () => {
  writeFileSync(join(root, 'sessions.json'), '{"idleCloseMinutes":30}');
  const claude = new FakeChatRunner();
  const { clock } = await host(new FakeClock(), claude);
  const client = await connectControl(join(root, 'sessions', 'state', 'sessions.sock'));
  const work = join(root, 'w');
  mkdirSync(work);
  const { session } = (await client.request('open', { agent: 'claude', folder: work })) as { session: { id: string } };
  writeFileSync(join(root, 'sessions.json'), '{"idleCloseMinutes":60}'); // no `list` follows
  await clock.advance(61 * 60_000); // the session closes at 30 minutes, and the pass at the hour reads the file
  await client.request('resume', { sessionId: session.id });
  await clock.advance(60 * 60_000 - 1);
  expect(claude.conversations[1]!.closed).toBe(false);
  await clock.advance(1);
  expect(claude.conversations[1]!.closed).toBe(true);
  client.close();
});

test('a client that lists the sessions every few seconds keeps the host up but not the idle sessions: the one nobody reads closes, the one read stays', async () => {
  const claude = new FakeChatRunner();
  const { clock, exit } = await host(new FakeClock(), claude);
  const client = await connectControl(join(root, 'sessions', 'state', 'sessions.sock'));
  const work = join(root, 'w');
  mkdirSync(work);
  const forgotten = ((await client.request('open', { agent: 'claude', folder: work })) as { session: { id: string } }).session.id;
  const looked = ((await client.request('open', { agent: 'claude', folder: work })) as { session: { id: string } }).session.id;
  for (let waited = 0; waited <= IDLE_CLOSE_MS + 30_000; waited += 30_000) {
    await clock.advance(30_000);
    await client.request('list'); // what the app does for the sidebar, for as long as it runs
    await client.request('events', { sessionId: looked, limit: 1 }); // the conversation on screen
  }
  expect(claude.conversations.map((c) => c.closed)).toEqual([true, false]);
  expect(forgotten).not.toBe(looked);
  expect(exit).not.toHaveBeenCalled(); // the client is connected: the host stays
  client.close();
});

// A host that crashes (an exception nobody caught) has to end the agents it started: their groups would run on with no owner until the next host sweeps them.
async function crashingHost(claude: FakeChatRunner) {
  let crash!: (error: unknown) => void;
  const exit = vi.fn();
  const started = await startSessionsHost({ installLogging: () => {}, clock: new FakeClock(), exit, signals: false, runners: { claude }, binaryFound: () => true, onCrash: (handler) => (crash = handler) });
  stops.push(started.stop);
  const work = join(root, 'w');
  mkdirSync(work);
  const client = await connectControl(join(root, 'sessions', 'state', 'sessions.sock'));
  await client.request('open', { agent: 'claude', folder: work });
  return { crash, exit, client };
}

test('a crash closes the live sessions and ends the host with exit 1', async () => {
  const claude = new FakeChatRunner();
  const { crash, exit, client } = await crashingHost(claude);
  expect(claude.conversations.map((c) => c.closed)).toEqual([false]);
  crash(new Error('boom'));
  await vi.waitFor(() => expect(exit).toHaveBeenCalledWith(1));
  expect(claude.conversations.map((c) => c.closed)).toEqual([true]);
  expect(exit).not.toHaveBeenCalledWith(0);
  client.close();
});

test('a host that was not given the crash hook and has no signals installs no handler on the process', async () => {
  const before = process.listenerCount('uncaughtException');
  await host();
  expect(process.listenerCount('uncaughtException')).toBe(before);
});

test('the stop signals every live agent before it waits for any of them to end', async () => {
  const claude = new FakeChatRunner();
  let closing = 0;
  let release!: () => void;
  const gate = new Promise<void>((resolve) => (release = resolve));
  claude.setup = (c) => void (c.close = async () => void (closing++, await gate));
  const { stop } = await host(new FakeClock(), claude);
  const client = await connectControl(join(root, 'sessions', 'state', 'sessions.sock'));
  const work = join(root, 'w');
  mkdirSync(work);
  for (let i = 0; i < 4; i++) await client.request('open', { agent: 'claude', folder: work });
  const stopping = stop();
  await vi.waitFor(() => expect(closing).toBe(4)); // none has ended yet: each group gets its grace at the same time
  release();
  await stopping;
  client.close();
});

test('a crash while an agent does not stop still ends the host after ten seconds', async () => {
  const claude = new FakeChatRunner();
  let release!: () => void;
  const hung = new Promise<void>((resolve) => (release = resolve));
  claude.setup = (c) => void (c.close = () => hung);
  const { crash, exit, client } = await crashingHost(claude);
  vi.useFakeTimers({ toFake: ['setTimeout'] });
  try {
    crash(new Error('boom'));
    vi.advanceTimersByTime(9_999);
    expect(exit).not.toHaveBeenCalled();
    vi.advanceTimersByTime(1);
    expect(exit).toHaveBeenCalledWith(1);
  } finally {
    vi.useRealTimers();
    release();
  }
  client.close();
});

test('a client opens a conversation, sends, reads the events by cursor and closes it, all over the socket; the stop closes what is live', async () => {
  const claude = new FakeChatRunner();
  claude.setup = (c) => {
    c.reply = (text) => c.emit({ kind: 'assistant', text: `re: ${text}` }, { kind: 'turn_end', outcome: 'ok' });
  };
  const { exit } = await host(new FakeClock(), claude);
  const work = join(root, 'w');
  mkdirSync(work);
  const client = await connectControl(join(root, 'sessions', 'state', 'sessions.sock'));
  expect(client.hello.capabilities).toEqual(expect.arrayContaining(['agents', 'open', 'send', 'events', 'close', 'list']));
  expect(await client.request('agents')).toEqual([
    { name: 'claude', harness: 'claude', account: 'claude', found: true },
    { name: 'codex', harness: 'codex', account: 'codex', found: true },
  ]);
  await expect(client.request('open', { agent: 'claude', folder: join(root, 'sessions') })).resolves.toBeDefined(); // the sessions folder is the host's own, not a forbidden one
  await expect(client.request('open', { agent: 'claude', folder: join(root, 'engine') })).rejects.toThrow('does not exist');
  mkdirSync(join(root, 'engine'));
  await expect(client.request('open', { agent: 'claude', folder: join(root, 'engine') })).rejects.toThrow('inside Carrier');
  await expect(client.request('open', { agent: 'codex', folder: work })).rejects.toThrow('no chat runner for codex');
  const { session } = (await client.request('open', { agent: 'claude', folder: work })) as { session: { id: string } };
  await client.request('send', { sessionId: session.id, text: 'hi' });
  const reply = (await client.request('events', { sessionId: session.id, limit: 50 })) as any;
  expect(reply.events.map((e: any) => [e.kind, e.text])).toEqual([['user', 'hi'], ['assistant', 're: hi'], ['turn_end', undefined]]);
  expect(reply.session).toMatchObject({ id: session.id, title: 'hi', state: 'idle' });
  expect(((await client.request('list')) as any).sessions).toHaveLength(2);
  await expect(client.request('interrupt', { sessionId: session.id })).resolves.toEqual({}); // no turn is running
  await client.request('close', { sessionId: session.id });
  expect(claude.conversations.map((c) => c.closed)).toEqual([false, true]);
  await client.request('stop');
  await vi.waitFor(() => expect(exit).toHaveBeenCalledWith(0));
  expect(claude.conversations.map((c) => c.closed)).toEqual([true, true]);
});

test('a new host over the same sessions.db resumes a session of the one that ended, with the native id, and lists it as closed', async () => {
  const work = join(root, 'w');
  mkdirSync(work);
  const first = new FakeChatRunner();
  first.setup = (c) => {
    c.reply = (text) => {
      c.nativeId = 'native-7';
      c.emit({ kind: 'assistant', text: `re: ${text}` }, { kind: 'turn_end', outcome: 'ok' });
    };
  };
  const one = await host(new FakeClock(), first);
  const client = await connectControl(join(root, 'sessions', 'state', 'sessions.sock'));
  const { session } = (await client.request('open', { agent: 'claude', folder: work })) as { session: { id: string } };
  await client.request('send', { sessionId: session.id, text: 'the word is pineapple' });
  await client.request('stop');
  await vi.waitFor(() => expect(one.exit).toHaveBeenCalledWith(0));
  client.close();

  const second = new FakeChatRunner();
  await host(new FakeClock(), second);
  const again = await connectControl(join(root, 'sessions', 'state', 'sessions.sock'));
  expect(again.hello.capabilities).toContain('resume');
  expect(((await again.request('list')) as any).sessions).toMatchObject([{ id: session.id, live: false }]);
  await expect(again.request('resume', { sessionId: '00000000-0000-4000-8000-000000000000' })).rejects.toThrow('no such session');
  await again.request('resume', { sessionId: session.id });
  expect(second.opened[0]).toMatchObject({ resume: 'native-7', folder: expect.stringContaining('w') });
  const reply = (await again.request('events', { sessionId: session.id, limit: 50 })) as any;
  expect(reply.events.map((e: any) => e.kind)).toEqual(['user', 'assistant', 'turn_end']);
  again.close();
});

test('an approval is asked with the provider choices, survives the client leaving, and is answered by a client that comes back; refused ids and a second answer change nothing', async () => {
  const work = join(root, 'w');
  mkdirSync(work);
  const claude = new FakeChatRunner();
  claude.setup = (c) => {
    c.reply = () => c.emit({ kind: 'approval', approvalId: 'a1', tool: 'Bash', arg: 'touch x', choices: [{ id: 'allow', label: 'Allow', allow: true }, { id: 'deny', label: 'Deny', allow: false }] });
  };
  const { clock } = await host(new FakeClock(), claude);
  const path = join(root, 'sessions', 'state', 'sessions.sock');
  const first = await connectControl(path);
  expect(first.hello.capabilities).toContain('answer');
  const { session } = (await first.request('open', { agent: 'claude', folder: work })) as { session: { id: string } };
  await first.request('send', { sessionId: session.id, text: 'touch x' });
  first.close(); // the person leaves while it waits
  await clock.advance(10 * 60_000);
  expect(claude.conversations[0]!.closed).toBe(false);

  const again = await connectControl(path);
  await again.request('resume', { sessionId: session.id });
  const pending = (await again.request('events', { sessionId: session.id, limit: 50 })) as any;
  expect(pending.session.state).toBe('waiting_approval');
  expect(pending.approvals).toEqual([{ approvalId: 'a1', tool: 'Bash', arg: 'touch x', choices: expect.any(Array) }]);
  const answer = (approvalId: string, choiceId: string) => again.request('answer', { sessionId: session.id, approvalId, choiceId });
  await expect(answer('nope', 'deny')).rejects.toThrow('not pending');
  await expect(answer('a1', 'maybe')).rejects.toThrow('not one of the choices: allow, deny');
  expect(claude.conversations[0]!.answers).toEqual([]);
  await expect(answer('a1', 'deny')).resolves.toEqual({});
  await expect(answer('a1', 'deny')).rejects.toThrow('not pending');
  expect(claude.conversations[0]!.answers).toEqual([{ approvalId: 'a1', choiceId: 'deny' }]);
  const done = (await again.request('events', { sessionId: session.id, limit: 50 })) as any;
  expect(done.approvals).toEqual([]);
  expect(done.session.state).toBe('working');
  expect(done.events.map((e: any) => e.kind)).toEqual(['user', 'approval', 'approval_answered']);
  expect(done.events.at(-1)).toMatchObject({ approvalId: 'a1', choiceId: 'deny' });
  again.close();
});

test('workspace tells a client what a folder is, with the fake git, and refuses the folders open refuses', async () => {
  const git = new FakeGit();
  await host(new FakeClock(), new FakeChatRunner(), git);
  mkdirSync(join(root, 'repo'));
  const repo = realpathSync(join(root, 'repo'));
  const plain = join(root, 'plain');
  mkdirSync(plain);
  const fetched = join(root, 'FETCH_HEAD');
  writeFileSync(fetched, '');
  utimesSync(fetched, 1_700_000_000, 1_700_000_000);
  git.repos.set(repo, { head: 'feat/x', branches: ['main', 'feat/x'], remoteBranches: ['main', 'dev'], originHead: 'main', origin: 'git@github.com:acme/app.git', status: [' M a.ts', '?? b.ts'], fetchHead: fetched });
  const client = await connectControl(join(root, 'sessions', 'state', 'sessions.sock'));
  expect(client.hello.capabilities).toContain('workspace');
  expect(await client.request('workspace', { folder: repo })).toEqual({
    folder: repo,
    git: true,
    bare: false,
    linkedWorktree: false,
    repo: { owner: 'acme', name: 'app' },
    branch: 'feat/x',
    defaultBranch: 'main',
    dirty: 2,
    branches: [{ name: 'main', remote: false, ahead: 0, behind: 0 }, { name: 'feat/x', remote: false }, { name: 'origin/main', remote: true }, { name: 'origin/dev', remote: true }],
    fetchedAt: 1_700_000_000_000,
  });
  expect(await client.request('workspace', { folder: plain })).toEqual({ folder: realpathSync(plain), git: false, bare: false, linkedWorktree: false, repo: null, branch: null, defaultBranch: null, dirty: 0, branches: [], fetchedAt: null });
  const asked = git.calls.length;
  await expect(client.request('workspace', { folder: join(root, 'missing') })).rejects.toThrow('does not exist');
  await expect(client.request('workspace', { folder: 'relative' })).rejects.toThrow('absolute');
  writeFileSync(join(root, 'file'), '');
  await expect(client.request('workspace', { folder: join(root, 'file') })).rejects.toThrow('not a folder');
  mkdirSync(join(root, 'engine'));
  await expect(client.request('workspace', { folder: join(root, 'engine') })).rejects.toThrow('inside Carrier');
  expect(git.calls).toHaveLength(asked); // a refused folder never reaches git
  git.failures.set('rev-parse --is-bare-repository --git-dir --git-common-dir --git-path FETCH_HEAD', { ok: false, code: null, stderr: 'git took too long' });
  await expect(client.request('workspace', { folder: repo })).rejects.toThrow('Git could not read that folder');
  client.close();
});

test('hostInfo, listProjects and listDirectory are answered by the host over its socket', async () => {
  const git = new FakeGit();
  await host(new FakeClock(), new FakeChatRunner(), git);
  const app = join(root, 'app');
  mkdirSync(join(app, '.git'), { recursive: true });
  git.repos.set(app, { head: 'main', branches: ['main'], origin: 'https://github.com/acme/app.git' });
  writeFileSync(join(root, 'projects.json'), JSON.stringify({ projects: [{ path: app, origin: 'added' }] }));
  const client = await connectControl(join(root, 'sessions', 'state', 'sessions.sock'));
  expect(client.hello.capabilities).toEqual(expect.arrayContaining(['hostInfo', 'listProjects', 'listDirectory']));
  expect(await client.request('hostInfo')).toMatchObject({ projectsFolder: join(root, 'projects'), carrierFolder: root });
  expect(await client.request('listProjects')).toEqual({ rev: expect.stringMatching(/^[0-9a-f]{16}$/), projects: [{ path: app, origin: 'added', status: 'ok', isGit: true, repo: 'acme/app' }] });
  expect(await client.request('listDirectory', { path: root })).toMatchObject({ path: root, entries: expect.arrayContaining([{ name: 'app', path: app, git: true, hidden: false }]) });
  await expect(client.request('listDirectory', { path: join(root, 'missing') })).rejects.toThrow('does not exist');
  client.close();
});

test('fetch runs git fetch origin --prune with a 60 second limit, answers the refreshed workspace and never tells what git said', async () => {
  const git = new FakeGit();
  await host(new FakeClock(), new FakeChatRunner(), git);
  mkdirSync(join(root, 'repo'));
  const repo = realpathSync(join(root, 'repo'));
  const fetched = join(root, 'FETCH_HEAD');
  writeFileSync(fetched, '');
  utimesSync(fetched, 1_700_000_000, 1_700_000_000);
  git.repos.set(repo, { head: 'main', branches: ['main'], remoteBranches: ['main'], origin: 'git@github.com:acme/app.git', fetchHead: fetched });
  const client = await connectControl(join(root, 'sessions', 'state', 'sessions.sock'));
  expect(client.hello.capabilities).toContain('fetch');
  const info = (await client.request('fetch', { folder: repo })) as { fetchedAt: number; branches: unknown[] };
  expect(info).toMatchObject({ folder: repo, git: true, fetchedAt: 1_700_000_000_000 });
  expect(git.calls.filter((call) => call.args[0] === 'fetch')).toEqual([{ folder: repo, args: ['fetch', 'origin', '--prune'], timeoutMs: 60_000 }]);

  const failure = 'fatal: unable to access https://user:ghp_secret@github.com/acme/app.git/';
  git.failures.set('fetch origin --prune', { ok: false, code: 128, stderr: failure });
  const failed = await client.request('fetch', { folder: repo }).catch((error: Error) => error.message);
  expect(failed).toBe('The fetch of origin failed');
  git.failures.set('fetch origin --prune', { ok: false, code: null, timedOut: true, stderr: 'git took too long' });
  await expect(client.request('fetch', { folder: repo })).rejects.toThrow('The fetch took too long and was stopped');

  git.repos.set(repo, { head: 'main', branches: ['main'] });
  git.failures.clear();
  await expect(client.request('fetch', { folder: repo })).rejects.toThrow('no origin remote');
  const plain = join(root, 'plain');
  mkdirSync(plain);
  await expect(client.request('fetch', { folder: plain })).rejects.toThrow('not a git repository');
  await expect(client.request('fetch', { folder: join(root, 'missing') })).rejects.toThrow('does not exist');
  client.close();
});

test('suggestName and checkName answer a free name, say why a name is invalid or taken in each of the three places, and refuse what is not a repository', async () => {
  const git = new FakeGit();
  await host(new FakeClock(), new FakeChatRunner(), git);
  mkdirSync(join(root, 'repo'));
  const repo = realpathSync(join(root, 'repo'));
  git.repos.set(repo, { head: 'main', branches: ['main', 'carrier/local-one'], remoteBranches: ['main', 'carrier/remote-one'], origin: 'git@github.com:acme/app.git' });
  mkdirSync(join(root, 'sessions', 'worktrees', 'acme', 'app', 'folder-one'), { recursive: true });
  const client = await connectControl(join(root, 'sessions', 'state', 'sessions.sock'));
  expect(client.hello.capabilities).toEqual(expect.arrayContaining(['suggestName', 'checkName']));

  const suggested = (await client.request('suggestName', { folder: repo })) as { name: string };
  expect(suggested.name).toMatch(/^[a-z]+-[a-z]+-[a-z]+$/);
  expect(await client.request('checkName', { folder: repo, name: suggested.name })).toEqual({ valid: true, free: true });
  expect(await client.request('checkName', { folder: repo, name: 'fresh-name' })).toEqual({ valid: true, free: true });
  expect(await client.request('checkName', { folder: repo, name: 'local-one' })).toEqual({ valid: true, free: false, reason: 'A branch called carrier/local-one already exists' });
  expect(await client.request('checkName', { folder: repo, name: 'remote-one' })).toEqual({ valid: true, free: false, reason: 'The remote already has a branch called carrier/remote-one' });
  expect(await client.request('checkName', { folder: repo, name: 'folder-one' })).toEqual({ valid: true, free: false, reason: 'A folder for that worktree already exists' });
  expect(await client.request('checkName', { folder: repo, name: 'Bad Name' })).toMatchObject({ valid: false, free: false, reason: expect.stringContaining('lowercase') });
  expect(await client.request('checkName', { folder: repo, name: 'a..b' })).toMatchObject({ valid: false, free: false, reason: expect.stringContaining('two dots') });
  expect(await client.request('checkName', { folder: repo, name: 'x'.repeat(61) })).toMatchObject({ valid: false });

  const plain = join(root, 'plain');
  mkdirSync(plain);
  git.repos.set(join(root, 'bare'), { head: null, branches: [], bare: true });
  mkdirSync(join(root, 'bare'));
  for (const folder of [plain, realpathSync(join(root, 'bare'))]) {
    await expect(client.request('suggestName', { folder })).rejects.toThrow('Worktrees need a git repository');
    await expect(client.request('checkName', { folder, name: 'fine' })).rejects.toThrow('Worktrees need a git repository');
  }
  await expect(client.request('suggestName', { folder: join(root, 'missing') })).rejects.toThrow('does not exist');
  client.close();
});

/** A host with a fake git, a base repository acme/app and CARRIER_HOME under the temporary root. */
async function worktreeHost(clock = new FakeClock()) {
  const git = new FakeGit();
  const claude = new FakeChatRunner();
  await host(clock, claude, git);
  mkdirSync(join(root, 'repo'));
  const repo = realpathSync(join(root, 'repo'));
  git.repos.set(repo, { head: 'feat/x', branches: ['main', 'feat/x'], remoteBranches: ['main', 'dev'], origin: 'git@github.com:acme/app.git', status: [' M a.ts'] });
  const client = await connectControl(join(root, 'sessions', 'state', 'sessions.sock'));
  const worktrees = join(root, 'sessions', 'worktrees');
  return { git, claude, client, repo, worktrees, base: git.repos.get(repo)! };
}
const worktreeAdds = (git: FakeGit) => git.calls.filter((call) => call.args[0] === 'worktree' && call.args[1] === 'add');

test('open with a worktree makes it under Carrier home on carrier/<name> from a local and from a remote branch, runs the session in it, leaves the base alone and lists the workspace', async () => {
  const { git, claude, client, repo, worktrees, base } = await worktreeHost();
  expect(client.hello.capabilities).toContain('open');
  const local = (await client.request('open', { agent: 'claude', folder: repo, worktree: { from: 'main', name: 'alpha' } })) as { session: any };
  const path = join(worktrees, 'acme', 'app', 'alpha');
  expect(local.session).toMatchObject({ folder: path, workspace: { kind: 'worktree', branch: 'carrier/alpha', from: 'main', base: repo, path } });
  expect(statSync(path).isDirectory()).toBe(true);
  expect(claude.opened[0]).toMatchObject({ folder: path });
  expect(worktreeAdds(git)).toEqual([{ folder: repo, args: ['worktree', 'add', '--no-track', '-b', 'carrier/alpha', path, 'refs/heads/main'], timeoutMs: 60_000 }]);

  const remote = (await client.request('open', { agent: 'claude', folder: repo, worktree: { from: 'origin/dev' } })) as { session: any };
  expect(remote.session.workspace).toMatchObject({ kind: 'worktree', from: 'origin/dev', base: repo });
  expect(remote.session.workspace.branch).toMatch(/^carrier\/[a-z]+-[a-z]+-[a-z]+$/); // a generated name
  expect(remote.session.workspace.path).toBe(join(worktrees, 'acme', 'app', remote.session.workspace.branch.slice('carrier/'.length)));
  expect(worktreeAdds(git)[1]!.args.at(-1)).toBe('refs/remotes/origin/dev');

  const plain = (await client.request('open', { agent: 'claude', folder: repo })) as { session: any };
  expect(plain.session).toMatchObject({ folder: repo, workspace: { kind: 'folder' } });
  const listed = ((await client.request('list')) as any).sessions;
  expect(listed.find((s: any) => s.id === local.session.id).workspace).toEqual(local.session.workspace);
  expect(listed.find((s: any) => s.id === plain.session.id).workspace).toEqual({ kind: 'folder' });
  const events = (await client.request('events', { sessionId: local.session.id, limit: 10 })) as any;
  expect(events.session.workspace).toEqual(local.session.workspace);

  // the base folder: same branch checked out, same changes, and git was only ever asked to add (never checkout, stash, commit, reset)
  expect(base).toMatchObject({ head: 'feat/x', status: [' M a.ts'] });
  const verbs = new Set(git.calls.map((call) => call.args.find((arg) => arg !== '--no-optional-locks')));
  expect([...verbs].filter((verb) => ['checkout', 'switch', 'stash', 'commit', 'reset', 'merge', 'clean'].includes(verb!))).toEqual([]);
  // what is made and changed is made in the base; reading the session's work (`diff`, `merge-base`, the branch checked out) reads its worktree
  expect(git.calls.filter((call) => !['diff', 'merge-base'].includes(call.args[0]!) && call.args.join(' ') !== 'rev-parse --abbrev-ref HEAD').every((call) => call.folder === repo)).toBe(true);

  // a repository without a GitHub origin goes under local/<folder name>
  mkdirSync(join(root, 'solo'));
  const solo = realpathSync(join(root, 'solo'));
  git.repos.set(solo, { head: 'main', branches: ['main'] });
  const opened = (await client.request('open', { agent: 'claude', folder: solo, worktree: { from: 'main', name: 'beta' } })) as { session: any };
  expect(opened.session.workspace.path).toBe(join(worktrees, 'local', 'solo', 'beta'));
  client.close();
});

test('open with a worktree refuses a folder that is not a repository, a bare one, an unlisted start, and an invalid or taken name, and leaves nothing', async () => {
  const { git, claude, client, repo, worktrees } = await worktreeHost();
  mkdirSync(join(worktrees, 'acme', 'app', 'folder-one'), { recursive: true });
  git.repos.set(repo, { head: 'main', branches: ['main', 'carrier/local-one'], remoteBranches: ['main', 'carrier/remote-one'], origin: 'git@github.com:acme/app.git' });
  const plain = join(root, 'plain');
  mkdirSync(plain);
  mkdirSync(join(root, 'bare'));
  git.repos.set(realpathSync(join(root, 'bare')), { head: null, branches: [], bare: true });
  const open = (folder: string, worktree: { from: string; name?: string }) => client.request('open', { agent: 'claude', folder, worktree });
  await expect(open(plain, { from: 'main' })).rejects.toThrow('Worktrees need a git repository');
  await expect(open(join(root, 'bare'), { from: 'main' })).rejects.toThrow('this one is bare');
  await expect(open(repo, { from: 'nope' })).rejects.toThrow('not one this repository lists');
  await expect(open(repo, { from: 'origin/HEAD' })).rejects.toThrow('not one this repository lists');
  await expect(open(repo, { from: '--orphan' })).rejects.toThrow('not one this repository lists');
  await expect(open(repo, { from: 'main', name: 'Bad Name' })).rejects.toThrow('lowercase');
  await expect(open(repo, { from: 'main', name: '--force' })).rejects.toThrow('must start with');
  await expect(open(repo, { from: 'main', name: 'a/../escape' })).rejects.toThrow('may only have');
  await expect(open(repo, { from: 'main', name: 'local-one' })).rejects.toThrow('A branch called carrier/local-one already exists');
  await expect(open(repo, { from: 'main', name: 'remote-one' })).rejects.toThrow('The remote already has a branch called carrier/remote-one');
  await expect(open(repo, { from: 'main', name: 'folder-one' })).rejects.toThrow('A folder for that worktree already exists');
  await expect(client.request('open', { agent: 'claude', folder: repo, worktree: { from: 'main', extra: 1 } })).rejects.toThrow('invalid request');
  expect(worktreeAdds(git)).toEqual([]);
  expect(claude.opened).toEqual([]);
  expect(((await client.request('list')) as any).sessions).toEqual([]);
  client.close();
});

test('a plan with a worktree starts from origin by default, follows worktreeStart as sessions.json says at each plan, and a wrong file keeps the last good value', async () => {
  const { git, client, repo } = await worktreeHost();
  const config = (text: string) => writeFileSync(join(root, 'sessions.json'), text);
  let planned = 0;
  const startOfNext = async (worktree: { startFrom?: 'remote' | 'local' } = {}) => {
    await client.request('open', { plan: { workspace: { kind: 'folder', folder: repo }, agent: 'claude', text: 'go', branch: 'main', worktree } });
    await vi.waitFor(() => expect(worktreeAdds(git)).toHaveLength(++planned));
    return worktreeAdds(git).at(-1)!.args.at(-1);
  };
  expect(await startOfNext()).toBe('refs/remotes/origin/main');
  config('{"worktreeStart":"local"}');
  expect(await startOfNext()).toBe('refs/heads/main');
  config('{"worktreeStart":"sideways"}');
  expect(await startOfNext()).toBe('refs/heads/main'); // the last good value
  expect(await startOfNext({ startFrom: 'remote' })).toBe('refs/remotes/origin/main');
  config('{}');
  expect(await startOfNext()).toBe('refs/remotes/origin/main');
});

test('a plan for a folder with a remote start fetches origin first, and falls back to the local branch with a notice when the fetch fails', async () => {
  const { git, client, repo, base } = await worktreeHost();
  const send = async (name: string) => {
    const { session } = (await client.request('open', { plan: { workspace: { kind: 'folder', folder: repo }, agent: 'claude', text: 'go', branch: 'main', worktree: { name } } })) as { session: { id: string } };
    await vi.waitFor(async () => expect(((await client.request('events', { sessionId: session.id, limit: 50 })) as any).events.some((event: any) => event.step === 'agent' && event.status === 'running')).toBe(true));
    return ((await client.request('events', { sessionId: session.id, limit: 50 })) as any).events as any[];
  };
  const verbs = () => git.calls.map((call) => call.args.slice(0, 2).join(' ')).filter((verb) => ['fetch origin', 'worktree add'].includes(verb));
  expect((await send('one')).filter((event) => event.kind === 'step').map((event) => `${event.step}:${event.status}`).slice(0, 4)).toEqual(['fetch:running', 'fetch:done', 'worktree:running', 'worktree:done']);
  expect(verbs()).toEqual(['fetch origin', 'worktree add']);
  expect(worktreeAdds(git)[0]!.args.at(-1)).toBe('refs/remotes/origin/main');
  base.behind = { main: 2 };
  git.failures.set('fetch origin --prune', { ok: false, code: 128, stderr: 'fatal' });
  const events = await send('two');
  expect(worktreeAdds(git)[1]!.args.at(-1)).toBe('refs/heads/main');
  expect(events.filter((event) => event.kind === 'step').map((event) => `${event.step}:${event.status}`).slice(0, 4)).toEqual(['fetch:running', 'fetch:done', 'worktree:running', 'worktree:done']);
  expect(events.filter((event) => event.kind === 'notice').map((event) => event.text)).toEqual(['The fetch of origin failed, so this worktree started from the local branch main, which is 2 commits behind origin/main.']);
  client.close();
});

test('a git failure while adding leaves no worktree, no branch and no session, and says so in words without what git said', async () => {
  const { git, claude, client, repo, worktrees, base } = await worktreeHost();
  const path = join(worktrees, 'acme', 'app', 'gamma');
  git.failures.set(['worktree', 'add', '--no-track', '-b', 'carrier/gamma', path, 'refs/heads/main'].join(' '), { ok: false, code: 128, stderr: 'fatal: https://user:ghp_secret@github.com/acme/app.git' });
  const failed = await client.request('open', { agent: 'claude', folder: repo, worktree: { from: 'main', name: 'gamma' } }).catch((error: Error) => error.message);
  expect(failed).toBe('Git could not create the worktree');
  expect(() => statSync(path)).toThrow();
  expect(base.branches).toEqual(['main', 'feat/x']);
  expect(claude.opened).toEqual([]);
  expect(((await client.request('list')) as any).sessions).toEqual([]);
  git.failures.clear();
  expect(await client.request('open', { agent: 'claude', folder: repo, worktree: { from: 'main', name: 'gamma' } })).toBeDefined(); // the name is free again
  client.close();
});

test('a failed add leaves alone the branch or folder that appeared after the name was checked', async () => {
  const { git, client, repo, worktrees, base } = await worktreeHost();
  const path = join(worktrees, 'acme', 'app', 'raced');
  const run = git.run.bind(git);
  // the person's own git makes the branch and the folder just after the name was checked free; the add then fails
  let raced = false;
  git.run = async (folder, args, options) => {
    if (raced === false && args[0] === 'rev-parse' && args.at(-1) === 'refs/heads/carrier/raced') {
      raced = true;
      base.branches.push('carrier/raced');
      mkdirSync(path, { recursive: true });
    }
    if (args[0] === 'worktree' && args[1] === 'add') return { ok: false, code: 128, stderr: 'fatal: already exists' };
    return run(folder, args, options);
  };
  await expect(client.request('open', { agent: 'claude', folder: repo, worktree: { from: 'main', name: 'raced' } })).rejects.toThrow('Git could not create the worktree');
  expect(raced).toBe(true);
  expect(base.branches).toContain('carrier/raced');
  expect(statSync(path).isDirectory()).toBe(true);
  client.close();
});

test('a session that cannot be created after the worktree exists takes the worktree, its branch and the conversation away', async () => {
  const { git, claude, client, repo, worktrees, base } = await worktreeHost();
  const db = new Database(join(root, 'sessions', 'state', 'sessions.db'));
  db.exec("create trigger no_sessions before insert on sessions begin select raise(abort, 'disk full'); end");
  await expect(client.request('open', { agent: 'claude', folder: repo, worktree: { from: 'main', name: 'delta' } })).rejects.toThrow('internal error');
  expect(() => statSync(join(worktrees, 'acme', 'app', 'delta'))).toThrow();
  expect(base.branches).toEqual(['main', 'feat/x']);
  expect(base.worktrees).toEqual([]);
  expect(claude.conversations.map((c) => c.closed)).toEqual([true]);
  expect(git.calls.map((call) => call.args.slice(0, 2).join(' '))).toEqual(expect.arrayContaining(['worktree add', 'worktree remove', 'branch -D']));

  // an option the provider does not offer refuses the open the same way
  db.exec('drop trigger no_sessions');
  db.close();
  await expect(client.request('open', { agent: 'claude', folder: repo, worktree: { from: 'main', name: 'delta' }, options: { mode: 'plan' } })).rejects.toThrow('no option "mode"');
  expect(() => statSync(join(worktrees, 'acme', 'app', 'delta'))).toThrow();
  expect(base.branches).toEqual(['main', 'feat/x']);
  client.close();
});

/** Opens a session in a worktree, and tells the fake what git would find in that folder. */
async function inWorktree(h: Awaited<ReturnType<typeof worktreeHost>>, name: string, found: { status?: string[]; unpushed?: number } = {}) {
  const { session } = (await h.client.request('open', { agent: 'claude', folder: h.repo, worktree: { from: 'main', name } })) as { session: { id: string; workspace: { path: string; branch: string } } };
  const { path, branch } = session.workspace;
  h.git.repos.set(path, { head: branch, branches: [branch], status: found.status, unpushed: { [branch]: found.unpushed ?? 0 } });
  return { id: session.id, path, branch };
}
const sessionRows = () => {
  const db = new Database(join(root, 'sessions', 'state', 'sessions.db'), { readonly: true });
  const found = db.prepare('select id from sessions').all() as { id: string }[];
  db.close();
  return found.map((row) => row.id);
};

test('deletePreview says null for a session in the base folder and the path, branch, dirty and unpushed for each worktree, for several at once', async () => {
  const h = await worktreeHost();
  const plain = (await h.client.request('open', { agent: 'claude', folder: h.repo })) as { session: { id: string } };
  const created = await inWorktree(h, 'only-created');
  const dirty = await inWorktree(h, 'dirty', { status: [' M a.ts', '?? b.ts'] });
  const ahead = await inWorktree(h, 'ahead', { unpushed: 3 });
  const preview = (...ids: string[]) => h.client.request('deletePreview', { sessionIds: ids });
  expect(await preview(plain.session.id)).toEqual({ sessions: [{ sessionId: plain.session.id, worktree: null }] });
  expect(await preview(created.id)).toEqual({ sessions: [{ sessionId: created.id, worktree: { path: created.path, branch: 'carrier/only-created', dirty: 0, unpushed: 0 } }] });
  expect(await preview(plain.session.id, dirty.id, ahead.id)).toEqual({
    sessions: [
      { sessionId: plain.session.id, worktree: null },
      { sessionId: dirty.id, worktree: { path: dirty.path, branch: 'carrier/dirty', dirty: 2, unpushed: 0 } },
      { sessionId: ahead.id, worktree: { path: ahead.path, branch: 'carrier/ahead', dirty: 0, unpushed: 3 } },
    ],
  });
  // it only reads: the branch is a full ref and the exclusion one value
  expect(h.git.calls.find((call) => call.args[0] === 'rev-list')!.args).toEqual(['rev-list', '--count', 'refs/heads/carrier/only-created', '--not', '--exclude=carrier/only-created', '--branches', '--remotes']);
  expect(h.git.calls.filter((call) => call.args[0] === 'worktree' && call.args[1] === 'remove')).toEqual([]);
  h.client.close();
});

test('deletePreview reads the worktrees one session at a time', async () => {
  const h = await worktreeHost();
  const ids = [(await inWorktree(h, 'one')).id, (await inWorktree(h, 'two')).id, (await inWorktree(h, 'three')).id];
  const run = h.git.run.bind(h.git);
  let running = 0;
  let most = 0;
  h.git.run = async (folder, args, options) => {
    running += 1;
    most = Math.max(most, running);
    await new Promise((done) => setTimeout(done, 5));
    running -= 1;
    return run(folder, args, options);
  };
  await h.client.request('deletePreview', { sessionIds: ids });
  expect(most).toBeLessThanOrEqual(2); // the two reads of one worktree, never those of several
  h.client.close();
});

test('deletePreview refuses the whole request when one id is unknown, and reads nothing', async () => {
  const h = await worktreeHost();
  const one = await inWorktree(h, 'known');
  const before = h.git.calls.length;
  await expect(h.client.request('deletePreview', { sessionIds: [one.id, '3f2b6a52-8f5e-4a63-9d5b-0a1d2c3e4f50'] })).rejects.toThrow('There is no such session');
  expect(h.git.calls).toHaveLength(before);
  h.client.close();
});

test('deletePreview of a worktree whose folder is gone counts 0 instead of failing', async () => {
  const h = await worktreeHost();
  const lost = await inWorktree(h, 'lost');
  rmSync(lost.path, { recursive: true });
  expect(await h.client.request('deletePreview', { sessionIds: [lost.id] })).toEqual({ sessions: [{ sessionId: lost.id, worktree: { path: lost.path, branch: 'carrier/lost', dirty: 0, unpushed: 0 } }] });
  h.client.close();
});

test('delete removes the worktree, then its branch, then the session with its events, and leaves the base folder and other branches alone', async () => {
  const h = await worktreeHost();
  const doomed = await inWorktree(h, 'doomed');
  const kept = await inWorktree(h, 'kept');
  const mark = h.git.calls.length;
  await h.client.request('delete', { sessionId: doomed.id });
  expect(h.git.calls.slice(mark).map((call) => ({ folder: call.folder, args: call.args }))).toEqual([
    { folder: h.repo, args: ['worktree', 'remove', '--force', doomed.path] },
    { folder: h.repo, args: ['rev-parse', '--verify', '--quiet', 'refs/heads/carrier/doomed'] },
    { folder: h.repo, args: ['branch', '-D', 'carrier/doomed'] },
  ]);
  expect(() => statSync(doomed.path)).toThrow();
  expect(h.base.branches).toEqual(['main', 'feat/x', 'carrier/kept']);
  expect(h.base.head).toBe('feat/x');
  expect(h.base.status).toEqual([' M a.ts']);
  expect(statSync(kept.path).isDirectory()).toBe(true);
  expect(sessionRows()).toEqual([kept.id]);
  h.client.close();
});

test('delete of a session in the base folder runs no git and removes only the session', async () => {
  const h = await worktreeHost();
  const plain = (await h.client.request('open', { agent: 'claude', folder: h.repo })) as { session: { id: string } };
  const mark = h.git.calls.length;
  await h.client.request('delete', { sessionId: plain.session.id });
  expect(h.git.calls.slice(mark)).toEqual([]);
  expect(sessionRows()).toEqual([]);
  h.client.close();
});

test('a worktree that cannot be removed stops the deletion with a reason in words, and the session stays; a branch that cannot be deleted does too', async () => {
  const h = await worktreeHost();
  const stuck = await inWorktree(h, 'stuck');
  h.git.failures.set(['worktree', 'remove', '--force', stuck.path].join(' '), { ok: false, code: 128, stderr: 'fatal: https://user:ghp_secret@github.com/acme/app.git' });
  const refusal = await h.client.request('delete', { sessionId: stuck.id }).catch((error: Error) => error.message);
  expect(refusal).toBe('Git could not remove the worktree, so the session was kept');
  expect(h.git.calls.some((call) => call.args[0] === 'branch' && call.args[1] === '-D')).toBe(false); // the order: no branch before the folder
  expect(sessionRows()).toEqual([stuck.id]);
  expect(h.base.branches).toContain('carrier/stuck');
  expect(statSync(stuck.path).isDirectory()).toBe(true);

  h.git.failures.clear();
  h.git.failures.set('branch -D carrier/stuck', { ok: false, code: 1, stderr: 'error' });
  await expect(h.client.request('delete', { sessionId: stuck.id })).rejects.toThrow('Git could not delete the branch of the worktree, so the session was kept');
  expect(sessionRows()).toEqual([stuck.id]);
  h.git.failures.clear();
  await h.client.request('delete', { sessionId: stuck.id }); // the folder is already gone: git only forgets it, and the branch goes
  expect(h.base.branches).not.toContain('carrier/stuck');
  expect(sessionRows()).toEqual([]);
  h.client.close();
});

test('when the base folder is gone the worktree folder is removed directly, the branch is left and the session goes', async () => {
  const h = await worktreeHost();
  const orphan = await inWorktree(h, 'orphan');
  rmSync(h.repo, { recursive: true });
  const mark = h.git.calls.length;
  await h.client.request('delete', { sessionId: orphan.id });
  expect(h.git.calls.slice(mark)).toEqual([]);
  expect(() => statSync(orphan.path)).toThrow();
  expect(h.base.branches).toContain('carrier/orphan');
  expect(sessionRows()).toEqual([]);
  h.client.close();
});

test('a record whose path lies outside the worktrees folder, or whose branch is not a carrier one, is refused and nothing is removed', async () => {
  const h = await worktreeHost();
  const victim = join(root, 'precious');
  mkdirSync(victim);
  writeFileSync(join(victim, 'file'), 'keep');
  const outside = await inWorktree(h, 'outside');
  const sneaky = await inWorktree(h, 'sneaky');
  const raw = new Database(join(root, 'sessions', 'state', 'sessions.db'));
  raw.prepare('update sessions set worktreePath = ? where id = ?').run(victim, outside.id);
  raw.prepare('update sessions set worktreePath = ? where id = ?').run(join(h.worktrees, '..', '..', 'precious'), sneaky.id);
  const dashed = await inWorktree(h, 'dashed');
  raw.prepare('update sessions set worktreeBranch = ? where id = ?').run('main', dashed.id);
  raw.close();
  const mark = h.git.calls.length;
  for (const id of [outside.id, sneaky.id, dashed.id]) await expect(h.client.request('delete', { sessionId: id })).rejects.toThrow('not one Carrier made, so nothing was removed');
  expect(h.git.calls.slice(mark)).toEqual([]);
  expect(readFileSync(join(victim, 'file'), 'utf8')).toBe('keep');
  expect(h.base.branches).toContain('main');
  expect(statSync(dashed.path).isDirectory()).toBe(true);
  expect(sessionRows()).toHaveLength(3);
  // the base folder gone does not turn a tampered record into a direct removal
  rmSync(h.repo, { recursive: true });
  await expect(h.client.request('delete', { sessionId: outside.id })).rejects.toThrow('not one Carrier made');
  expect(readFileSync(join(victim, 'file'), 'utf8')).toBe('keep');
  h.client.close();
});

test('archive and unarchive keep the worktree, its folder and its branch', async () => {
  const h = await worktreeHost();
  const kept = await inWorktree(h, 'archived');
  const mark = h.git.calls.length;
  await h.client.request('archive', { sessionId: kept.id, archived: true });
  await h.client.request('archive', { sessionId: kept.id, archived: false });
  expect(h.git.calls.slice(mark)).toEqual([]);
  expect(statSync(kept.path).isDirectory()).toBe(true);
  expect(h.base.branches).toContain('carrier/archived');
  expect(sessionRows()).toEqual([kept.id]);
  h.client.close();
});

const DAY = 86_400_000;
/** A session opened and closed by a client at the clock's time, then the host stopped: what a host that was off leaves behind. */
async function leaveIdleSession(clock: FakeClock) {
  const first = await host(clock);
  const client = await connectControl(join(root, 'sessions', 'state', 'sessions.sock'));
  const { session } = (await client.request('open', { agent: 'claude', folder: root })) as { session: { id: string } };
  await client.request('close', { sessionId: session.id });
  client.close();
  await first.stop();
  return session.id;
}
const archivedIds = async () => {
  const client = await connectControl(join(root, 'sessions', 'state', 'sessions.sock'));
  const { sessions } = (await client.request('list', { archived: true })) as { sessions: { id: string }[] };
  client.close();
  return sessions.map((s) => s.id);
};

test('the host archives at its start what is due, and again after an hour of its clock, with a client connected', async () => {
  const clock = new FakeClock();
  const id = await leaveIdleSession(clock);
  writeFileSync(join(root, 'sessions.json'), '{"deleteAfterDays":1000}'); // this test is about archiving
  clock.time = 40 * DAY; // the host was off for 40 days
  const first = await host(clock);
  expect(await archivedIds()).toEqual([id]);
  await first.stop();

  const second = await leaveIdleSession(clock); // active at day 40
  clock.time = 55 * DAY - 60_000; // a minute short of due at its start
  await host(clock);
  expect(await archivedIds()).toEqual([id]);
  await clock.advance(60 * 60_000);
  expect((await archivedIds()).sort()).toEqual([id, second].sort());
});

test('the pass reads sessions.json each time: a change is used by the next pass and a wrong file skips it, saying why', async () => {
  const clock = new FakeClock();
  const id = await leaveIdleSession(clock);
  clock.time = 20 * DAY;
  const config = (text: string) => writeFileSync(join(root, 'sessions.json'), text);
  config('{"archiveAfterDays":30,"deleteAfterDays":60}');
  const errors = vi.spyOn(console, 'error').mockImplementation(() => {});
  await host(clock);
  expect(await archivedIds()).toEqual([]);
  config('{"archiveAfterDays":0}');
  await clock.advance(60 * 60_000);
  expect(await archivedIds()).toEqual([]);
  expect(errors.mock.calls.flat().join('\n')).toContain('archiveAfterDays');
  config('{"archiveAfterDays":10,"deleteAfterDays":60}');
  await clock.advance(60 * 60_000);
  expect(await archivedIds()).toEqual([id]);
  errors.mockRestore();
});

test('the host deletes at its start what is due for deletion, and again after an hour of its clock', async () => {
  const clock = new FakeClock();
  const first = await leaveIdleSession(clock);
  clock.time = 30 * DAY - 60_000; // a minute short of 30 days at the host's start
  await host(clock);
  expect(await archivedIds()).toEqual([first]);
  await clock.advance(60 * 60_000);
  expect(await archivedIds()).toEqual([]);
  expect(sessionRows()).toEqual([]);
});

test('list says the delete date from the ages in sessions.json, read at each request, and a wrong file keeps the last good ages', async () => {
  const clock = new FakeClock();
  const id = await leaveIdleSession(clock);
  const config = (text: string) => writeFileSync(join(root, 'sessions.json'), text);
  config('{"archiveAfterDays":1,"deleteAfterDays":40}');
  clock.time = 2 * DAY;
  await host(clock); // archives it at its start
  const deleteAt = async () => {
    const client = await connectControl(join(root, 'sessions', 'state', 'sessions.sock'));
    const { sessions } = (await client.request('list', { archived: true })) as { sessions: { id: string; deleteAt: number | null }[] };
    client.close();
    return sessions.find((s) => s.id === id)!.deleteAt;
  };
  expect(await deleteAt()).toBe(40 * DAY);
  config('{"archiveAfterDays":1,"deleteAfterDays":50}');
  expect(await deleteAt()).toBe(50 * DAY);
  config('{"archiveAfterDays":0}');
  expect(await deleteAt()).toBe(50 * DAY);
  config('{"archiveAfterDays":1,"deleteAfterDays":"never"}');
  expect(await deleteAt()).toBeNull();
});

test('stopping the host while a pass waits in git lets the pass finish without deleting or cleaning anything, and no pass runs an hour later', async () => {
  const clock = new FakeClock();
  const h = await worktreeHost(clock);
  const first = await inWorktree(h, 'first');
  const second = await inWorktree(h, 'second');
  await h.client.request('close', { sessionId: first.id });
  await h.client.request('close', { sessionId: second.id });
  let release = () => {};
  let reached = () => {};
  const gate = new Promise<void>((resolve) => (release = resolve));
  const arrived = new Promise<void>((resolve) => (reached = resolve));
  const run = h.git.run.bind(h.git);
  h.git.run = async (folder, args, options) => (reached(), await gate, run(folder, args, options));
  const pass = clock.advance(31 * DAY); // the hourly passes run until one waits in git for the first session: the cleanup at day 15, or the delete at day 30
  await arrived;
  const errors = vi.spyOn(console, 'error').mockImplementation(() => {});
  const stopping = stops.at(-1)!();
  release();
  await Promise.all([pass, stopping]);
  expect(errors).not.toHaveBeenCalled();
  expect(sessionRows().sort()).toEqual([first.id, second.id].sort());
  expect(existsSync(first.path) && existsSync(second.path)).toBe(true);
  h.git.calls.length = 0;
  await clock.advance(2 * 60 * 60_000);
  expect(h.git.calls).toEqual([]); // no pass was armed again
  errors.mockRestore();
});

test('the providers request answers over the socket the accounts with their state, what is found with no account and the servers; a wrong providers.json answers the problem and the host keeps running', async () => {
  const machine: Machine = {
    resolveBinary: (name) => {
      if (name === 'agy') throw new Error('not on the PATH');
      return `/opt/bin/${name}`;
    },
    version: async () => '1.0',
    login: async (_harness, configDir) => (configDir === undefined ? 'in' : 'out'),
    localModels: async () => Promise.reject(new Error('down')),
  };
  const started = await startSessionsHost({ installLogging: () => {}, clock: new FakeClock(), exit: vi.fn(), signals: false, runners: { claude: new FakeChatRunner() }, binaryFound: () => true, machine });
  stops.push(started.stop);
  const client = await connectControl(join(root, 'sessions', 'state', 'sessions.sock'));
  expect(client.hello.capabilities).toContain('providers');
  writeFileSync(join(root, 'providers.json'), JSON.stringify({ providers: { claude: { harness: 'claude' }, 'claude-work': { harness: 'claude', configDir: '/logins/work' } } }));
  expect(await client.request('providers')).toEqual({
    accounts: [
      { name: 'claude', harness: 'claude', found: true, path: '/opt/bin/claude', version: '1.0', state: 'ready' },
      { name: 'claude-work', harness: 'claude', configDir: '/logins/work', found: true, path: '/opt/bin/claude', version: '1.0', state: 'signedOut' },
    ],
    unadded: [{ harness: 'codex', path: '/opt/bin/codex', version: '1.0' }],
    servers: [{ kind: 'lmstudio', running: false, models: [] }, { kind: 'ollama', running: false, models: [] }],
  });
  writeFileSync(join(root, 'providers.json'), JSON.stringify({ providers: { claude: { harness: 'claude', autoCompact: '300000' } } }));
  expect(await client.request('providers')).toMatchObject({ accounts: [], problem: { path: 'providers.claude.autoCompact' } });
  expect(await client.request('list')).toEqual({ sessions: [] });
  client.close();
});

test('usage answers over the socket the quotas of each account and the history read from its folders, a price override changes the cost and survives in sessions.db, and a wrong providers.json is refused in words', async () => {
  const { realHistoryPorts } = await import('../usage/real.ts');
  const clock = new FakeClock();
  clock.time = Date.UTC(2026, 10, 13, 12);
  const claudeDir = join(root, 'claude');
  mkdirSync(join(claudeDir, 'projects', 'app'), { recursive: true });
  const line = { type: 'assistant', sessionId: 's1', requestId: 'r1', timestamp: new Date(clock.time - 3_600_000).toISOString(), cwd: '/work/app', message: { id: 'm1', model: 'claude-sonnet-4-5', usage: { input_tokens: 1_000_000, output_tokens: 0 } } };
  writeFileSync(join(claudeDir, 'projects', 'app', 's1.jsonl'), `${JSON.stringify(line)}\n`);
  writeFileSync(join(root, 'providers.json'), JSON.stringify({ providers: { 'claude-work': { harness: 'claude', configDir: claudeDir, displayName: 'Work' } } }));
  const ports = {
    clock,
    http: async () => ({ status: 200, json: {} }),
    run: async () => ({ code: 0, stdout: '{}' }),
    spawnRpc: () => {
      throw new Error('no child in this test');
    },
    files: { read: async () => Promise.reject(Object.assign(new Error('gone'), { code: 'ENOENT' })) },
    keychain: async () => undefined,
    localModels: async () => Promise.reject(new Error('down')),
  };
  const started = await startSessionsHost({ installLogging: () => {}, clock, exit: vi.fn(), signals: false, runners: { claude: new FakeChatRunner() }, binaryFound: () => true, usage: { ports, history: realHistoryPorts } });
  stops.push(started.stop);
  const client = await connectControl(join(root, 'sessions', 'state', 'sessions.sock'));
  expect(client.hello.capabilities).toEqual(expect.arrayContaining(['usage', 'usageOverride']));

  const before = (await client.request('usage', { days: 7 })) as any;
  expect(before.checkedAt).toBe(clock.time);
  expect(before.quotas.map((q: any) => [q.account, q.displayName, q.provider, q.status])).toEqual([['claude-work', 'Work', 'claude', 'missing'], ['local', 'Local servers', 'local', 'unavailable']]);
  expect(before.summary).toMatchObject({ tokens: { input: 1_000_000 }, costUsd: 3, turns: 1 });
  expect(before.daily).toHaveLength(7);
  expect(before.byModel).toMatchObject([{ model: 'claude-sonnet-4-5', provider: 'claude', costStatus: 'priced' }]);
  expect(before.byWorkspace).toMatchObject([{ workspace: '/work/app', source: 'external' }]);
  expect(before.catalogModels).toContain('claude-sonnet-4-5');
  expect(await client.request('usage', { days: 7, provider: 'codex' })).toMatchObject({ quotas: [], summary: { turns: 0 } });
  expect(await client.request('usage', { days: 7, account: 'local', source: 'chat' })).toMatchObject({ quotas: [{ account: 'local' }], summary: { turns: 0 } });

  expect(await client.request('usageOverride', { model: 'claude-sonnet-4-5', action: 'local' })).toEqual({ model: 'claude-sonnet-4-5', action: 'local' });
  expect(((await client.request('usage', { days: 7 })) as any).summary.costUsd).toBe(0);
  await client.request('usageOverride', { model: 'claude-sonnet-4-5', action: 'custom', inputPerMillionUsd: 2, outputPerMillionUsd: 4 });
  expect(((await client.request('usage', { days: 7 })) as any).summary.costUsd).toBe(2);
  await client.request('usageOverride', { model: 'claude-sonnet-4-5', action: 'clear' });
  expect(((await client.request('usage', { days: 7 })) as any).summary.costUsd).toBe(3);

  writeFileSync(join(root, 'providers.json'), JSON.stringify({ providers: { claude: { harness: 'claude', autoCompact: '300000' } } }));
  await expect(client.request('usage')).rejects.toThrow('providers.claude.autoCompact');
  expect(await client.request('list')).toEqual({ sessions: [] });
  expect(existsSync(join(root, 'engine'))).toBe(false); // the usage never started an engine nor made its folder
  client.close();
});

// The sessions MCP: up before the socket, one token per conversation, down with the socket.
const callMcp = (mcp: { url: string; token: string }, method: string, params?: object) =>
  fetch(mcp.url, { method: 'POST', headers: { authorization: `Bearer ${mcp.token}`, 'content-type': 'application/json' }, body: JSON.stringify({ jsonrpc: '2.0', id: 1, method, params }) });

test('the host serves the sessions MCP to the conversation it opened: capabilities answers for that session, the token ends with the session, and stop closes the endpoint', async () => {
  const claude = new FakeChatRunner();
  const { stop } = await host(new FakeClock(), claude);
  const work = join(root, 'w');
  mkdirSync(work);
  const client = await connectControl(join(root, 'sessions', 'state', 'sessions.sock'));
  const { session } = (await client.request('open', { agent: 'claude', folder: work })) as { session: { id: string } };
  const mcp = claude.opened[0]!.mcp!;
  expect(mcp).toMatchObject({ serverName: 'carrier-sessions', url: expect.stringMatching(/^http:\/\/127\.0\.0\.1:\d+\/mcp$/) });
  const listed = (await (await callMcp(mcp, 'tools/list')).json()) as any;
  expect(listed.result.tools.map((t: any) => t.name)).toEqual(['capabilities', 'history', 'agents', 'delegate_start', 'delegate_wait']); // a conversation in any mode may delegate
  const called = (await (await callMcp(mcp, 'tools/call', { name: 'capabilities' })).json()) as any;
  expect(called.result.isError).toBe(false);
  expect(JSON.parse(called.result.content[0].text).session).toMatchObject({ id: session.id, agent: 'claude' });
  await client.request('close', { sessionId: session.id });
  expect((await callMcp(mcp, 'ping')).status).toBe(401);

  await client.request('open', { agent: 'claude', folder: work });
  const live = claude.opened[1]!.mcp!;
  expect((await callMcp(live, 'ping')).status).toBe(200);
  client.close();
  await stop();
  await expect(callMcp(live, 'ping')).rejects.toThrow();
});

test('a host whose MCP cannot bind keeps running: sessions open without it and say so in a notice', async () => {
  const claude = new FakeChatRunner();
  const started = await startSessionsHost({ installLogging: () => {}, clock: new FakeClock(), exit: vi.fn(), signals: false, runners: { claude }, binaryFound: () => true, startMcp: async () => { throw new Error('EADDRINUSE'); } });
  stops.push(started.stop);
  const work = join(root, 'w');
  mkdirSync(work);
  const client = await connectControl(join(root, 'sessions', 'state', 'sessions.sock'));
  const { session } = (await client.request('open', { agent: 'claude', folder: work })) as { session: { id: string } };
  expect(claude.opened[0]!.mcp).toBeUndefined();
  const { events } = (await client.request('events', { sessionId: session.id, limit: 50 })) as any;
  expect(events.map((e: any) => e.kind)).toEqual(['notice']);
  client.close();
});

/** A raw line client of the sessions socket: what it is sent, in order, notices and replies alike. */
async function lines() {
  const socket = connect(join(root, 'sessions', 'state', 'sessions.sock'));
  socket.setEncoding('utf8');
  const got: any[] = [];
  let buffer = '';
  socket.on('data', (chunk: string) => {
    buffer += chunk;
    for (let at = buffer.indexOf('\n'); at >= 0; at = buffer.indexOf('\n')) {
      got.push(JSON.parse(buffer.slice(0, at)));
      buffer = buffer.slice(at + 1);
    }
  });
  stops.push(async () => void socket.destroy());
  await vi.waitFor(() => expect(got[0]).toMatchObject({ event: 'hello' }));
  const ask = async (request: object) => {
    const before = got.length;
    socket.write(`${JSON.stringify(request)}\n`);
    await vi.waitFor(() => expect(got.length).toBeGreaterThan(before));
    return got.slice(before).find((line) => 'id' in line);
  };
  return { got, ask, hello: got[0] };
}

test('offers answers from providers.json as it is now, and an edit through the host moves its revision and says so to a connection subscribed to the offers, once', async () => {
  writeFileSync(join(root, 'providers.json'), JSON.stringify({ providers: { claude: { harness: 'claude' } } }));
  await host();
  const c = await lines();
  expect(c.hello.capabilities).toContain('offers');
  const first = (await c.ask({ id: 1, cmd: 'offers' })).data;
  expect(first.accounts).toEqual([{ name: 'claude', harness: 'claude', found: true }]);
  expect(first.agents).toEqual([{ name: 'claude', harness: 'claude', account: 'claude', found: true }]);
  await c.ask({ id: 2, cmd: 'subscribe', offers: true });
  // the same file written again says nothing
  await c.ask({ id: 3, cmd: 'editAccount', name: 'claude', changes: {} });
  // a new look says it, with the revision the next `offers` answers
  await c.ask({ id: 4, cmd: 'editAccount', name: 'claude', changes: { color: 'indigo', label: 'Mine' } });
  await vi.waitFor(() => expect(c.got.filter((line) => line.topic === 'offers')).toHaveLength(1));
  const notice = c.got.find((line) => line.topic === 'offers');
  const second = (await c.ask({ id: 5, cmd: 'offers' })).data;
  expect(notice).toEqual({ event: 'changed', topic: 'offers', rev: second.rev });
  expect(second.rev).not.toBe(first.rev);
  expect(second.accounts).toEqual([{ name: 'claude', harness: 'claude', found: true, label: 'Mine', color: 'indigo' }]);
  // back to what it was: the revision is the first one again
  await c.ask({ id: 6, cmd: 'editAccount', name: 'claude', changes: { color: null, label: null } });
  expect((await c.ask({ id: 7, cmd: 'offers' })).data.rev).toBe(first.rev);
});
