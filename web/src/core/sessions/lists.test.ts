import { expect, test } from 'vitest';
import { pendingWork } from '../../../../src/client/sessions/activity.ts';
import { archiveNote, processesStopped } from './archive.ts';
import { filterChoices, filtered, noFilter, withHostsOf, withPlaceOf } from './filter.ts';
import { sortInUse, type SessionGroup } from './groups.ts';
import { archiveList, archivePage, counts, sessionsPage, sidebar, snoozedPage } from './lists.ts';
import { seenToSend } from './owed.ts';
import { sessionRows, type RowsHost } from './rows.ts';
import type { ListedSession } from '../../../../src/client/sessions/sessions.ts';
import { momentText, snoozeOffers } from './snooze.ts';

const at = (day: number, hour = 12) => new Date(2026, 11, day, hour).getTime();
const now = at(23); // a Wednesday
const session = (id: string, over: Partial<ListedSession> = {}) => ({
  id, title: id, agent: 'claude', folder: '/w/app', workspace: { kind: 'folder' }, state: 'idle', live: true, turn: null, background: [], archived: false, pinned: false, scratch: false, kept: false, deleteAt: null,
  snoozedUntil: null, seenAt: null, lastActiveAt: now, children: [], preparation: null, ...over,
}) as unknown as ListedSession;
const working = { state: 'working', turn: { startedAt: now } } as unknown as Partial<ListedSession>;
const hostOf = (sessions: ListedSession[], over: Partial<RowsHost> = {}): RowsHost => ({ id: 'local', name: 'Here', answers: true, sessions, projects: [], home: '/me', ...over });
const rowsOf = (...hosts: RowsHost[]) => sessionRows()(hosts, now);
const shape = (groups: SessionGroup[]) => groups.map(({ of, title, rows }) => [title ?? of, ...rows.map((row) => row.session.id)]);
const hosts = [{ id: 'local', name: 'Here', answers: true }, { id: 'b', name: 'Studio', answers: false }];

test('the orders of the list: pinned first, scratch before the projects, whose names tell two folders apart', () => {
  const rows = rowsOf(hostOf([
    session('old', { lastActiveAt: at(1) }), session('new', { seenAt: at(1) }), session('pin', { pinned: true }), session('scratch', { scratch: true, folder: '/s/1', lastActiveAt: at(22) }),
    session('tree', { folder: '/trees/x', workspace: { kind: 'worktree', base: '/me/api' } as never, lastActiveAt: at(18), live: false }), session('twin', { folder: '/other/app', ...working }),
    session('gone', { archived: true }), session('later', { snoozedUntil: at(24) }),
  ], { projects: [{ path: '~/api', name: 'The API' }] as never }));
  const page = (sort: Parameters<typeof sessionsPage>[2]) => shape(sessionsPage(rows, hosts, sort, { now }));
  expect(page('workspace')).toEqual([['pinned', 'pin'], ['scratch', 'scratch'], ['other/app', 'twin'], ['The API', 'tree'], ['w/app', 'new', 'old']]);
  expect(page('age')).toEqual([['pinned', 'pin'], ['today', 'new', 'twin'], ['yesterday', 'scratch'], ['lastWeek', 'tree'], ['older', 'old']]);
  expect(page('status')).toEqual([['pinned', 'pin'], ['unread', 'new'], ['idle', 'scratch', 'old'], ['asleep', 'tree'], ['working', 'twin']]);
  expect(counts(rows)).toEqual({ open: 6, waiting: 0, snoozed: 1, archived: 1 });
  expect(shape(sessionsPage(rows, hosts, 'age', { query: ' APP ', now }))).toEqual([['results', 'new', 'pin', 'twin', 'later', 'old', 'gone']]);
  expect(filtered(rows, { ...noFilter, scratch: true, projects: ['The API'] }).map((row) => row.session.id)).toEqual(['scratch', 'tree']);
  expect([sortInUse(undefined, 1), sortInUse(undefined, 2), sortInUse('host', 1), sortInUse('age', 2)]).toEqual(['workspace', 'host', 'workspace', 'age']);
});

test('the filter counts what each choice has, takes the project of a row, and lets go of a host that is gone', () => {
  const rows = rowsOf(hostOf([session('a', working), session('b'), session('s', { scratch: true, folder: '/s/1' }), session('gone', { archived: true, agent: 'codex' })]), hostOf([session('far')], { id: 'b', name: 'Studio' }));
  const { statuses, ...rest } = filterChoices(rows, hosts);
  expect(statuses.map(({ value, count }) => `${value} ${count}`)).toEqual(['needsYou 0', 'unread 0', 'idle 3', 'asleep 0', 'working 1']);
  expect(rest).toEqual({ agents: [{ value: 'claude', count: 4 }, { value: 'codex', count: 0 }], projects: [{ value: 'app', count: 3 }], scratch: 1, hosts: [{ value: 'local', count: 3 }, { value: 'b', count: 1 }] });
  expect(filterChoices(rows, hosts.slice(0, 1)).hosts).toEqual([]);
  const ofBoth = [rows[0]!, rows[0]!, rows[2]!].reduce(withPlaceOf, noFilter);
  expect(ofBoth).toEqual({ ...noFilter, projects: ['app'], scratch: true });
  const byHost = { ...noFilter, hosts: ['b', 'removed'] };
  expect([withHostsOf(byHost, hosts).hosts, withHostsOf(byHost, hosts.slice(1)).hosts]).toEqual([['b'], []]);
});

test('by host: a folded one says when it needs the person, a search opens it, and what an unanswering host said is no news', () => {
  const asks = { state: 'waiting_approval', turn: { startedAt: now } } as unknown as Partial<ListedSession>;
  const rows = rowsOf(hostOf([session('one', asks)]), hostOf([session('two', asks)], { id: 'b', name: 'Studio', answers: false }));
  const list = (over: object, query = '') => sidebar(rows, { hosts, ...over }, 'host', { query, now }).sections.map(({ host, groups, folded, attention }) => [host.id, groups.length, folded, attention]);
  expect(list({ folded: ['local', 'b'] })).toEqual([['local', 0, true, true], ['b', 0, true, false]]);
  expect(list({ folded: ['local'], muted: ['local'] })[0]).toEqual(['local', 0, true, false]);
  expect(list({ folded: ['b'] }, 'studio')).toEqual([['b', 1, false, false]]);
  expect(sidebar(rows, { hosts, hidden: ['b'] }, 'age', { now })).toMatchObject({ shown: 1, hidden: [{ id: 'b' }], notAnswering: [], sections: [] });
  expect(counts(rows).waiting).toBe(1);
});

test('one that works keeps its place until its turn ends, and a new turn begins again', () => {
  const read = sessionRows();
  const placeAt = (over: Partial<ListedSession>) => read([hostOf([session('a', over)])], now)[0]!.sortedAt;
  expect(placeAt({ ...working, lastActiveAt: 10 })).toBe(10);
  expect(placeAt({ ...working, lastActiveAt: 20 })).toBe(10);
  expect(placeAt({ ...working, state: 'waiting_approval', lastActiveAt: 30 })).toBe(10);
  expect(placeAt({ ...working, lastActiveAt: 40 })).toBe(10);
  expect(placeAt({ lastActiveAt: 50 })).toBe(50);
  expect(placeAt({ ...working, lastActiveAt: 60 })).toBe(60);
});

test('one works while its turn runs, whatever its agents do, and waits for them once it ended', () => {
  const background = [{ id: 'a', agentWork: true }] as never;
  const ended = { state: 'working', turn: false } as never as Partial<ListedSession>;
  expect([{ ...working, background }, { ...ended, background }, ended, { background }].map((over) => pendingWork(session('a', over)))).toEqual(['working', 'background', 'working', 'background']);
  const read = sessionRows();
  const placeAt = (over: Partial<ListedSession>) => read([hostOf([session('a', over)])], now)[0]!.sortedAt;
  expect([placeAt({ ...working, background, lastActiveAt: 10 }), placeAt({ ...ended, background, lastActiveAt: 20 }), placeAt({ ...working, background, lastActiveAt: 30 })]).toEqual([10, 10, 30]);
});

test('the Archive and the ones put off, with what the Archive says of each', () => {
  const rows = rowsOf(hostOf([
    session('may', { archived: true, lastActiveAt: at(-200) }), session('week', { archived: true, lastActiveAt: at(16) }),
    session('tonight', { snoozedUntil: at(23, 18) }), session('morning', { snoozedUntil: at(24, 9) }), session('monday', { snoozedUntil: at(28, 9) }), session('back', { snoozedUntil: at(22) }),
  ]));
  expect(shape(archivePage(rows, hosts, 'dateArchived', { now }))).toEqual([['lastMonth', 'week'], ['older', 'may']]);
  expect(shape(archivePage(rows, hosts, 'project', { now }))).toEqual([['app', 'week', 'may']]);
  expect(shape(snoozedPage(rows, hosts, { now }))).toEqual([['today', 'tonight'], ['tomorrow', 'morning'], ['later', 'monday']]);
  const day = 86_400_000;
  expect(archiveNote(session('a', { kept: true, deleteAt: now }), now)).toEqual({ kept: true });
  expect([1.2 * day, -day].map((left) => archiveNote(session('a', { deleteAt: now + left }), now))).toEqual([{ deletedIn: 2 }, { deletedIn: 0 }]);
  const background = [{ taskId: '1', agentWork: false }] as never;
  expect([{ background }, { background, scratch: true }, { background, ...working }].map((over) => processesStopped(session('a', over)).length)).toEqual([1, 0, 0]);
});

test('when a session can come back: not this evening after six, and next Monday is never today', () => {
  const offers = (time: number) => snoozeOffers(time).map(({ option, until }) => [option, new Date(until).getDate(), new Date(until).getHours()]);
  expect(offers(now)).toEqual([['thisEvening', 23, 18], ['inOneHour', 23, 13], ['inThreeHours', 23, 15], ['tomorrow', 24, 9], ['nextWeek', 28, 9]]);
  expect(offers(at(28, 19)).map(([option]) => option)).not.toContain('thisEvening');
  expect(offers(at(28, 8)).at(-1)).toEqual(['nextWeek', 4, 9]);
  expect(offers(at(27, 8)).at(-1)).toEqual(['nextWeek', 28, 9]);
  expect(new Date(momentText(at(28, 9))).getTime()).toBe(at(28, 9));
});

test('what was seen is owed when the turn ends, when it is left, and once', () => {
  const owed = (over: Partial<ListedSession>, where: Parameters<typeof seenToSend>[1], sent = new Map<string, number>()) => seenToSend([session('a', { lastActiveAt: 9, ...over })], where, sent).length;
  expect([owed({}, { looking: 'a' }), owed({ seenAt: 9 }, { looking: 'a' }), owed(working, { looking: 'a' }), owed({ ...working, seenAt: 5 }, { looking: 'a' })]).toEqual([1, 0, 0, 0]);
  expect([owed({ ...working, seenAt: 5 }, { leaving: 'a' }), owed(working, {}), owed({}, {}), owed({}, { looking: 'a' }, new Map([['a', 9]]))]).toEqual([1, 1, 0, 0]);
});

test('the archive of the sidebar has its own order, and a row knows its project', () => {
  const gone = { archived: true };
  const rows = rowsOf(hostOf([session('api', { ...gone, folder: '/me/api', lastActiveAt: at(22) }), session('app', gone), session('open')], { projects: [{ path: '~/api', name: 'The API' }] as never }));
  expect(shape(archiveList(rows, hosts, 'age', now))).toEqual([['today', 'app'], ['yesterday', 'api']]);
  expect(shape(archiveList(rows, hosts, 'workspace', now))).toEqual([['app', 'app'], ['The API', 'api']]);
  expect(rows.map(({ listed }) => listed?.name)).toEqual(['The API', undefined, undefined]);
});
