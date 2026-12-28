import { readFileSync } from 'node:fs';
import { expect, test } from 'vitest';
import { fakeService } from '../base/fake.ts';
import { hostConnection } from '../host/host.ts';
import { sessionsStore } from './sessions.ts';

const fixture = JSON.parse(readFileSync(new URL('../../../../apple/Tests/Fixtures/chat-list.json', import.meta.url), 'utf8')) as { sessions: { id: string }[] };

test('reads the list the Swift clients read; changes while it reads are one more read, and a refusal keeps what it has', async () => {
  const { open, opened } = fakeService();
  const host = hostConnection(open);
  const store = sessionsStore(host);
  store.start();
  host.start();
  const service = opened[0]!;
  service.hello();
  const [first, archived] = [service.take('list'), service.take('list')];
  for (const rev of [2, 3, 4]) service.say({ event: 'changed', topic: 'sessions', rev });
  await service.reply(first, fixture);
  await service.reply(archived, { sessions: [], newDrafts: [] });
  expect(store.state().sessions.map((session) => session.id)).toEqual(fixture.sessions.map((session) => session.id));

  for (const again of [service.take('list'), service.take('list')]) await service.refuse(again, 'request.internal');
  expect(store.state()).toMatchObject({ loaded: true, refused: { code: 'request.internal' } });
  expect(store.state().sessions).toHaveLength(fixture.sessions.length);
  expect(service.sent.filter((request) => request.cmd === 'list')).toEqual([]);
  store.stop();
});
