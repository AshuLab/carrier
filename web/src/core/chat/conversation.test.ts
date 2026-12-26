import { expect, test } from 'vitest';
import { conversationStore } from './conversation.ts';
import { fakeService, settled } from '../base/fake.ts';
import { hostConnection } from '../host/host.ts';

const said = (id: number, text = `m${id}`) => ({ id, at: id, kind: 'assistant', text });
const reply = (events: { id: number }[], more: object = {}) => ({
  events, cursor: events.at(-1)?.id ?? 0, more: false, dbId: 'db', summaryRev: 's1', listsRev: 'l1', streaming: { id: 0, from: 0, text: '' }, progress: null, approvals: [], ...more,
});

function open() {
  const { open, opened } = fakeService();
  const host = hostConnection(open);
  const conversation = conversationStore(host, 'a');
  conversation.start();
  host.start();
  const service = opened[0]!;
  service.hello();
  return { conversation, service, changed: () => service.say({ event: 'changed', topic: 'session', sessionId: 'a', cursor: 0 }), ids: () => conversation.state().events.map((event) => event.id) };
}

test('opens at the end, then asks only for what it lacks, until a page comes empty', async () => {
  const { conversation, service, changed, ids } = open();
  const first = service.take('events');
  expect(first).toMatchObject({ before: 'end' });
  await service.reply(first, reply([said(8), said(9)], { more: true, session: { state: 'working', turn: true }, options: [{ id: 'model' }], commands: [] }));
  expect(conversation.state()).toMatchObject({ loaded: true, hasOlder: true, options: [{ id: 'model' }] });

  changed();
  const second = service.take('events');
  expect(second).toMatchObject({ after: 9, lists: 'l1', summary: 's1' });
  expect(second).not.toHaveProperty('before');
  await service.reply(second, reply([said(10)])); // cut short by its weight: there may be more
  await service.reply(service.take('events'), reply([said(11)]));
  await service.reply(service.take('events'), reply([], { cursor: 11 }));
  expect(ids()).toEqual([8, 9, 10, 11]);
  expect(conversation.state()).toMatchObject({ session: { state: 'working' }, options: [{ id: 'model' }] }); // left out of the replies, so kept
  expect(service.sent.filter((request) => request.cmd === 'events')).toEqual([]);
});

test('the message being written grows by what is new, and the next one starts over', async () => {
  const { conversation, service, changed } = open();
  await service.reply(service.take('events'), reply([], { streaming: { id: 1, from: 0, text: 'Hel' } }));
  changed();
  const next = service.take('events');
  expect(next).toMatchObject({ streamed: { id: 1, length: 3 } });
  await service.reply(next, reply([], { streaming: { id: 1, from: 3, text: 'lo' } }));
  expect(conversation.state().streaming).toBe('Hello');
  changed();
  await service.reply(service.take('events'), reply([said(1, 'Hello')], { streaming: { id: 2, from: 0, text: 'By' } }));
  expect(conversation.state()).toMatchObject({ streaming: 'By', events: [{ text: 'Hello' }] });
});

test('older events go in front, while new ones come at the end', async () => {
  const { conversation, service, changed, ids } = open();
  await service.reply(service.take('events'), reply([said(8)], { more: true }));
  const older = conversation.loadOlder();
  void conversation.loadOlder(); // one at a time
  const asked = service.take('events');
  expect(asked).toMatchObject({ before: 8 });
  changed();
  await service.reply(service.take('events'), reply([said(9)]));
  await service.reply(service.take('events'), reply([], { cursor: 9 }));
  await service.reply(asked, reply([said(6), said(7)]));
  await older;
  expect(ids()).toEqual([6, 7, 8, 9]);
  expect(conversation.state()).toMatchObject({ hasOlder: false, readingOlder: false });
});

test('a host with another database, or with less than what is held, is read again from the end', async () => {
  for (const other of [{ dbId: 'other', cursor: 9 }, { cursor: 3 }]) {
    const { service, changed, ids } = open();
    await service.reply(service.take('events'), reply([said(9)]));
    changed();
    await service.reply(service.take('events'), reply([], other));
    const again = service.take('events');
    expect(again).toMatchObject({ before: 'end' });
    await service.reply(again, reply([said(2)], { dbId: 'other' }));
    expect(ids()).toEqual([2]);
  }
});

test('a session that is gone keeps what was read and is followed no more', async () => {
  const { conversation, service, changed, ids } = open();
  await service.reply(service.take('events'), reply([said(1)]));
  changed();
  await service.refuse(service.take('events'), 'session.unknown');
  expect(conversation.state().gone).toBe(true);
  expect(ids()).toEqual([1]);
  expect(service.sent.at(-1)).toMatchObject({ cmd: 'subscribe', sessionIds: [] });
});

test('a message goes after the option chosen for it, and a stop after the message that would begin the turn', async () => {
  const { conversation, service, changed } = open();
  const asked = () => service.sent.map(({ cmd }) => cmd).filter((cmd) => cmd !== 'subscribe');
  await service.reply(service.take('events'), reply([], { session: { state: 'idle', turn: false } }));
  conversation.setOption('model', 'b').catch(() => {});
  void conversation.send('hi');
  void conversation.interrupt();
  await settled();
  expect(asked()).toEqual(['setOption']);
  await service.refuse(service.take('setOption'), 'option.unknown'); // the message goes all the same
  expect(asked()).toEqual(['send']);
  await service.reply(service.take('send'), {});
  expect(asked()).toEqual(['interrupt']);
  service.take('interrupt');

  changed();
  await service.reply(service.take('events'), reply([], { session: { state: 'working', turn: true } }));
  void conversation.send('and this', { steer: true });
  void conversation.interrupt();
  await settled();
  expect(asked()).toEqual(['send', 'interrupt']); // there is a turn to stop: it waits for nothing
});
