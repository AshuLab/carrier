import { existsSync, mkdirSync, mkdtempSync, readFileSync, realpathSync, rmSync, writeFileSync } from 'node:fs';
import { tmpdir } from 'node:os';
import { join } from 'node:path';
import { afterEach, beforeEach, expect, test, vi } from 'vitest';
import { WebSocket } from 'ws';
import { conversationStore, activityOf } from '../../../web/src/core/conversation.ts';
import { catalogStore } from '../../../web/src/core/catalog.ts';
import { canSend, newSessionStore } from '../../../web/src/core/new-session.ts';
import { hostConnection } from '../../../web/src/core/host.ts';
import { sessionsStore } from '../../../web/src/core/sessions.ts';
import type { OpenTransport } from '../../../web/src/connection/transport.ts';
import { sessionsPlacesOf, sessionsSocketIn } from '../../config/places.ts';
import { realClock } from '../../orchestration/clock.ts';
import { FakeChatRunner, FakeGit, type FakeConversation } from '../../sessions/fake.ts';
import { startSessionsHost } from '../../sessions/host.ts';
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

async function carrier() {
  const claude = new FakeChatRunner();
  const git = new FakeGit();
  const service = await startSessionsHost({ installLogging: () => {}, clock: realClock, exit: vi.fn(), signals: false, runners: { claude }, git, binaryFound: () => true });
  ends.push(service.stop);
  const page = join(root, 'page');
  const work = join(root, 'work');
  mkdirSync(page);
  mkdirSync(work);
  writeFileSync(join(page, 'index.html'), '');
  const access = webAccess();
  const sessions = sessionsSocketIn(sessionsPlacesOf(root).state);
  const web = await startWebServer({ port: 0, folder: page, access, sockets: { engine: join(root, 'none.sock'), sessions } });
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
