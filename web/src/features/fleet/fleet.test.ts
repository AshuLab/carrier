import { readFileSync } from 'node:fs';
import { join } from 'node:path';
import { expect, test } from 'vitest';
import type { EpicDetail } from '../../core/fleet/epics/pipeline.ts';
import { epicRounds } from '../../core/fleet/epics/rounds.ts';
import { epicRows, type EpicState, type Snapshot } from '../../core/fleet/epics/rows.ts';
import type { Preferences } from '../../core/preferences/preferences.ts';
import { detailGroups } from './epic/detail-rows.ts';
import { reviewSteps, roundTag } from './epic/review-words.ts';
import { homeLine, progressLine, queueLine, roomWords, stopLine } from './home-words.ts';

const fixture = <Reply>(name: string): Reply => JSON.parse(readFileSync(join(import.meta.dirname, '../../../../apple/Tests/Fixtures', `${name}.json`), 'utf8'));
const snapshot = fixture<Snapshot>('snapshot');
const detail = fixture<EpicDetail>('reply-epic');
const chosen = { 'display.timeStyle': 'relative', 'display.clock': 'h24' } as Preferences;
const rowOf = <State extends EpicState>(state: State) => epicRows(snapshot).find((row) => row.state === state) as Extract<ReturnType<typeof epicRows>[number], { state: State }>;

test('the place in the queue is said in English ordinals', () => {
  expect([1, 2, 3, 4, 11, 12, 13, 21, 111].map((place) => queueLine(place, undefined))).toEqual(['1st', '2nd', '3rd', '4th', '11th', '12th', '13th', '21st', '111th'].map((place) => `${place} in queue`));
});

test('the home says who takes the room that is left', () => {
  const next = snapshot.queue[0]!;
  const name = `${next.repo.split('/')[1]} #${next.issue}`;
  expect(roomWords({ ...snapshot, slots: { busy: 2, total: 3 } })).toEqual({ title: '1 free', line: `${name} starts on the next check`, isFull: false });
  expect(roomWords({ ...snapshot, slots: { busy: 3, total: 3 } })).toMatchObject({ isFull: true, line: expect.stringContaining(name) });
  expect(homeLine({ ...snapshot, nextCheckAt: null })).toMatch(/repos · up /);
});

test('a stopped epic says why once, and how many rounds it had', () => {
  const { epic } = rowOf('needsYou');
  const at = { ...epic, needsHumanKind: 'review_limit' as const, round: 5, maxReviews: 5, blockers: 0 };
  expect(stopLine({ ...at, needsHumanReason: 'Review limit reached' })).toBe('review limit reached (5/5)');
  expect(stopLine({ ...at, needsHumanReason: 'The tests fail', blockers: 1 })).toBe('review limit reached (5/5) · The tests fail · 1 blocker open');
});

test('a running epic counts slices while it ships and rounds after', () => {
  const { epic } = rowOf('running');
  expect(progressLine({ ...epic, stage: 'ship', slices: { done: 1, total: 4 } })).toBe('1/4 slices');
  expect(progressLine({ ...epic, stage: 'review', round: 2, maxReviews: 5 })).toBe('round 2/5');
});

test('a round says its steps, and leaves the fix out when there is nothing to fix', () => {
  const row = rowOf('needsYou');
  const { current, earlier } = epicRounds(row, detail);
  expect(roundTag(current!)).toEqual({ words: 'still open', tone: 'warning' });
  expect(reviewSteps(current!, row).map(({ state, title }) => [state, title])).toEqual([['done', 'Codex reviewed'], ['stopped', 'Limit reached']]);
  expect(reviewSteps(earlier.at(-1)!, row).map(({ state }) => state)).toEqual(['done', 'done', 'done']);
  expect(reviewSteps({ id: 9, number: 1, state: 'reviewing', blockers: [] }, row).map(({ state }) => state)).toEqual(['current', 'waiting', 'waiting']);
});

test('the figures of an epic: what is not known has no value, and links go to its repository', () => {
  const rowsOf = (row: Parameters<typeof detailGroups>[0]['row'], known?: EpicDetail) => detailGroups({ row, detail: known, now: snapshot.now, chosen }).flatMap(({ rows }) => rows);
  const find = (rows: ReturnType<typeof rowsOf>, label: string) => rows.find((row) => row.label === label);
  const stopped = rowsOf(rowOf('needsYou'), detail);
  expect(find(stopped, 'Pull request')).toMatchObject({ value: '#50', url: 'https://github.com/acme/api/pull/50' });
  expect(find(stopped, 'Checks')).toMatchObject({ tone: 'destructive' });
  const waiting = rowsOf(rowOf('waiting'));
  expect(find(waiting, 'Pull request')).toMatchObject({ value: 'not yet' });
  expect(find(waiting, 'Checks')!.value).toBeUndefined();
  expect(find(waiting, 'Last activity')).toBeUndefined();
});
