import { expect, test } from 'vitest';
import { FakeClock } from '../orchestration/fake.ts';
import { COALESCE_MS, createChangeHub, type ChangeNotice } from './changes.ts';

const a = '3f2b6a52-8f5e-4a63-9d5b-0a1d2c3e4f50';
const b = '4a1c7b63-9a6f-4b74-8e6c-1b2e3d4f5a61';

function setup() {
  const clock = new FakeClock();
  const cursors: Record<string, number> = { [a]: 7, [b]: 0 };
  const watchedChanges: string[][] = [];
  const offers = { rev: 'r1' };
  const projects = { rev: 'p1' };
  const hub = createChangeHub({ clock, cursorOf: (sessionId) => cursors[sessionId], watchedChanged: (ids) => watchedChanges.push(ids), offersRev: () => offers.rev, projectsRev: () => projects.rev });
  const connection = () => {
    const notices: ChangeNotice[] = [];
    return { notices, subscription: hub.connect((notice) => notices.push(notice)) };
  };
  return { clock, cursors, watchedChanges, offers, projects, hub, connection };
}

test('subscribe answers the revision of the list and the cursor of each subscribed session that exists; an unknown one is left out', () => {
  const s = setup();
  s.hub.sessionsChanged();
  s.hub.sessionsChanged();
  const c = s.connection();
  expect(c.subscription.replace({ sessions: true, sessionIds: [a, b, '5b2d8c74-0b70-4c85-9f7d-2c3f4e5a6b72'] })).toEqual({ rev: 2, cursors: { [a]: 7, [b]: 0 } });
  expect(c.notices).toEqual([]); // the reply is the first state; a notice says only what changed after it
});

test('a change of the list is a notice at once with the new revision, and the revision grows with every change, subscribed or not', () => {
  const s = setup();
  s.hub.sessionsChanged(); // nobody listens: the counter still moves
  const c = s.connection();
  c.subscription.replace({ sessions: true, sessionIds: [] });
  s.hub.sessionsChanged();
  expect(c.notices).toEqual([{ event: 'changed', topic: 'sessions', rev: 2 }]);
  expect(s.hub.rev()).toBe(2);
});

test('a change of a subscribed session is a notice with its cursor, only to the connections subscribed to it, and none for one that was not asked for', () => {
  const s = setup();
  const one = s.connection();
  const two = s.connection();
  one.subscription.replace({ sessions: false, sessionIds: [a] });
  two.subscription.replace({ sessions: true, sessionIds: [b] });
  s.cursors[a] = 9;
  s.hub.sessionChanged(a);
  s.hub.sessionChanged('5b2d8c74-0b70-4c85-9f7d-2c3f4e5a6b72');
  expect(one.notices).toEqual([{ event: 'changed', topic: 'session', sessionId: a, cursor: 9 }]);
  expect(two.notices).toEqual([]); // a session it did not subscribe to; a change of the session is not a change of the list
});

test('a hundred changes in a window are two notices: the first at once and the last one trailing, with the newest state', async () => {
  const s = setup();
  const c = s.connection();
  c.subscription.replace({ sessions: true, sessionIds: [a] });
  for (let at = 1; at <= 100; at++) {
    s.cursors[a] = 7 + at;
    s.hub.sessionsChanged();
    s.hub.sessionChanged(a);
  }
  expect(c.notices).toEqual([
    { event: 'changed', topic: 'sessions', rev: 1 },
    { event: 'changed', topic: 'session', sessionId: a, cursor: 8 },
  ]);
  await s.clock.advance(COALESCE_MS);
  expect(c.notices.slice(2)).toEqual([
    { event: 'changed', topic: 'sessions', rev: 100 },
    { event: 'changed', topic: 'session', sessionId: a, cursor: 107 },
  ]);
  await s.clock.advance(10 * COALESCE_MS);
  expect(c.notices).toHaveLength(4); // a quiet window ends it: nothing more
});

test('a flood is at most one notice per window, and the last change is always followed by one', async () => {
  const s = setup();
  const c = s.connection();
  c.subscription.replace({ sessions: true, sessionIds: [] });
  for (let window = 0; window < 5; window++) {
    for (let change = 0; change < 20; change++) {
      s.hub.sessionsChanged();
      await s.clock.advance(COALESCE_MS / 20);
    }
  }
  await s.clock.advance(COALESCE_MS);
  expect(c.notices.length).toBeLessThanOrEqual(7);
  expect(c.notices.at(-1)).toEqual({ event: 'changed', topic: 'sessions', rev: 100 });
});

test('a change after a quiet window is a notice at once again, and with no change there is silence and no timer left', async () => {
  const s = setup();
  const c = s.connection();
  c.subscription.replace({ sessions: true, sessionIds: [a] });
  s.hub.sessionsChanged();
  await s.clock.advance(60 * 60_000);
  expect(c.notices).toHaveLength(1);
  s.hub.sessionsChanged();
  expect(c.notices).toHaveLength(2);
});

test('each connection and each topic has its own window', () => {
  const s = setup();
  const one = s.connection();
  const two = s.connection();
  one.subscription.replace({ sessions: true, sessionIds: [a] });
  s.hub.sessionsChanged();
  two.subscription.replace({ sessions: true, sessionIds: [] });
  s.hub.sessionsChanged(); // inside the window of the first connection, the first of the second's
  s.hub.sessionChanged(a); // the list's window does not hold back a session's
  expect(one.notices.map((n) => n.topic)).toEqual(['sessions', 'session']);
  expect(two.notices).toEqual([{ event: 'changed', topic: 'sessions', rev: 2 }]);
});

test('subscribe replaces the whole set: what is left out stops, and an empty set is unsubscribe all', async () => {
  const s = setup();
  const c = s.connection();
  c.subscription.replace({ sessions: true, sessionIds: [a, b] });
  c.subscription.replace({ sessions: false, sessionIds: [b] });
  s.hub.sessionsChanged();
  s.hub.sessionChanged(a);
  expect(c.notices).toEqual([]);
  s.hub.sessionChanged(b);
  expect(c.notices).toEqual([{ event: 'changed', topic: 'session', sessionId: b, cursor: 0 }]);
  c.subscription.replace({ sessions: false, sessionIds: [] });
  await s.clock.advance(COALESCE_MS);
  s.hub.sessionChanged(b);
  expect(c.notices).toHaveLength(1);
  expect(s.hub.watched(b)).toBe(false);
});

test('a trailing notice that was waiting does not go out once the subscription is gone', async () => {
  const s = setup();
  const c = s.connection();
  c.subscription.replace({ sessions: true, sessionIds: [a] });
  s.hub.sessionsChanged();
  s.hub.sessionsChanged();
  s.hub.sessionChanged(a);
  s.hub.sessionChanged(a);
  c.subscription.close();
  await s.clock.advance(10 * COALESCE_MS);
  expect(c.notices).toHaveLength(2);
});

test('a connection that closes drops its subscriptions: the session is no longer watched unless another connection watches it', () => {
  const s = setup();
  const one = s.connection();
  const two = s.connection();
  one.subscription.replace({ sessions: true, sessionIds: [a] });
  two.subscription.replace({ sessions: false, sessionIds: [a] });
  one.subscription.close();
  expect(s.hub.watched(a)).toBe(true);
  s.hub.sessionsChanged();
  expect(one.notices).toEqual([]);
  two.subscription.close();
  expect(s.hub.watched(a)).toBe(false);
});

test('the sessions that gained or lost a watcher are said, so the idle close can start or stop counting', () => {
  const s = setup();
  const c = s.connection();
  c.subscription.replace({ sessions: false, sessionIds: [a] });
  c.subscription.replace({ sessions: false, sessionIds: [a] }); // the same set: nothing changed
  c.subscription.replace({ sessions: false, sessionIds: [b] });
  c.subscription.close();
  expect(s.watchedChanges).toEqual([[a], [a, b], [b]]);
});

test('a session that is gone is not told: its change says nothing, and a duplicate id is one subscription', () => {
  const s = setup();
  const c = s.connection();
  expect(c.subscription.replace({ sessions: false, sessionIds: [a, a] }).cursors).toEqual({ [a]: 7 });
  delete s.cursors[a];
  s.hub.sessionChanged(a);
  expect(c.notices).toEqual([]);
});

test('a notice carries no title and no content: its keys are the topic, the revision or the session and its cursor', () => {
  const s = setup();
  const c = s.connection();
  c.subscription.replace({ sessions: true, sessionIds: [a] });
  s.hub.sessionsChanged();
  s.hub.sessionChanged(a);
  expect(c.notices.map((notice) => Object.keys(notice).sort())).toEqual([['event', 'rev', 'topic'], ['cursor', 'event', 'sessionId', 'topic']]);
});

test('a change of the offers is a notice with the revision now, once, and none when the revision is the one the connection was told', async () => {
  const s = setup();
  const c = s.connection();
  const idle = s.connection();
  c.subscription.replace({ sessions: false, sessionIds: [], offers: true });
  idle.subscription.replace({ sessions: true, sessionIds: [] });
  s.hub.offersChanged(); // a write that changed nothing the client keeps
  expect(c.notices).toEqual([]);
  s.offers.rev = 'r2';
  s.hub.offersChanged();
  expect(c.notices).toEqual([{ event: 'changed', topic: 'offers', rev: 'r2' }]);
  s.hub.offersChanged(); // the same revision again
  await s.clock.advance(10 * COALESCE_MS);
  expect(c.notices).toHaveLength(1);
  expect(idle.notices).toEqual([]); // it did not subscribe to the offers
  expect(Object.keys(c.notices[0]!).sort()).toEqual(['event', 'rev', 'topic']);
});

test('offers notices coalesce like the others: the last revision of a window follows, and a subscribe without offers turns them off', async () => {
  const s = setup();
  const c = s.connection();
  c.subscription.replace({ sessions: false, sessionIds: [], offers: true });
  for (const rev of ['a', 'b', 'c', 'd']) {
    s.offers.rev = rev;
    s.hub.offersChanged();
  }
  expect(c.notices).toEqual([{ event: 'changed', topic: 'offers', rev: 'a' }]);
  await s.clock.advance(COALESCE_MS);
  expect(c.notices.slice(1)).toEqual([{ event: 'changed', topic: 'offers', rev: 'd' }]);
  await s.clock.advance(10 * COALESCE_MS);
  c.subscription.replace({ sessions: true, sessionIds: [] }); // a field left out is off
  s.offers.rev = 'e';
  s.hub.offersChanged();
  expect(c.notices).toHaveLength(2);
});

test('a change of the projects is one notice with the revision now to each connection that subscribed, none when it is the revision that connection holds, and none to one that did not subscribe', async () => {
  const s = setup();
  const c = s.connection();
  const other = s.connection();
  const idle = s.connection();
  expect(c.subscription.replace({ sessions: false, sessionIds: [], projects: true })).toEqual({ rev: 0, cursors: {}, projectsRev: 'p1' });
  other.subscription.replace({ sessions: false, sessionIds: [], projects: true });
  idle.subscription.replace({ sessions: true, sessionIds: [] });
  s.hub.projectsChanged(); // a write that changed nothing the client reads
  await s.clock.advance(10 * COALESCE_MS);
  expect(c.notices).toEqual([]);
  s.projects.rev = 'p2';
  s.hub.projectsChanged();
  expect(c.notices).toEqual([{ event: 'changed', topic: 'projects', rev: 'p2' }]);
  expect(other.notices).toEqual([{ event: 'changed', topic: 'projects', rev: 'p2' }]);
  s.hub.projectsChanged(); // the same revision again
  await s.clock.advance(10 * COALESCE_MS);
  expect(c.notices).toHaveLength(1);
  expect(idle.notices).toEqual([]);
  expect(Object.keys(c.notices[0]!).sort()).toEqual(['event', 'rev', 'topic']);
});

test('a client that subscribes after the file was edited by hand holds the revision of the reply, and a write that brings it back is a notice for the one that held the older', () => {
  const s = setup();
  const old = s.connection();
  old.subscription.replace({ sessions: false, sessionIds: [], projects: true });
  s.projects.rev = 'p2'; // by hand: nobody said it
  const late = s.connection();
  expect(late.subscription.replace({ sessions: false, sessionIds: [], projects: true }).projectsRev).toBe('p2');
  s.hub.projectsChanged();
  expect(old.notices).toEqual([{ event: 'changed', topic: 'projects', rev: 'p2' }]);
  expect(late.notices).toEqual([]);
});

test('project notices coalesce like the others and a subscribe without projects turns them off', async () => {
  const s = setup();
  const c = s.connection();
  c.subscription.replace({ sessions: false, sessionIds: [], projects: true });
  for (const rev of ['a', 'b', 'c']) {
    s.projects.rev = rev;
    s.hub.projectsChanged();
  }
  expect(c.notices).toEqual([{ event: 'changed', topic: 'projects', rev: 'a' }]);
  await s.clock.advance(COALESCE_MS);
  expect(c.notices.slice(1)).toEqual([{ event: 'changed', topic: 'projects', rev: 'c' }]);
  c.subscription.replace({ sessions: true, sessionIds: [] });
  s.projects.rev = 'd';
  s.hub.projectsChanged();
  await s.clock.advance(10 * COALESCE_MS);
  expect(c.notices).toHaveLength(2);
});
