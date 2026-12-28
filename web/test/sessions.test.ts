import { expect, test } from 'vitest';
import { sessionActions } from '../src/core/sessions/actions.ts';
import { owedMarks } from '../src/core/sessions/owed.ts';
import { statusOf } from '../src/core/sessions/rows.ts';
import { sessionsStore } from '../../src/client/sessions/sessions.ts';
import { conversation, ends, eventually } from './carrier.fixture.ts';

test('what the person does to a session is seen at once and kept by the host; what it refuses is put back', async () => {
  const { host, sessionId, agent } = await conversation();
  const store = sessionsStore(host);
  const owed = owedMarks(host, store);
  const actions = sessionActions(host, store, owed);
  store.start();
  owed.start();
  ends.push(owed.stop, store.stop);
  const session = () => store.find(sessionId)!;
  /** What the host itself has, without what this client shows on top. */
  const kept = async () => [...(await host.ask('list', {})).sessions, ...(await host.ask('list', { archived: true })).sessions].find(({ id }) => id === sessionId);
  await eventually(() => expect(store.state().loaded && session().state === 'idle').toBe(true));

  const pinning = actions.pin(sessionId, true);
  expect(session().pinned).toBe(true);
  await pinning;
  expect(await kept()).toMatchObject({ pinned: true });
  await actions.rename(sessionId, 'Mine');
  expect((await kept())?.title).toBe('Mine');

  await actions.markUnread(sessionId);
  expect(statusOf(session())).toBe('unread');
  owed.look(sessionId);
  await eventually(() => expect(statusOf(session())).toBe('idle'));
  await eventually(async () => expect((await kept())!.seenAt).toBe(session().lastActiveAt));
  owed.look(undefined);

  // a snooze ends when the session works, for the host too
  await actions.snooze(sessionId, Date.now() + 60_000);
  expect((await kept())?.snoozedUntil).toBeGreaterThan(Date.now());
  await host.ask('send', { sessionId, text: 'go on' });
  await eventually(async () => expect((await kept())?.snoozedUntil).toBeNull());
  expect(await actions.snooze(sessionId, Date.now() + 60_000)).toBeUndefined();

  // one that works is not archived
  expect(await actions.archive(session(), async () => true)).toBe(false);
  expect(session().archived).toBe(false);
  agent().emit({ kind: 'turn_end', outcome: 'ok' });
  await eventually(() => expect(statusOf(session())).toBe('unread'));

  expect(await actions.archive(session(), async () => true)).toBe(true);
  await eventually(() => expect(store.state().archived.map(({ id }) => id)).toEqual([sessionId]));
  await actions.restore(sessionId);
  await eventually(() => expect(store.state().sessions.map(({ id }) => id)).toEqual([sessionId]));
  expect(await actions.losses([session()])).toMatchObject({ sessions: 1, worktrees: 0, losing: 0 });
  expect(await actions.remove([sessionId])).toEqual([sessionId]);
  expect([store.find(sessionId), await kept()]).toEqual([undefined, undefined]);
});
