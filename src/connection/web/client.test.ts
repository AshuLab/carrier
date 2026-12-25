import { execFileSync } from 'node:child_process';
import { existsSync, mkdirSync, mkdtempSync, readFileSync, realpathSync, rmSync, writeFileSync } from 'node:fs';
import { tmpdir } from 'node:os';
import { join } from 'node:path';
import { afterEach, beforeEach, expect, test, vi } from 'vitest';
import { WebSocket } from 'ws';
import { conversations } from '../../../web/src/core/chat/conversations.ts';
import { sessionFiles } from '../../../web/src/core/chat/files.ts';
import { conversationStore, activityOf } from '../../../web/src/core/chat/conversation.ts';
import { catalogStore } from '../../../web/src/core/host/catalog.ts';
import { newSessionStore } from '../../../web/src/core/new-session/new-session.ts';
import { canSend } from '../../../web/src/core/new-session/state.ts';
import { hostConnection } from '../../../web/src/core/host/host.ts';
import { cleanupOf, losesWork, projectRefsStore, removalOf } from '../../../web/src/core/projects/project-refs.ts';
import { projectsStore } from '../../../web/src/core/projects/projects.ts';
import { roleRows } from '../../../web/src/core/settings/roles.ts';
import { settingsStore } from '../../../web/src/core/settings/settings.ts';
import { usageStore } from '../../../web/src/core/usage/usage.ts';
import { sessionsStore } from '../../../web/src/core/sessions/sessions.ts';
import type { OpenTransport } from '../../../web/src/connection/transport.ts';
import { sessionsPlacesOf, sessionsSocketIn } from '../../config/places.ts';
import type { Machine } from '../../doctor/detect.ts';
import { realClock } from '../../orchestration/clock.ts';
import { FakeChatRunner, FakeGit, type FakeConversation } from '../../sessions/fake.ts';
import { startSessionsHost } from '../../sessions/host.ts';
import type { UsageDeps } from '../../usage/service.ts';
import { webAccess } from './access.ts';
import { startWebServer } from './server.ts';

// The web client against the real sessions service through the real `carrier web`; only the agent is a fake.

let root: string;
let ends: (() => unknown)[];
beforeEach(() => {
  root = mkdtempSync(join(tmpdir(), 'wc-')); // short: a socket path holds 103 bytes on macOS
  vi.stubEnv('CARRIER_HOME', root);
  ends = [];
});
afterEach(async () => {
  for (const end of ends.reverse()) await end();
  rmSync(root, { recursive: true, force: true });
  vi.unstubAllEnvs();
});

const down = async () => Promise.reject(new Error('down'));
/** What the service reads from this machine: a Claude that is signed in, and nothing else. */
const machine: Machine = { resolveBinary: (name) => `/opt/bin/${name}`, version: async () => '1.0', login: async () => 'in', localModels: down };
const usage: Pick<UsageDeps, 'ports' | 'history'> = {
  ports: { clock: realClock, http: down, run: down, spawnRpc: () => { throw new Error('no child in this test'); }, files: { read: down }, keychain: async () => undefined, localModels: down },
  history: { files: { list: async () => [], stat: down, read: down }, openReadonly: () => undefined },
};

async function carrier({ realGit = false } = {}) {
  const claude = new FakeChatRunner();
  const git = new FakeGit();
  const service = await startSessionsHost({ installLogging: () => {}, clock: realClock, exit: vi.fn(), signals: false, runners: { claude }, ...(realGit === false && { git }), binaryFound: () => true, machine, usage, github: { repos: async () => ({ repos: [], hasMore: false }), login: async () => 'me', branches: async () => ({ default: 'main', branches: [], hasMore: false }) } });
  ends.push(service.stop);
  const page = join(root, 'page');
  const work = join(root, 'work');
  mkdirSync(page);
  mkdirSync(work);
  writeFileSync(join(page, 'index.html'), '');
  const access = webAccess();
  const sessions = sessionsSocketIn(sessionsPlacesOf(root).state);
  const web = await startWebServer({ port: 0, folder: page, access, sockets: { engine: join(root, 'none.sock'), sessions }, startFleet: async () => ({}) });
  ends.push(web.close);
  const token = access.redeem(access.newCode())!;

  let socket!: WebSocket;
  const open: OpenTransport = (name, on) => {
    socket = new WebSocket(`ws://127.0.0.1:${web.port}/${name}`, ['carrier', `token.${token}`], { origin: `http://127.0.0.1:${web.port}` });
    socket.on('message', (data) => on.message(String(data)));
    socket.on('close', () => on.ended('lost'));
    socket.on('error', () => {});
    return { send: (text) => socket.send(text), close: () => socket.close() };
  };
  const host = hostConnection(open, 50);
  host.start();
  ends.push(host.stop);

  const catalog = catalogStore(host);
  const draft = newSessionStore(host, catalog);
  catalog.start();
  draft.start();
  await eventually(() => expect([draft.state().agent, draft.state().loadingOptions]).toEqual(['claude', false]));
  return { host, claude, git, work, draft, catalog, ready: () => canSend(draft.state(), catalog.state()), agent: () => claude.conversations.at(-1) as FakeConversation, cut: () => socket.terminate() };
}

/** A session in a plain folder whose agent answered its first message. */
async function conversation() {
  const all = await carrier();
  all.claude.setup = (agent) => void (agent.reply = (text) => void (text === 'begin' && agent.emit({ kind: 'turn_end', outcome: 'ok' })));
  await all.draft.chooseFolder(all.work);
  all.draft.setText('begin');
  const { sessionId } = (await all.draft.send())!;
  await eventually(() => expect(all.agent().sent).toEqual(['begin']));
  return { ...all, sessionId };
}

const eventually = (check: () => void) => vi.waitFor(check, { timeout: 5000, interval: 10 });

test('a message, its answer as it is written, an approval, a stop and a cut connection, as the person sees them', async () => {
  const { host, sessionId, agent, cut } = await conversation();
  const list = sessionsStore(host);
  const chat = conversationStore(host, sessionId);
  list.start();
  chat.start();
  const rowState = () => list.state().sessions.find((session) => session.id === sessionId)?.state;
  let begun = 0;
  const texts = () => chat.state().events.slice(begun).map((event) => `${event.kind}${'text' in event ? `:${event.text}` : ''}`);
  await eventually(() => expect([chat.state().loaded, rowState()]).toEqual([true, 'idle']));
  begun = chat.state().events.length;

  await chat.send('hello');
  expect(agent().sent).toEqual(['begin', 'hello']);
  await eventually(() => expect([activityOf(chat.state().session), rowState()]).toEqual(['working', 'working']));
  agent().emit({ kind: 'delta', text: 'Hi ' });
  await eventually(() => expect(chat.state().streaming).toBe('Hi '));
  agent().emit({ kind: 'delta', text: 'there' });
  await eventually(() => expect(chat.state().streaming).toBe('Hi there'));

  agent().emit({ kind: 'approval', approvalId: 'x', tool: 'Bash', arg: 'ls', choices: [{ id: 'yes', label: 'Allow', allow: true }] });
  await eventually(() => expect([activityOf(chat.state().session), rowState(), chat.state().approvals.map((approval) => approval.approvalId)]).toEqual(['waiting', 'waiting_approval', ['x']]));
  await chat.answer('x', 'yes');
  expect(agent().answers).toEqual([{ approvalId: 'x', choiceId: 'yes' }]);
  await eventually(() => expect(chat.state().approvals).toEqual([]));

  // what happens while the connection is cut is there when it is back, once
  cut();
  await eventually(() => expect(host.state().status).toBe('lost'));
  agent().emit({ kind: 'assistant', text: 'Hi there' });
  await eventually(() => expect(texts()).toEqual(['user:hello', 'approval', 'approval_answered', 'assistant:Hi there']));
  expect(chat.state().streaming).toBe('');

  await expect(chat.send('and now?')).rejects.toMatchObject({ code: expect.stringMatching(/^session\./) }); // a turn is open
  await chat.interrupt();
  expect(agent().interrupts).toBe(1);
  await eventually(() => expect([activityOf(chat.state().session), rowState(), texts().at(-1)]).toEqual(['idle', 'idle', 'turn_end']));
});

test('a long transcript opens at its end and is read backwards to its first event with none missing or repeated', async () => {
  const { host, sessionId, agent } = await conversation();
  const chat = conversationStore(host, sessionId);
  const heavy = 'x'.repeat(4000);
  for (let n = 0; n < 450; n++) agent().emit({ kind: 'assistant', text: `${n} ${heavy}` });
  chat.start();
  await eventually(() => expect(chat.state().loaded).toBe(true));
  while (chat.state().hasOlder) await chat.loadOlder();
  const numbers = chat.state().events.flatMap((event) => (event.kind === 'assistant' ? [Number(event.text.split(' ')[0])] : []));
  expect(numbers).toEqual(Array.from({ length: 450 }, (_, n) => n));
});

test('a session in a new worktree with a file: nothing is made before it is sent, and a step that fails is tried again', async () => {
  const { host, claude, git, work, draft, ready, agent } = await carrier();
  git.repos.set(realpathSync(work), { head: 'main', branches: ['main', 'dev'] });
  await draft.chooseFolder(work);
  await draft.useWorktree(true);
  draft.setName('mine');
  draft.chooseBranch('dev');
  const bytes = Uint8Array.from({ length: 70_000 }, (_, n) => n % 251); // three chunks
  draft.files.attach([{ name: 'a b.bin', size: bytes.length, read: async (from, to) => bytes.slice(from, to) }]);
  await eventually(() => expect([ready(), draft.state().nameState]).toEqual([true, 'free']));
  expect(git.calls.some(({ args }) => args.includes('add'))).toBe(false);

  claude.refuseOpen = { nth: claude.opened.length + 1, with: 'not now' };
  const { sessionId, message } = (await draft.send())!;
  expect(message).toMatch(/^Attached files:\n- \/.*a b\.bin$/);
  const chat = conversationStore(host, sessionId);
  chat.start();
  await eventually(() => expect(chat.state().session?.preparation).toBe('failed'));
  expect(chat.state().events.findLast((event) => event.kind === 'step')).toMatchObject({ step: 'agent', status: 'failed' });
  await chat.retryPreparation();
  await eventually(() => expect(agent()?.sent).toHaveLength(1));
  expect(readFileSync(agent().sent[0]!.split('\n- ')[1]!)).toEqual(Buffer.from(bytes));
  expect(claude.opened.at(-1)!.folder).toMatch(/worktrees\/local\/work\/mine$/);
});

test('a session that is cancelled comes back to the draft with its place, its words and its file, and a draft that is kept is on the list', async () => {
  const { host, git, work, draft, claude } = await carrier();
  git.repos.set(realpathSync(work), { head: 'main', branches: ['main'] });
  let release!: () => void;
  git.worktreePending = new Promise((resolve) => (release = resolve));
  ends.push(() => release());
  await draft.chooseFolder(work);
  await draft.useWorktree(true);
  const { name } = draft.state();
  draft.files.attach([{ name: 'a.txt', size: 2, read: async () => new Uint8Array([104, 105]) }]);
  await draft.files.settle();
  draft.setText('go');
  const opened = claude.opened.length;
  const { sessionId } = (await draft.send())!;
  const list = sessionsStore(host);
  list.start();
  await eventually(() => expect(list.state().sessions.map(({ id, preparation }) => [id, preparation])).toEqual([[sessionId, 'running']]));
  draft.setText('typed since');

  const chat = conversationStore(host, sessionId);
  await draft.restore((await chat.cancelPreparation())!);
  expect(draft.state()).toMatchObject({ text: 'go\ntyped since', worktree: true, name, files: [{ name: 'a.txt' }], place: { kind: 'folder' } });
  const { path } = draft.state().files[0]!.copy!;
  expect(readFileSync(path, 'utf8')).toBe('hi');
  await eventually(() => expect(list.state().sessions).toEqual([]));
  expect(claude.opened.length).toBe(opened);

  await draft.leave();
  expect(draft.state().text).toBe('');
  await eventually(() => expect(list.state().drafts).toMatchObject([{ text: 'go\ntyped since', files: [{ name: 'a.txt', path }], plan: { worktree: true, worktreeName: name } }]));
  await draft.openDraft(list.state().drafts[0]!);
  expect(draft.state()).toMatchObject({ text: 'go\ntyped since', worktree: true, name });
  expect(existsSync(path)).toBe(true);
});

test('the message box: a steer, a message that waits for the turn with its session off the screen, a draft another client finds, and the files', async () => {
  const { host, sessionId, agent, work } = await conversation();
  const kept = new Map<string, string>();
  const memory = { getItem: (key: string) => kept.get(key) ?? null, setItem: (key: string, value: string) => void kept.set(key, value), removeItem: (key: string) => void kept.delete(key) };
  const all = conversations(host, memory);
  const { box, conversation: chat } = all.show(sessionId);
  await eventually(() => expect([chat.state().loaded, activityOf(chat.state().session)]).toEqual([true, 'idle']));

  box.setText('hello');
  await box.submit();
  expect(agent().sent.at(-1)).toBe('hello');
  expect([box.state().sending, activityOf(chat.state().session)]).toEqual([undefined, 'working']);
  box.setText('look here too');
  await box.submit();
  expect(agent().steered).toEqual(['look here too']);
  box.setText('and this');
  await box.submit('queue');
  expect(box.state()).toMatchObject({ text: '', queued: 'and this', problem: undefined });
  all.hide(sessionId);
  agent().emit({ kind: 'turn_end', outcome: 'ok' });
  await eventually(() => expect(agent().sent.at(-1)).toBe('and this'));
  agent().emit({ kind: 'turn_end', outcome: 'ok' });

  const mine = all.show(sessionId);
  await eventually(() => expect(mine.conversation.state().loaded).toBe(true));
  mine.box.setText('half a thought');
  all.hide(sessionId);
  const list = sessionsStore(host);
  list.start();
  await eventually(() => expect(list.state().sessions.find(({ id }) => id === sessionId)?.draft?.text).toBe('half a thought'));
  const other = conversations(host, memory).show(sessionId);
  await eventually(() => expect(other.box.state().text).toBe('half a thought'));

  writeFileSync(join(work, 'a.txt'), 'one');
  const files = sessionFiles(host, sessionId);
  const [folder, file] = [files.folder(''), files.file('a.txt')];
  folder.start();
  file.start();
  await eventually(() => expect([folder.state().value?.entries.map(({ name }) => name), file.state().value]).toMatchObject([['a.txt'], { state: 'text', text: 'one' }]));
  writeFileSync(join(work, 'a.txt'), 'two');
  await eventually(() => expect(file.state().value).toMatchObject({ text: 'two' }));
});

test('settings: an account, the setup of Fleet, a role of one repository and a refusal, each read back as the host has it', async () => {
  const { host } = await carrier();
  const settings = settingsStore(host);
  for (const reading of [settings.fleet, settings.accounts, settings.sessions]) reading.start();
  await eventually(() => expect(settings.fleet.state().value?.exists).toBe(false));

  await settings.change('add', 'addAccount', { account: { name: 'work', harness: 'claude' } });
  await eventually(() => expect(settings.accounts.state().value?.accounts.map(({ name }) => name)).toContain('work'));
  expect(await settings.change('add', 'addAccount', { account: { name: 'work', harness: 'claude' } })).toBeUndefined();
  expect(settings.changes.state()).toMatchObject({ saving: [], problems: { add: { code: 'account.taken' } } });

  const role = { identity: { kind: 'gh' as const }, provider: 'work' };
  await settings.change('setup', 'createEngineConfig', { author: role, reviewer: role, repos: [] });
  expect(settings.changes.state().problems.setup).toBeUndefined();
  await eventually(() => expect(settings.fleet.state().value?.exists).toBe(true));
  await settings.change('author', 'editRole', { role: 'author', changes: { model: 'other' } });
  expect(settings.changes.state().fleet).toEqual({ engine: 'notRunning' });
  const rows = () => {
    const read = settings.fleet.state().value;
    return read?.exists ? roleRows(read.config, ['work']) : [];
  };
  await eventually(() => expect(rows().map(({ key, value, problems }) => [key, value.model === 'other', problems])).toEqual([['author', true, []], ['reviewer', false, []]]));

  await settings.change('days', 'editSessionsSettings', { changes: { archiveAfterDays: 9 } });
  await eventually(() => expect(settings.sessions.state().value?.settings.archiveAfterDays).toBe(9));

  const usage = usageStore(host);
  await usage.filter({ days: 7, source: 'chat', search: ' ' });
  expect(usage.state()).toMatchObject({ loading: false, problem: undefined, value: { byModel: [] } });
});

test('projects: added once, changed, and its finished branches removed while the ones that hold work stay', async () => {
  const { host, work, catalog } = await carrier({ realGit: true });
  const git = (...args: string[]) => execFileSync('git', ['-c', 'user.name=t', '-c', 'user.email=t@t', ...args], { cwd: work, stdio: 'pipe' });
  git('init', '-q', '-b', 'main');
  git('commit', '-q', '--allow-empty', '-m', 'one');
  git('branch', 'done');
  git('checkout', '-q', '-b', 'mine');
  git('commit', '-q', '--allow-empty', '-m', 'only here');
  git('checkout', '-q', 'main');
  git('worktree', 'add', '-q', join(root, 'tree'), '-b', 'tree');
  writeFileSync(join(root, 'tree', 'new.txt'), 'not saved');

  const projects = projectsStore(host, catalog);
  projects.start();
  ends.push(projects.stop);
  const added = await projects.add(work);
  expect(added?.added).toBe(true);
  await eventually(() => expect(catalog.state().projects).toHaveLength(1));
  expect(await projects.add(`${work}/`)).toEqual({ path: added!.path, added: false });
  expect(await projects.add(join(root, 'tree'))).toBeUndefined();
  expect(projects.changes.state().problems.add).toMatchObject({ why: 'worktree' });
  await projects.change('name', 'updateProject', { path: added!.path, name: 'Mine' });
  await eventually(() => expect(catalog.state().projects[0]?.name).toBe('Mine'));
  await projects.measure([work]);
  await eventually(() => expect(Object.values(projects.state().disk)[0]?.bytes).toBeGreaterThan(0));

  const refs = projectRefsStore(host, work);
  await refs.show('other');
  expect(refs.state().problem).toBeUndefined();
  const named = (branch: string) => Object.values(refs.state().checked).find((ref) => ref.branch === branch)!;
  expect([losesWork(named('mine')), losesWork(named('tree')), named('tree').dirty]).toEqual([true, true, 1]);

  // what was seen is not what there is any more: it stays
  const seen = removalOf(named('tree'));
  writeFileSync(join(root, 'tree', 'more.txt'), 'nor this');
  await refs.remove([seen]);
  expect(Object.keys(refs.state().failed)).toEqual([seen.id]);
  expect(existsSync(join(root, 'tree', 'new.txt'))).toBe(true);

  await refs.remove([...cleanupOf(refs.state().finished), removalOf(named('done'))].slice(0, 1));
  expect(execFileSync('git', ['branch', '--format=%(refname:short)'], { cwd: work, encoding: 'utf8' }).trim().split('\n')).toEqual(['main', 'mine', 'tree']);
  expect(refs.state().removing).toEqual([]);
});
