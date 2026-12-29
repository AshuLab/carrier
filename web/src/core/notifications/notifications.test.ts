import { expect, test, vi } from 'vitest';
import { preferencesStore } from '../../../../src/client/preferences/preferences.ts';
import { fleetSource } from './fleet-source.ts';
import { isQuiet, noticeHub } from './hub.ts';
import type { Notice } from './notices.ts';
import { setHostChoice, chosenHosts } from '../app/host-choices.ts';
import { notifications } from './notifications.ts';
import { fakeMemory, fakeService } from '../../../../src/client/base/fake.ts';
import { fleetConnection, LOOKING_MS } from '../fleet/fleet.ts';
import type { Hosts } from '../app/hosts.ts';
import { grouped, sessionsSource, type HostSessions } from './sessions-source.ts';

type Session = NonNullable<HostSessions['sessions']>[number];
const session = (id: string, more: Partial<Session> = {}): Session => ({ id, title: id, state: 'idle', live: true, archived: false, snoozedUntil: null, preparation: null, lastOutcome: null, children: [], turn: false, background: [], ...more });
const working = { state: 'working', turn: true } as const;
const asking = { state: 'waiting_approval', turn: true } as const;
const host = (sessions: Session[] | undefined, more: Partial<HostSessions> = {}): HostSessions => ({ hostId: 'local', answers: true, muted: false, ...(sessions && { sessions }), ...more });

test('a session says that it asks, ended or failed, and nothing of how it was when first seen', () => {
  const read = sessionsSource();
  expect(read([host([session('a', asking), session('b', working), session('c', working), session('d', working)])]).news).toEqual([]);
  const { news, waiting } = read([host([session('a', asking), session('b', asking), session('c'), session('d', { lastOutcome: 'error' }), session('new', asking)])]);
  expect(news.map((notice) => [notice.kind, 'session' in notice && notice.session.sessionId])).toEqual([['chatNeedsAttention', 'b'], ['chatDone', 'c'], ['chatFailed', 'd']]);
  expect(waiting.map(({ key }) => key)).toEqual(['session local/a', 'session local/b', 'session local/new']);
});

test('a host that does not answer is compared later with what it last said; a muted one says nothing', () => {
  const read = sessionsSource();
  read([host([session('a', working)])]);
  expect(read([host([], { answers: false })])).toEqual({ news: [], waiting: [], keeping: ['session local/', 'children local/'] });
  expect(read([host([session('a')])]).news).toHaveLength(1);
  read([host([session('a', working)], { muted: true })]);
  expect(read([host([session('a', asking)], { muted: true })])).toEqual({ news: [], waiting: [], keeping: [] });
});

test('a snoozed session is not counted until its time comes or it needs the person', () => {
  const read = sessionsSource();
  const waitingAt = (more: Partial<Session>, now: number) => read([host([session('a', { snoozedUntil: 100, children: [{ needsPerson: true } as Session['children'][number]], ...more })])], now).waiting.length;
  expect([waitingAt({}, 50), waitingAt({}, 100), waitingAt(asking, 50)]).toEqual([0, 1, 2]);
});

test('more than three of a kind are said as one', () => {
  const read = sessionsSource();
  const ids = ['a', 'b', 'c', 'd'];
  read([host(ids.map((id) => session(id, working)))]);
  expect(read([host(ids.map((id) => session(id)))]).news).toEqual([{ kind: 'chatDone', several: 4, hostId: 'local' }]);
});

type Snapshot = NonNullable<Parameters<ReturnType<typeof fleetSource>>[0]['snapshot']>;
const snapshot = (more: object = {}) => ({ epics: [], done: [], problem: null, watched: [], ...more }) as unknown as Snapshot;
const running = (more?: object) => ({ snapshot: snapshot(more), stopped: false, asked: false });

test('Fleet says what is new of its epics and that it stopped when nobody asked', () => {
  const read = fleetSource();
  const epic = { repo: 'a/b', issue: 1, status: 'needs_human', needsHumanReason: 'why' };
  read(running());
  expect(read(running({ epics: [epic], done: [{ repo: 'a/b', issue: 2, prNumber: 9 }], problem: 'no token' })).news.map(({ kind }) => kind)).toEqual(['epicNeedsYou', 'epicReady', 'problem']);
  expect(read(running({ epics: [epic], done: [{ repo: 'a/b', issue: 2, prNumber: 9 }], problem: 'no token' })).news).toEqual([]);
  expect(read({ stopped: true, asked: false }).news).toEqual([{ kind: 'problem', what: 'stopped' }]);
  read(running());
  expect(read({ stopped: true, asked: true }).news).toEqual([]);
});

function hubAt(start: string) {
  let kept: string | null = null;
  const clock = { now: new Date(start), front: false };
  const preferences = preferencesStore({ getItem: () => kept, setItem: (_, value) => void (kept = value) });
  const [shown, badges]: [Notice[], number[]] = [[], []];
  const hub = noticeHub({ preferences: preferences.state, inFront: () => clock.front, show: (notice) => void shown.push(notice), badge: (count) => void badges.push(count), grouped, now: () => clock.now });
  return { hub, clock, preferences, shown, badges };
}
const asks: Notice = { kind: 'chatNeedsAttention', session: { hostId: 'local', sessionId: 'a' }, title: 'a', child: false };

test('what waits is counted and said again after the time chosen, also when its host stopped answering meanwhile', () => {
  const { hub, clock, preferences, shown, badges } = hubAt('2026-12-25T12:00:00');
  preferences.set('notify.onlyWhenAway', true);
  preferences.set('notify.reminder', 900);
  const reading = { news: [], waiting: [{ key: 'session local/a', weight: 1, notice: asks }] };
  hub.take('sessions', reading);
  hub.take('sessions', { news: [], waiting: [], keeping: ['session local/'] });
  clock.now = new Date('2026-12-25T12:14:00');
  hub.take('sessions', reading);
  hub.remind();
  expect(shown).toEqual([]);
  clock.now = new Date('2026-12-25T12:15:00');
  hub.remind();
  hub.remind();
  expect(shown).toEqual([asks]);
  expect(badges).toEqual([1, 0, 1]);
});

test('a notice is not said while looking, in the quiet hours or with its switch off', () => {
  const { hub, clock, preferences, shown } = hubAt('2026-12-25T23:30:00');
  const news = { news: [asks], waiting: [] };
  preferences.set('notify.onlyWhenAway', true);
  clock.front = true;
  hub.take('sessions', news);
  clock.front = false;
  preferences.set('notify.quiet', true);
  preferences.set('notify.quietStart', 23 * 60);
  preferences.set('notify.quietEnd', 7 * 60);
  hub.take('sessions', news);
  expect(isQuiet(preferences.state(), new Date('2026-12-25T07:00:00'))).toBe(false);
  preferences.set('notify.quiet', false);
  preferences.set('notify.chatNeedsAttention', false);
  hub.take('sessions', news);
  expect(shown).toEqual([]);
  preferences.set('notify.chatNeedsAttention', undefined);
  hub.take('sessions', news);
  expect(shown).toEqual([asks]);
});

test('this machine cannot be silenced, and a host that is gone leaves the list', () => {
  const { preferences } = hubAt('2026-12-25T12:00:00');
  preferences.set('notify.mutedHosts', 'gone,b');
  for (const id of ['local', 'a']) setHostChoice(preferences, 'notify.mutedHosts', [{ id: 'local' }, { id: 'a' }, { id: 'b' }], id, true);
  expect(chosenHosts(preferences.state()['notify.mutedHosts'])).toEqual(['a', 'b']);
});

test('Fleet stopping is said once, however many times it is looked for after', async () => {
  vi.useFakeTimers();
  try {
    const { open, opened } = fakeService();
    const fleet = fleetConnection(open, async () => {}, fakeMemory());
    const shown: string[] = [];
    const { preferences } = hubAt('2026-12-25T12:00:00');
    const all = notifications({ hosts: { state: () => ({ hosts: [] }), subscribe: () => () => {} } as unknown as Hosts, fleet, preferences, inFront: () => false, show: ({ kind }) => void shown.push(kind), badge: () => {} });
    fleet.start();
    all.start();
    opened[0]!.hello();
    await opened[0]!.reply(opened[0]!.take('snapshot'), snapshot());
    opened[0]!.end('noService');
    for (let retry = 0; retry < 4; retry++) {
      await vi.advanceTimersByTimeAsync(LOOKING_MS);
      opened.at(-1)!.end('noService');
    }
    expect(opened.length).toBeGreaterThan(3);
    expect(shown).toEqual(['problem']);
    all.stop();
    fleet.stop();
  } finally {
    vi.useRealTimers();
  }
});
