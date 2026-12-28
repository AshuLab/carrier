import { readFileSync } from 'node:fs';
import { expect, test, vi } from 'vitest';
import type { Snapshot } from '../fleet/epics/rows.ts';
import { preferencesStore } from '../../../../src/client/preferences/preferences.ts';
import { sessionRows } from '../sessions/rows.ts';
import type { ListedSession } from '../../../../src/client/sessions/sessions.ts';
import type { TrayActions, TrayFacts } from './facts.ts';
import { trayFace } from './icon.ts';
import type { TrayItem, TrayLine } from './item.ts';
import { trayMenu } from './menu.ts';
import { waiting } from './sessions.ts';

const now = new Date(2026, 11, 23, 12).getTime();
const session = (id: string, over: object = {}) => ({ id, title: id, folder: '/w/app', workspace: { kind: 'folder' }, state: 'idle', live: true, turn: null, background: [], archived: false, pinned: false, scratch: false, seenAt: now, snoozedUntil: null, lastActiveAt: now, children: [], preparation: null, ...over }) as unknown as ListedSession;
const rowsOf = (...sessions: ListedSession[]) => sessionRows()([{ id: 'local', name: 'Here', answers: true, sessions, projects: [], home: '/me' }], now);
const asks = { state: 'waiting_approval', turn: { startedAt: now }, lastActiveAt: now - 5000 };
const snapshot = JSON.parse(readFileSync(new URL('../../../../apple/Tests/Fixtures/snapshot.json', import.meta.url), 'utf8')) as Snapshot;

const facts = (over: Partial<TrayFacts> = {}): TrayFacts => ({ rows: [], hosts: [{ id: 'local', name: 'Here', answers: true }], muted: [], offersScratch: false, fleet: { is: 'connecting', standing: { is: 'unknown' } }, awake: { decision: {}, now }, mac: true, now, preferences: preferencesStore({ getItem: () => null, setItem: () => {} }).state(), locale: 'en', ...over });
const doing = () => ({ openSession: vi.fn(), openEpic: vi.fn(), newSession: vi.fn(), newScratch: vi.fn(), openSettings: vi.fn(), awakeFor: vi.fn(), toggleAwake: vi.fn(), setPaused: vi.fn(), checkNow: vi.fn(), startOrStop: vi.fn(), keepRunning: vi.fn(), toggleCall: vi.fn(), toggleMute: vi.fn(), answerCall: vi.fn(), showCall: vi.fn(), dictate: vi.fn(), copyText: vi.fn() }) satisfies TrayActions;
const running: TrayFacts['fleet'] = { is: 'running', standing: { is: 'running' }, snapshot };
const lines = (items: TrayItem[]) => items.filter((item): item is TrayLine => typeof item === 'object' && 'label' in item);

test('the sessions that wait for the person go first, and the ones past the fourth go under', () => {
  const rows = rowsOf(...['a', 'b', 'c', 'd'].map((id, at) => session(id, { lastActiveAt: now - at })), session('asks', asks), session('gone', { archived: true }));
  const actions = doing();
  const items = lines(trayMenu(facts({ rows }), actions));
  expect(items.slice(0, 4).map(({ label, icon, beside }) => [label, icon, beside])).toEqual([['asks', 'needsYou', 'app'], ['a', 'quiet', 'app'], ['b', 'quiet', 'app'], ['c', 'quiet', 'app']]);
  expect(items[4]!.items).toMatchObject([{ label: 'd' }]);
  items[0]!.run!();
  expect(actions.openSession).toHaveBeenCalledWith('local', 'asks');
  expect([waiting({ rows, muted: [] }), waiting({ rows, muted: ['local'] })]).toEqual([1, 0]);
});

test('a session of another host says which, and a scratch one can begin only where there are', () => {
  const rows = sessionRows()([{ id: 'far', name: 'Far', answers: true, sessions: [session('a')], projects: [], home: '/me' }], now);
  const hosts = [...facts().hosts, { id: 'far', name: 'Far', answers: true }];
  const labels = (over: Partial<TrayFacts>) => lines(trayMenu(facts(over), doing())).map(({ label }) => label);
  expect(lines(trayMenu(facts({ rows, hosts }), doing()))[0]!.beside).toBe('app · Far');
  expect([labels({}), labels({ offersScratch: true })].map((all) => all.includes('New scratch session'))).toEqual([false, true]);
});

test('Fleet says how it is, and starts only with what it needs', () => {
  const actions = doing();
  const items = (fleet: TrayFacts['fleet']) => lines(trayMenu(facts({ fleet }), actions));
  const start = (standing: TrayFacts['fleet']['standing']) => items({ is: 'stopped', standing }).find(({ label }) => label.startsWith('Start Fleet'))!;
  expect(items({ is: 'connecting', standing: { is: 'unknown' } }).filter(({ label }) => label.includes('Fleet'))).toEqual([]);
  expect(items({ is: 'stopped', standing: { is: 'ready' } })).toContainEqual({ label: 'Fleet is stopped', icon: 'fleetStopped' });
  start({ is: 'ready' }).run!();
  expect(actions.startOrStop).toHaveBeenCalledOnce();
  expect([start({ is: 'notSet' }), start({ is: 'missing', what: ['identity', 'repos'] })]).toEqual([
    { label: 'Start Fleet (not set up)', icon: 'start' },
    { label: 'Start Fleet (missing: GitHub identity, repositories)', icon: 'start' },
  ]);
  expect(items({ is: 'starting', standing: { is: 'ready' } }).some(({ label, run }) => label === 'Starting Fleet…' && run === undefined)).toBe(true);
  const [paused, going] = [true, false].map((paused) => items({ ...running, snapshot: { ...snapshot, stopping: undefined, paused, problem: null, epics: [] } }));
  expect(paused!.find(({ label }) => label === 'Intake paused')!.icon).toBe('needsYou');
  expect(going!.find(({ label }) => label === 'Fleet running')!.icon).toBe('fleetRunning');
  expect(items({ ...running, snapshot: { ...snapshot, stopping: true } }).filter(({ run }) => run === actions.keepRunning)).toHaveLength(1);
});

test('its epics go by how much they need the person, and only if the person wants them', () => {
  const actions = doing();
  const epics = (over: Partial<TrayFacts>) => lines(trayMenu(facts({ fleet: running, ...over }), actions)).filter(({ key }) => key?.includes('#'));
  const shown = epics({});
  expect(shown[0]!.icon).toBe('epicNeedsYou');
  expect(epics({ preferences: { ...facts().preferences, 'menu.showEpics': false } })).toEqual([]);
  shown[0]!.run!();
  expect(shown[0]!.key).toBe(`${actions.openEpic.mock.lastCall![0].repo}#${actions.openEpic.mock.lastCall![0].issue}`);
  const one = snapshot.epics.find(({ status }) => status === 'running')!;
  const wordsAt = (over: object) => epics({ fleet: { ...running, snapshot: { ...snapshot, epics: [{ ...one, slices: { done: 3, total: 5 }, maxReviews: 4, ...over }] } } })[0]!;
  expect([wordsAt({ stage: 'ship', round: null }), wordsAt({ stage: 'fix', round: 2 }), wordsAt({ stage: null, round: null })].map(({ detail, beside }) => [detail, beside])).toEqual([['building · 3 of 5', '3/5'], ['fixing · 2 changes', '2/4'], ['starting · 3 of 5', '3/5']]);
});

test('the icon shows the epics that run, what waits and the cup, and says it in words', () => {
  expect(trayFace(facts())).toEqual({ count: 0, dot: false, moves: false, awake: false, tip: '' });
  const count = snapshot.epics.filter(({ status }) => status === 'running').length;
  const awake = { decision: { reason: { by: 'hand' as const } }, now };
  expect(trayFace(facts({ fleet: running, awake }))).toMatchObject({ count, dot: true, moves: true, awake: true, tip: `${count} epic${count === 1 ? '' : 's'} running, something needs you, keeping the Mac awake` });
  expect(trayFace(facts({ fleet: running, preferences: { ...facts().preferences, 'menu.animate': false } })).moves).toBe(false);
  expect([trayFace(facts({ rows: rowsOf(session('asks', asks)) })).dot, trayFace(facts({ rows: rowsOf(session('asks', asks)), muted: ['local'] })).dot]).toEqual([true, false]);
});

test('what the app does by itself has no answer from the page, which may not be there', () => {
  expect(lines(trayMenu(facts(), doing())).slice(-4).map(({ role, run }) => [role, run !== undefined])).toEqual([['open', false], [undefined, true], ['about', false], ['quit', false]]);
});

test('a call is in the menu with what can be done with it, and its keys', () => {
  const actions = doing();
  const items = (call: TrayFacts['call']) => trayMenu(facts({ call }), actions);
  expect(items({ phase: 'off', muted: false, hasLast: false }).slice(0, 3)).toMatchObject([{ heading: 'Calls' }, { label: 'Call Carrier' }, { label: 'Call settings…' }]);
  const asking = lines(items({ phase: 'listening', muted: true, hasLast: true, request: { approvalId: 'x', tool: 'Bash', arg: 'ls', choices: [] } }));
  expect(asking.slice(0, 7).map(({ label, beside }) => [label, beside])).toEqual([['Bash', 'ls'], ['Allow', undefined], ['Reject', undefined], ['See the conversation', undefined], ['Unmute', '⌥⇧M'], ['Hang up', '⌥⇧H'], ['Call settings…', undefined]]);
  asking[1]!.run!();
  expect(actions.answerCall).toHaveBeenCalledWith(true);
});

test('dictation offers the last texts to copy, the newest first, and dictates only when it can', () => {
  const actions = doing();
  const entry = (id: string, at: number, outcome: string, cleaned?: string) => ({ id, started: new Date(now - at).toISOString(), text: id, cleaned, model: 'm', audio: 1, transcription: 0, outcome }) as never;
  const items = lines(trayMenu(facts({ dictation: { canDictate: false, entries: [entry('old', 120_000, 'pasted'), entry('lost', 0, 'failed'), entry('new', 60_000, 'pasted', 'New.')] } }), actions));
  const [dictate, last, all] = ['Dictate now', 'Copy last transcript', 'Last transcripts'].map((label) => items.find((item) => item.label === label)!);
  expect([dictate!.run, dictate!.beside]).toEqual([undefined, '⌥⇧Space']);
  last!.run!();
  expect(actions.copyText).toHaveBeenCalledWith('New.');
  expect(lines(all!.items!).map(({ label }) => label)).toEqual(['New.', 'old', 'Open history…']);
});
