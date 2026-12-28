import { expect, test } from 'vitest';
import { offlineCopies, type CopyFacts } from './copies.ts';
import { fakeService, settled } from './fake.ts';
import { conversationStore } from '../chat/conversation.ts';
import { hostConnection } from '../host/host.ts';
import { sessionsStore } from '../sessions/sessions.ts';

function kept(limitMb = 500) {
  const texts = new Map<string, string>();
  const facts = new Map<string, CopyFacts>();
  const copies = offlineCopies({
    read: async (key) => texts.get(key),
    write: async (one, text) => void (texts.set(one.key, text), facts.set(one.key, one)),
    remove: async (keys) => keys.forEach((key) => (texts.delete(key), facts.delete(key))),
    list: async () => [...facts.values()],
  }, () => limitMb);
  return { copies, facts, names: () => [...facts.keys()] };
}

test('over the limit the ones used longest ago go, never the last one', async () => {
  const { copies, facts, names } = kept();
  copies.of('a').write('x', 1);
  await copies.size();
  for (const [at, name] of ['old', 'new', 'last'].entries()) facts.set(name, { key: name, host: 'a', bytes: 300_000_000, usedAt: at });
  facts.delete('a/x');
  await copies.trim();
  expect(names()).toEqual(['last']);
  await copies.clear();
  expect(await copies.size()).toBe(0);
});

test('a host that goes takes its own, and a session that is gone from the list its conversation', async () => {
  const { copies, names } = kept();
  for (const host of ['a', 'b']) for (const name of ['lists', 's1', 's2']) copies.of(host).write(name, name);
  copies.of('a').keepOnly(new Set(['lists', 's2']));
  copies.of('b').drop();
  await copies.size();
  expect(names()).toEqual(['a/lists', 'a/s2']);
});

test('a conversation opens with its copy and asks what came after, and a copy of another database is dropped', async () => {
  const { copies } = kept();
  const mine = copies.of('a');
  const said = (id: number) => ({ id, at: id, kind: 'assistant', text: `m${id}` });
  mine.write('s', { dbId: 'db', events: [said(1), said(2)], hasOlder: true });
  mine.write('lists', { sessions: [{ id: 's' }], archived: [] });
  await copies.size();
  const { open, opened } = fakeService();
  const host = hostConnection(open);
  const sessions = sessionsStore(host, mine);
  const conversation = conversationStore(host, 's', mine);
  sessions.start();
  conversation.start();
  await settled();
  expect(sessions.state()).toMatchObject({ loaded: false, sessions: [{ id: 's' }] });
  expect(conversation.state()).toMatchObject({ loaded: true, hasOlder: true, events: [{ id: 1 }, { id: 2 }] });
  host.start();
  opened[0]!.hello();
  const reply = (dbId: string, events: object[]) => ({ events, cursor: 2, more: false, dbId, summaryRev: 's', listsRev: 'l', streaming: { id: 0, from: 0, text: '' }, progress: null, approvals: [] });
  const asked = opened[0]!.take('events');
  expect(asked).toMatchObject({ after: 2 });
  await opened[0]!.reply(asked, reply('other', []));
  const again = opened[0]!.take('events');
  expect(again).toMatchObject({ before: 'end' });
  await opened[0]!.reply(again, reply('other', [said(7)]));
  expect(conversation.state().events.map(({ id }) => id)).toEqual([7]);
  conversation.stop();
  await copies.size();
  expect(await mine.read('s')).toMatchObject({ dbId: 'other', events: [{ id: 7 }] });
});
