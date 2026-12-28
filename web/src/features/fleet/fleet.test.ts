import { readFileSync } from 'node:fs';
import { join } from 'node:path';
import { expect, test } from 'vitest';
import { epicGroups } from '../../core/fleet/epics/groups.ts';
import { epicRows, type EpicState, type Snapshot } from '../../core/fleet/epics/rows.ts';
import { preferenceDefaults as chosen } from '../../../../src/client/preferences/preferences.generated.ts';
import { fleetControl, startSteps, type Known } from './control-words.ts';
import { homeLine, progressLine, roomWords, stopLine, turnAction } from './home-words.ts';
import { besideWords, detailWords, groupCount, groupTitle, progressOf, toolsOf } from './sidebar-words.ts';
import { queuePlaceWords } from './time-words.ts';

const snapshot: Snapshot = { ...JSON.parse(readFileSync(join(import.meta.dirname, '../../../../apple/Tests/Fixtures/snapshot.json'), 'utf8')), stopping: undefined };
const times = { now: snapshot.now, chosen };
const rowOf = <State extends EpicState>(state: State) => epicRows(snapshot).find((row) => row.state === state) as Extract<ReturnType<typeof epicRows>[number], { state: State }>;

test('the place in the queue is said in English ordinals', () => {
  expect([1, 2, 3, 4, 11, 12, 13, 21, 111].map(queuePlaceWords)).toEqual(['1st', '2nd', '3rd', '4th', '11th', '12th', '13th', '21st', '111th'].map((place) => `${place} in queue`));
});

test('the home says who takes the room that is left', () => {
  const next = snapshot.queue[0]!;
  const name = `${next.repo.split('/')[1]} #${next.issue}`;
  expect(roomWords({ ...snapshot, slots: { busy: 2, total: 3 } })).toEqual({ title: '1 free', line: `${name} starts on the next check`, isFull: false });
  expect(roomWords({ ...snapshot, slots: { busy: 3, total: 3 } })).toMatchObject({ isFull: true, line: expect.stringContaining(name) });
  expect(homeLine(snapshot)).toMatch(/repos · up /);
});

test('a stopped epic says why once, and its button what its page asks', () => {
  const { epic } = rowOf('needsYou');
  const at = { ...epic, needsHumanKind: 'review_limit' as const, round: 5, maxReviews: 5, blockers: 0, positions: undefined };
  expect(stopLine({ ...at, needsHumanReason: 'The tests fail' })).toBe('Review limit reached (5/5)');
  expect(stopLine({ ...at, blockers: 1 })).toBe('Review limit reached (5/5) · 1 blocker open');
  const can = () => true;
  expect(turnAction(at, snapshot, can)).toBeUndefined();
  expect(turnAction({ ...at, needsHumanKind: 'agent_needs_human' }, snapshot, can)).toEqual({ words: 'Answer', writes: true });
  expect(turnAction({ ...at, needsHumanKind: 'agent_needs_human' }, snapshot, () => false)).toBeUndefined();
});

test('a running epic counts slices while it ships and rounds after', () => {
  const { epic } = rowOf('running');
  expect(progressLine({ ...epic, stage: 'ship', slices: { done: 1, total: 4 } })).toBe('1/4 slices');
  expect(progressLine({ ...epic, stage: 'review', round: 2, maxReviews: 5 })).toBe('review 2 of 5');
});

test('the side bar says where each epic is, and what ran as stopped while Fleet does not', () => {
  const groups = epicGroups(epicRows(snapshot), 'status');
  const working = groups.find(({ of }) => of === 'working')!;
  const [row] = working.rows;
  const live = { isOff: false, byRepo: false };
  expect([groupTitle(working, snapshot, false), groupTitle(working, snapshot, true)]).toEqual(['Working', 'Left halfway']);
  expect(groupCount(working, snapshot, { isOff: false, isSearching: false })).toBe(`${working.rows.filter(({ state }) => state === 'running').length} of ${snapshot.slots.total}`);
  expect(detailWords(row!, times, live)).not.toMatch(/^Stopped at/);
  expect(detailWords(row!, times, { ...live, isOff: true })).toMatch(/^Stopped at: /);
  expect([besideWords(row!, times, false) !== '', besideWords(row!, times, true)]).toEqual([true, '']);
  expect(progressOf(rowOf('ready'), false)).toEqual({ done: 4 });
  expect(progressOf(rowOf('needsYou'), false)!.next).toBe('stopped');
  expect(progressOf(rowOf('waiting'), false)).toBeUndefined();
  expect(toolsOf(row!, snapshot).length).toBeGreaterThan(0);
});

// The cases of `apple/Tests/CarrierCoreTests/Fleet/FleetControlTests.swift`.

const control = (over: Partial<Known>) => fleetControl({ work: 'stopped', isStarting: false, isReady: true, isOtherVersion: false, ...over });
const live = (more: Partial<Snapshot>) => ({ snapshot: { ...snapshot, problem: null, paused: false, nextCheckAt: snapshot.now + 180_000, ...more }, isOff: false });
const slots = (busy: number) => ({ slots: { busy, total: 3 } });

test('the block of a running Fleet says how busy it is and offers check, pause and stop', () => {
  expect(control({ work: 'running', shown: live(slots(2)) })).toEqual({ is: 'running', title: 'Running', line: '2 working and room for 1 more. Next check in 3m.', buttons: ['checkNow', 'pause', 'stop'] });
  expect(control({ work: 'idle', shown: live(slots(0)) })).toMatchObject({ is: 'idle', title: 'Idle', line: 'Nothing running, room for 3. Next check in 3m.' });
  expect(control({ work: 'running', shown: live(slots(3)) }).line).toMatch(/^3 working, no room left\./);
});

test('a paused one offers resume, one that stops waits or stops now, and a problem shows its words', () => {
  expect(control({ work: 'paused', shown: live({ ...slots(2), paused: true }) })).toMatchObject({ line: 'Takes no new work. The 2 running go on until they end.', buttons: ['stop', 'resume'] });
  expect(control({ work: 'stopping', shown: live({ stopping: true }) }).buttons).toEqual(['stopNow', 'keepRunning']);
  expect(control({ work: 'problem', shown: live({ problem: 'GitHub is not answering' }) })).toMatchObject({ is: 'problem', line: 'GitHub is not answering', buttons: ['checkNow', 'pause', 'stop'] });
  expect(control({ work: 'problem', isOtherVersion: true }).buttons).toEqual([]);
});

test('a stopped one says what starting will do, and one that could not start offers it again', () => {
  const kept = (epics: Snapshot['epics']) => ({ snapshot: { ...snapshot, repos: 4, epics }, isOff: true });
  expect(control({ shown: kept(snapshot.epics) }).line).toMatch(/^When it starts, \d+ piece.*looks for more in 4 repositories\.$/);
  expect(control({ shown: kept([]) })).toMatchObject({ line: 'When it starts, it looks for work in 4 repositories.', buttons: ['start'] });
  expect(control({ isStarting: true })).toMatchObject({ is: 'starting', title: 'Starting' });
  expect(control({ failure: 'It exited.' })).toMatchObject({ is: 'failed', line: 'It exited. Nothing was lost.', buttons: ['retry'] });
  const lacks = { isReady: false, missing: 'Choose a repository.' };
  expect(control(lacks)).toMatchObject({ line: 'Choose a repository.', buttons: ['settings', 'start'] });
  expect(control({ ...lacks, failure: 'It exited.' })).toMatchObject({ line: 'Choose a repository.', buttons: ['settings', 'retry'] });
});

test('the steps of a start mark the one that failed with the last thing it said', () => {
  const shown = { snapshot, isOff: true };
  expect(startSteps(undefined, shown).map(({ state }) => state)).toEqual(['done', 'current', 'waiting', 'waiting']);
  expect(startSteps('one\ncarrier: gh said no\n', shown)[1]).toMatchObject({ state: 'error', detail: 'carrier: gh said no · Fix what it says and press Retry.' });
  expect(startSteps(undefined, { ...shown, snapshot: { ...snapshot, epics: [] } })).toHaveLength(3);
});
