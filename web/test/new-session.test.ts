import { existsSync, readFileSync, realpathSync } from 'node:fs';
import { expect, test } from 'vitest';
import { conversationStore } from '../../src/client/chat/conversation.ts';
import { hostsStore } from '../src/core/app/hosts.ts';
import { sessionsStore } from '../../src/client/sessions/sessions.ts';
import { carrier, ends, eventually } from './carrier.fixture.ts';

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

  draft.show()();
  await eventually(() => expect(draft.state().text).toBe(''));
  await eventually(() => expect(list.state().drafts).toMatchObject([{ text: 'go\ntyped since', files: [{ name: 'a.txt', path }], plan: { worktree: true, worktreeName: name } }]));
  await draft.openDraft(list.state().drafts[0]!);
  expect(draft.state()).toMatchObject({ text: 'go\ntyped since', worktree: true, name });
  expect(existsSync(path)).toBe(true);
});

test('the palette starts a session in a project with its first message, and what was being written stays', async () => {
  const { ask, openAt, work } = await carrier();
  const kept = new Map<string, string>();
  const memory = { getItem: (key: string) => kept.get(key) ?? null, setItem: (key: string, value: string) => void kept.set(key, value), removeItem: () => {} };
  const hosts = hostsStore({ ask, openLocal: openAt(''), openHost: () => openAt(''), memory });
  await hosts.start();
  ends.push(hosts.stop);
  const local = hosts.state().hosts[0]!;
  await eventually(() => expect(local.catalog.state().offers).toBeDefined());
  local.newSession.setText('mine');
  const { sessionId, message } = await local.startNow(work, 'do it');
  expect(message).toBe('do it');
  await eventually(() => expect(local.sessions.find(sessionId)).toBeDefined());
  expect(local.newSession.state().text).toBe('mine');
});
