import { expect, test } from 'vitest';
import { fakeService } from '../../../../src/client/base/fake.ts';
import { hostConnection } from '../../../../src/client/host/host.ts';
import { conversationStore } from '../../../../src/client/chat/conversation.ts';
import { endedWork, withEnded } from './ended-work.ts';

const event = (id: number, kind = 'process') => ({ id, at: id, kind });
const reply = (events: object[], session: object, more = true) => ({ events, cursor: 9, more, dbId: 'db', summaryRev: 's', listsRev: 'l', streaming: { id: 0, from: 0, text: '' }, progress: null, approvals: [], session });

function open() {
  const { open, opened } = fakeService();
  const host = hostConnection(open);
  const conversation = conversationStore(host, 'a');
  const ended = endedWork(host, conversation, 'a');
  conversation.start();
  host.start();
  const service = opened[0]!;
  service.hello();
  return { conversation, ended, service, changed: () => service.say({ event: 'changed', topic: 'session', sessionId: 'a', cursor: 0 }) };
}

test('what ended before the events held is read once, and again when what is cleared changes', async () => {
  const { conversation, ended, service, changed } = open();
  await service.reply(service.take('events'), reply([event(9)], { clearedWork: 1 }));
  await service.reply(service.take('endedWork'), { events: [event(1), event(9)], cleared: ['x'] });
  expect(ended.state().cleared).toEqual(['x']);
  expect(withEnded(ended.state().events, conversation.state().events).map(({ id }) => id)).toEqual([1, 9]);
  const cleared = ended.clear(['y']);
  expect(ended.state().cleared).toEqual(['x', 'y']);
  const asked = service.take('clearWork');
  expect(asked).toMatchObject({ sessionId: 'a', ids: ['y'] });
  await service.reply(asked, {});
  await cleared;
  changed();
  await service.reply(service.take('events'), reply([], { clearedWork: 2 }, false));
  await service.reply(service.take('endedWork'), { events: [], cleared: ['x', 'y', 'z'] });
  expect(ended.state().cleared).toEqual(['x', 'y', 'z']);
});

test('a host that does not keep it is asked nothing, and Clear hides only here', async () => {
  const { ended, service } = open();
  await service.reply(service.take('events'), reply([event(9)], {}));
  await ended.clear(['y']);
  expect(ended.state().cleared).toEqual(['y']);
  expect(service.sent.filter(({ cmd }) => cmd === 'endedWork' || cmd === 'clearWork')).toEqual([]);
});

test('older events are read until one before the start of a subagent is held', async () => {
  const { conversation, service } = open();
  await service.reply(service.take('events'), reply([event(9)], {}));
  const loading = conversation.loadBefore(5);
  await service.reply(service.take('events'), reply([event(7)], {}));
  await service.reply(service.take('events'), reply([event(4)], {}));
  await loading;
  expect(conversation.state().events.map(({ id }) => id)).toEqual([4, 7, 9]);
});
