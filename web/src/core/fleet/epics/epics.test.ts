import { readFileSync } from 'node:fs';
import { afterEach, beforeEach, expect, test, vi } from 'vitest';
import type { ExecEvent } from '../../../../../src/client/connection/protocol.ts';
import { fakeMemory, fakeService, settled } from '../../../../../src/client/base/fake.ts';
import { fleetConnection, LOOKING_MS } from '../fleet.ts';
import { epicActions } from './actions.ts';
import { findingsOf } from './findings.ts';
import { epicGroups, yourTurn } from './groups.ts';
import { countsOf, outputRows, type OutputRow } from './output.ts';
import type { EpicDetail } from './history.ts';
import { pipeline } from './pipeline.ts';
import { epicRows, type EpicRow, type Snapshot } from './rows.ts';

beforeEach(() => void vi.useFakeTimers());
afterEach(() => void vi.useRealTimers());

const fixture = <Reply>(name: string) => JSON.parse(readFileSync(new URL(`../../../../../apple/Tests/Fixtures/${name}.json`, import.meta.url), 'utf8')) as Reply;
const snapshot = fixture<Snapshot>('snapshot');
const detail = fixture<EpicDetail>('reply-epic');
const rows = epicRows(snapshot);
const running = rows.find(({ state }) => state === 'running')!;
const over = (state: EpicRow['state']) => rows.find((row) => row.state === state)!;

test('the epics by where they are and by repository, and found by title, repository or number', () => {
  const groups = epicGroups(rows, 'status');
  expect(groups.map(({ of }) => of)).toEqual(['needsYou', 'ready', 'working', 'upNext', 'finished']);
  expect(groups.filter(({ startsFolded }) => startsFolded).map(({ of }) => of)).toEqual(['finished']);
  expect(epicGroups([], 'status')).toEqual([]);
  const repos = epicGroups(rows, 'repo');
  expect(repos.map(({ title }) => title)).toEqual(['api', 'web']);
  expect(repos.flatMap(({ rows: mine }) => mine).some(({ state }) => state === 'done')).toBe(false);
  expect(epicGroups(rows, 'repo', '#40').flatMap(({ rows: mine }) => mine.map(({ issue }) => issue))).toEqual([40]);
  expect(epicGroups(rows, 'status', 'nothing like it')).toEqual([]);
  expect(yourTurn(rows)).toHaveLength(rows.filter(({ state }) => state === 'needsYou').length);
});

test('the steps of an epic: where it is, where it stopped and nobody at it while Fleet does not run', () => {
  const states = (row: EpicRow, isHalted?: boolean) => pipeline(row, isHalted).map(({ state }) => state);
  expect(states(over('waiting'))).toEqual(['waiting', 'waiting', 'waiting']);
  expect(states(running)).toEqual(['done', 'current', 'waiting']);
  expect(states(running, true)).toEqual(['done', 'waiting', 'waiting']);
  expect(states(over('done'))).toEqual(['done', 'done', 'done']);
  expect(states(over('cancelled'))).toEqual(['cancelled', 'waiting', 'waiting']);
});

test('the findings of a round: what became of each blocker and what the fixer has', () => {
  expect(findingsOf(detail, 'fix', 1)?.blockers.map(({ id, mark }) => [id, mark])).toEqual([['b2', 'new'], ['b1', 'fixed']]);
  expect(findingsOf(detail, 'review', 2)?.blockers.map(({ mark }) => mark)).toEqual(['carried', 'new', 'fixed']);
  expect(findingsOf(detail, 'fix', 3)?.ready).toBe(true);
  expect(findingsOf(detail, 'ship', 1)).toBeUndefined();
});

test('the output of an agent: its calls together, each subagent where it began and what was cut short', () => {
  const { events } = fixture<{ events: ExecEvent[] }>('reply-events');
  const output = outputRows(events, { slices: detail.slices, running: false });
  expect(output.slice(0, 4).map(({ row }) => row)).toEqual(['say', 'tools', 'note', 'lane']);
  const tools = output[1] as Extract<OutputRow, { row: 'tools' }>;
  expect(tools.calls.map(({ kind, status }) => [kind, status])).toEqual([['read', 'ok'], ['edit', 'ok'], ['shell', 'failed']]);
  const lanes = output.flatMap((row) => (row.row === 'lane' ? [row.lane] : []));
  expect(lanes[0]).toMatchObject({ agentId: 'agent-7', slice: { number: 121 }, lane: 1, counts: { calls: 1, tests: 1 } });
  expect(lanes.every(({ status }) => status !== 'running')).toBe(true);
  expect(countsOf(events.filter(({ agentId }) => agentId === undefined))).toMatchObject({ calls: 3, edits: 1, added: 1, removed: 1, tests: 1, errors: 2 });
});

test('a resumed epic is on its way until it is seen out of its stop, and a refusal goes when it does', async () => {
  const { open, opened } = fakeService();
  const fleet = fleetConnection(open, async () => ({}), fakeMemory());
  fleet.start();
  const service = opened[0]!;
  service.say({ event: 'hello', protocol: 3, pid: 1, startedAt: 0, version: '1', capabilities: ['resumeEpic'] });
  const epic = { repo: 'acme/web', issue: 1 };
  const say = async (status: string) => {
    await vi.advanceTimersByTimeAsync(LOOKING_MS);
    await service.reply(service.take('snapshot'), { now: Date.now(), epics: [{ ...epic, status }] });
  };
  const actions = epicActions(fleet);
  actions.start();
  await service.reply(service.take('snapshot'), { now: 0, epics: [{ ...epic, status: 'needs_human' }] });
  expect([actions.can('resumeEpic'), actions.can('dismissEpic')]).toEqual([true, false]);

  void actions.resume(epic);
  await service.refuse(service.take('resumeEpic'), 'github.unavailable');
  expect(actions.state().resuming).toEqual({});
  expect(actions.changes.state().problems['resume acme/web#1']).toMatchObject({ code: 'github.unavailable' });

  void actions.resume(epic);
  await service.reply(service.take('resumeEpic'), undefined);
  await settled();
  expect(Object.keys(actions.state().resuming)).toEqual(['acme/web#1']);
  await say('running');
  expect(actions.state().resuming).toEqual({});
  actions.stop();
  fleet.stop();
});
