import { readFileSync } from 'node:fs';
import { expect, test, vi } from 'vitest';
import { Refused } from '../../../../../src/client/connection/service.ts';
import { preferenceDefaults as chosen } from '../../../../../src/client/preferences/preferences.generated.ts';
import type { Fleet } from '../fleet.ts';
import { epicActions } from './actions.ts';
import { yourTurn } from './groups.ts';
import { quotaStop } from './quota.ts';
import { epicRows, type ActiveEpic, type Snapshot } from './rows.ts';
import { goesOnWords } from './words.ts';

// The cases of `apple/Tests/CarrierCoreTests/Epics/QuotaTests.swift`. The fixture's now is 2027-01-15 08:00 UTC.

vi.stubEnv('TZ', 'UTC');
const file = JSON.parse(readFileSync(new URL('../../../../../apple/Tests/Fixtures/timeline-epics.json', import.meta.url), 'utf8')) as { now: number; epics: { name: string; active?: ActiveEpic }[] };
const epic = (name: string) => structuredClone(file.epics.find((one) => one.name === name)!.active!);
const all = () => true;
const stop = (name: string, params: object = {}, more: Partial<ActiveEpic> = {}, can: Parameters<typeof quotaStop>[1] = all) => {
  const of = epic(name);
  return quotaStop({ ...of, needsHumanParams: { ...of.needsHumanParams, ...params }, ...more } as ActiveEpic, can, file.now);
};
const moves = (...args: Parameters<typeof stop>) => stop(...args)?.choices.flatMap((choice) => (choice.do === 'move' ? [choice.move] : [])) ?? [];

test('it offers to wait and every other account of the role that ran out', () => {
  expect(stop('quota')).toMatchObject({ account: 'claude-work', isBack: false, choices: [{ do: 'wait' }, { do: 'move', to: 'claude', move: { author: 'claude' } }, { do: 'move', to: 'codex', move: { author: 'codex' } }] });
  expect(stop('quota-untimed')!.choices.map(({ do: what }) => what)).toEqual(['move', 'move']);
  expect(stop('quota', {}, { quotaBackAt: file.now - 1 })!.isBack).toBe(true);
});

test('there is nothing to choose for a stop that is not on the quota', () => {
  expect(stop('quota', {}, {}, () => false)).toBeUndefined();
  expect(stop('quota-waiting')).toBeUndefined();
  expect(stop('stopped')).toBeUndefined();
  expect(stop('quota', { cause: 'serverError' })).toBeUndefined();
  expect(stop('quota-untimed', {}, { options: undefined })).toBeUndefined();
});

test('the role that ran out is the one moved, from its own stage', () => {
  const fix = { stage: 'fix' } as const;
  expect(moves('quota-untimed', { role: 'reviewer' }, fix)[0]).toEqual({ reviewer: 'claude', from: 'fix' });
  expect(moves('quota-untimed', { role: 'lead' }, { lead: true, stage: 'review' })[0]).toEqual({ lead: 'claude', from: 'review' });
  expect(moves('quota-untimed', { role: 'security' }, fix)[0]).toEqual({ extraReviewers: { security: 'claude' }, from: 'fix' });
  expect(moves('quota-untimed', { role: 'author' }, { ...fix, preparing: 'triage' })[0]).toEqual({ author: 'claude' });
  expect(moves('quota-untimed', { role: 'lead' }, fix, (request) => request === 'waitForQuota')).toEqual([]);
  expect(moves('quota-untimed', { role: 'author', ranOut: 'codex gpt-6, claude-work claude-sonnet-5' }, fix)).toHaveLength(1);
});

test('with several out, one choice moves them all to an account that ran out for none', () => {
  const params = { role: 'reviewer', option: 'claude-work', ranOut: '', roles: 'reviewer,security', outOptions: 'claude-work,codex' };
  const more = { stage: 'review' as const, options: { names: ['claude', 'claude-work', 'codex', 'spare'] } as ActiveEpic['options'] };
  expect(stop('quota-untimed', params, more)!.choices.map((choice) => choice.do === 'move' && choice.to)).toEqual(['claude', 'spare']);
  expect(moves('quota-untimed', params, more)[0]).toEqual({ reviewer: 'claude', extraReviewers: { security: 'claude' }, from: 'review' });
  expect(stop('quota-untimed', params, more, (request) => request !== 'resumeReviewerOptions')).toBeUndefined();
});

test.each([[4, 'Goes on at 12:00'], [17, 'Goes on tomorrow at 01:00'], [90, 'Goes on Jan 19 at 02:00'], [-1, 'Goes on at the next check']])('one that waits %i hours says when it goes on', (hours, words) => {
  const waiting = { ...epic('quota-waiting'), resumeAt: file.now + hours * 3_600_000 };
  const times = { now: file.now, chosen: { ...chosen, 'display.clock': 'h24' as const } };
  expect(goesOnWords('en-US', waiting, times)).toBe(words);
  expect(goesOnWords('en-US', waiting, { ...times, isHeld: true })).toBe('Goes on when Fleet is resumed');
});

test('waiting takes the epic out of what needs the person', () => {
  const rows = epicRows({ epics: [epic('quota-waiting')], queue: [], done: [], finished: [] } as unknown as Snapshot);
  expect(rows.map(({ state }) => state)).toEqual(['resting']);
  expect(yourTurn(rows)).toEqual([]);
});

test('a move from fix that moved the head goes on at review, and any other refusal is said', async () => {
  const asked: object[] = [];
  let code = 'resume.pullRequestHeadChanged';
  const ask = vi.fn(async (_: string, args: { from?: string }) => {
    asked.push(args);
    if (args.from === 'fix') throw new Refused(code, code);
  });
  const actions = epicActions({ ask, readAll: () => {}, state: () => ({ answers: [] }), snapshot: { state: () => ({}), subscribe: () => () => {} } } as unknown as Fleet);
  const key = { repo: 'acme/web', issue: 7 };
  await actions.resume(key, { author: 'codex', from: 'fix' });
  expect(asked).toEqual([{ ...key, author: 'codex', from: 'fix' }, { ...key, author: 'codex', from: 'review' }]);
  code = 'github.unavailable';
  await actions.resume({ ...key, issue: 8 }, { author: 'codex', from: 'fix' });
  expect(asked).toHaveLength(3);
  expect(actions.changes.state().problems['resume acme/web#8']).toBeInstanceOf(Refused);
});
