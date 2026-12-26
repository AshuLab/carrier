import { readFileSync } from 'node:fs';
import { expect, test, vi } from 'vitest';
import type { Snapshot } from '../fleet/epics/rows.ts';
import { preferencesStore } from '../preferences/preferences.ts';
import { sessionRows } from '../sessions/rows.ts';
import type { ListedSession } from '../sessions/sessions.ts';
import { trayMenu, waiting, type TrayActions, type TrayFacts, type TrayItem } from './menu.ts';

const now = new Date(2026, 11, 23, 12).getTime();
const session = (id: string, over: object = {}) => ({ id, title: id, folder: '/w/app', workspace: { kind: 'folder' }, state: 'idle', live: true, turn: null, background: [], archived: false, pinned: false, scratch: false, seenAt: now, snoozedUntil: null, lastActiveAt: now, children: [], preparation: null, ...over }) as unknown as ListedSession;
const rowsOf = (...sessions: ListedSession[]) => sessionRows()([{ id: 'local', name: 'Here', answers: true, sessions, projects: [], home: '/me' }], now);
const asks = { state: 'waiting_approval', turn: { startedAt: now }, lastActiveAt: now - 5000 };
const snapshot = JSON.parse(readFileSync(new URL('../../../../apple/Tests/Fixtures/snapshot.json', import.meta.url), 'utf8')) as Snapshot;

const facts = (over: Partial<TrayFacts> = {}): TrayFacts => ({ rows: [], muted: [], fleetStopped: false, awake: { decision: {}, now }, preferences: preferencesStore({ getItem: () => null, setItem: () => {} }).state(), locale: 'en', ...over });
const doing = () => ({ openSession: vi.fn(), openEpic: vi.fn(), newSession: vi.fn(), awakeFor: vi.fn(), toggleAwake: vi.fn(), setPaused: vi.fn(), checkNow: vi.fn(), startOrStop: vi.fn() }) satisfies TrayActions;
type Line = Extract<TrayItem, { label: string }>;
const lines = (items: TrayItem[]) => items.filter((item): item is Line => typeof item === 'object' && 'label' in item);

test('the sessions that wait for the person go first, and the ones past the fourth go under', () => {
  const rows = rowsOf(...['a', 'b', 'c', 'd'].map((id, at) => session(id, { lastActiveAt: now - at })), session('asks', asks), session('gone', { archived: true }));
  const actions = doing();
  const items = lines(trayMenu(facts({ rows }), actions));
  expect(items.slice(0, 4).map(({ label }) => label)).toEqual(['● asks', 'a', 'b', 'c']);
  expect(items[4]!.items).toMatchObject([{ label: 'd' }]);
  items[0]!.run!();
  expect(actions.openSession).toHaveBeenCalledWith('local', 'asks');
  expect([waiting({ rows, muted: [] }), waiting({ rows, muted: ['local'] })]).toEqual([1, 0]);
});

test('Fleet can be started when it is stopped and stopped when it runs, and its epics show only if the person wants them', () => {
  const actions = doing();
  const epics = (over: Partial<TrayFacts>) => lines(trayMenu(facts(over), actions)).filter(({ key }) => key?.includes('#'));
  const labels = (over: Partial<TrayFacts>) => lines(trayMenu(facts(over), actions)).map(({ label }) => label);
  expect(labels({}).filter((label) => label.includes('Fleet'))).toEqual([]);
  expect(labels({ fleetStopped: true })).toContain('Start Fleet');
  expect(labels({ snapshot })).toContain('Stop Fleet');
  const shown = epics({ snapshot });
  expect(shown.length).toBeGreaterThan(0);
  expect(shown[0]!.label.startsWith('● ')).toBe(true);
  expect(epics({ snapshot, preferences: { ...facts().preferences, 'menu.showEpics': false } })).toEqual([]);
  shown[0]!.run!();
  expect(shown[0]!.key).toBe(`${actions.openEpic.mock.lastCall![0].repo}#${actions.openEpic.mock.lastCall![0].issue}`);
});

test('opening the window and leaving are done by the app, which the page may not be there to answer', () => {
  expect(lines(trayMenu(facts(), doing())).slice(-2).map(({ role, run }) => [role, run])).toEqual([['open', undefined], ['quit', undefined]]);
});
