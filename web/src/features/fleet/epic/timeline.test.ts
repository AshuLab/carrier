import { readFileSync } from 'node:fs';
import { expect, test } from 'vitest';
import type { Answer } from '../../../core/fleet/epics/answers.ts';
import type { EpicDetail, Run } from '../../../core/fleet/epics/history.ts';
import { epicRows, type ActiveEpic, type EpicRow, type Snapshot } from '../../../core/fleet/epics/rows.ts';
import { preferenceDefaults as defaults } from '../../../../../src/client/preferences/preferences.generated.ts';
import type { FleetConfig } from '../../../core/settings/roles.ts';
import { rowsOf, timeline, type TimelineInput, type TimelineStep } from './timeline.ts';

// The cases and the words of `apple/Tests/CarrierCoreTests/Epics/EpicTimelineTests.swift`.

type State = { name: string; active?: ActiveEpic; queued?: Snapshot['queue'][number]; done?: Snapshot['done'][number]; finished?: Snapshot['finished'][number]; sessions?: Run[]; live?: Snapshot['sessions']; reply?: EpicDetail };
const file = JSON.parse(readFileSync(new URL('../../../../../apple/Tests/Fixtures/timeline-epics.json', import.meta.url), 'utf8')) as { now: number; epics: State[] };
const times = { now: file.now, chosen: defaults };
const stateOf = (name: string) => structuredClone(file.epics.find((epic) => epic.name === name)!);
const rowOf = ({ active, queued, done, finished }: State): EpicRow =>
  epicRows({ epics: active ? [active] : [], queue: queued ? [queued] : [], done: done ? [done] : [], finished: finished ? [finished] : [] } as unknown as Snapshot)[0]!;
const inputOf = (state: State, more: Partial<TimelineInput> = {}): TimelineInput => ({ row: rowOf(state), history: (state.sessions ?? []).toReversed(), detail: state.reply, live: state.live, times, ...more });
const steps = (state: State | string, more?: Partial<TimelineInput>) => timeline(inputOf(typeof state === 'string' ? stateOf(state) : state, more));
const current = (all: TimelineStep[]) => all.find(({ state }) => state !== 'done' && state !== 'toCome')!;
const next = (all: TimelineStep[]) => all.find(({ state }) => state === 'toCome')?.line;
const titles = (all: TimelineStep[]) => all.map(({ title }) => title);
const marks = ({ agents }: TimelineStep) => agents.map(({ mark }) => mark?.text);

test.each([
  ['con', ['Building', 'Review', 'Final review', 'Ready for test'], '31m', 'When all 5 slices are done, the reviewer looks at it.'],
  ['fix', ['Build', 'Fixing', 'Review 2', 'Final review', 'Ready for test'], 'review 1 of 5 · 13m', 'When it is done, the reviewer checks the fixes.'],
  ['r2', ['Build', 'Review 1', 'Reviewing', 'Final review', 'Ready for test'], 'review 2 of 5 · 4m', 'If it approves, the final review starts. If it asks for changes, review 3 of 5 starts.'],
  ['three', ['Build', 'Review 1', 'Reviewing', 'Final review', 'Ready for test'], 'review 2 of 5 · 4m', 'If they all approve, the final review starts. If any asks for changes, review 3 of 5 starts.'],
  ['obs', ['Build', 'Review 1', 'Fixing', 'Final review', 'Ready for test'], 'review 2 of 5 · 9m', 'When it is done, the final review starts.'],
  ['lead', ['Build', 'Review 1', 'Review 2', 'Final review', 'Ready for test'], '3m', 'If it approves, it is ready for test. If it asks for changes, the builder fixes them and it looks again.'],
  ['triage', ['Triaging', 'Build', 'Review', 'Ready for test'], '1m', 'If it is clear and small, the build starts. If a decision is missing, it asks you.'],
  ['refine', ['Triage', 'Refining', 'Build', 'Review', 'Ready for test'], '3m', 'Once that is clear, the build starts.'],
  ['starting', ['Building', 'Review', 'Ready for test'], '0s', 'When it is done, a reviewer looks at it.'],
])('%s names its steps and what comes next', (name, names, detail, then) => {
  const all = steps(name);
  expect([titles(all), current(all).detail, next(all)]).toEqual([names, detail, then]);
});

test('a done step says what it left and how long it took', () => {
  const [build, first, second] = steps('lead');
  expect([build, first, second].map((step) => [step!.line, step!.time])).toEqual([['5 slices', '48m'], ['2 changes, fixed', '20m'], ['approved', '6m']]);
  expect(steps('single')[0]!.line).toBe('contained');
  expect(steps('refine')[0]!.line).toBe('needs shaping');
  expect(steps('attended')[1]!.line).toBe('approved, 2 suggestions');
});

test('the working agent comes first, with who it is and what it does', () => {
  const [builder, reviewer] = current(steps('fix')).agents;
  expect(builder).toMatchObject({ role: 'Builder', isWorking: true, says: 'Fixing the 2 changes', action: { kind: 'edit', text: 'links.ts' } });
  expect(reviewer).toMatchObject({ role: 'Reviewer', isWorking: false, mark: { text: '2 changes', tone: 'warning' }, time: '9m' });
  expect(reviewer!.action).toBeUndefined();
  expect(current(steps('r2')).agents[0]!.says).toBe('Checking the 2 fixes');
  expect(current(steps('three')).agents.map(({ role }) => role)).toEqual(['Reviewer', 'Seguridad Api', 'Usabilidad']);
  expect(current(steps('obs')).agents[0]!.says).toBe('Working on the 2 suggestions');
});

test('only what is set is said of an agent, and its bot and effort come from the settings', () => {
  const { account, model, effort, bot, action } = current(steps('missing')).agents[0]!;
  expect([account, model, effort, bot, action]).toEqual([undefined, undefined, undefined, undefined, undefined]);
  const run = stateOf('con').sessions![0]!;
  const config = { profiles: { [run.profile ?? 'acme-author']: { kind: 'forge', agent: 'acme-bot' } }, agents: { author: { profile: run.profile ?? 'acme-author', model: run.agent.model, effort: 'high' } } } as unknown as FleetConfig;
  expect(current(steps('con', { config })).agents[0]).toMatchObject({ effort: 'high', bot: 'acme-bot' });
});

test('a second attempt is in the same step beside the failed one', () => {
  const { agents } = current(steps('retry'));
  expect(agents.map(({ attempt, mark }) => [attempt, mark?.text])).toEqual([['2nd attempt', undefined], [undefined, 'failed']]);
});

test.each([['stopped', 'Build', 'waiting for you'], ['limit', 'Review 2 of 2', '1 change'], ['error', 'Build', 'failed']])('%s stops at its step', (name, title, mark) => {
  const all = steps(name);
  const at = current(all);
  expect([at.state, at.title, marks(at)[0], next(all)]).toEqual(['stopped', title, mark, 'It goes on when you resume it.']);
  expect(at.agents.some(({ isWorking }) => isWorking)).toBe(false);
});

test('a queued one says when it starts', () => {
  const all = steps('queued', { slots: { busy: 2, total: 3 } });
  expect(titles(all)).toEqual(['Up next', 'Build', 'Review', 'Ready for test']);
  expect(all[0]).toMatchObject({ detail: '1st in queue', line: 'It starts when there is room. There are 2 at work and the limit is 3, so it goes in at the next check.' });
  expect(steps('queued')[0]!.line).toBeUndefined();
});

test('one that is over keeps its whole history', () => {
  const ready = steps('ready');
  expect(titles(ready)).toEqual(['Build', 'Review 1', 'Review 2', 'Final review', 'Ready for test', 'Merged']);
  expect(ready[4]!.line).toBe('4 slices, 2 reviews, CI passed, in 1h 16m. 1 suggestion was left unanswered.');
  expect(steps('merged').at(-1)).toMatchObject({ title: 'Merged', line: '1h 16m of work' });
  expect(steps('cancelled').at(-1)).toMatchObject({ state: 'cancelled', line: 'you closed the issue on GitHub' });
});

test('it stands without what Fleet says of the epic', () => {
  for (const state of file.epics) expect(timeline({ row: rowOf(state), history: [], times }).length, state.name).toBeGreaterThan(0);
  expect(current(steps('deaf'))).toMatchObject({ state: 'stopped', title: 'Build', detail: undefined });
});

test('one that started again reads each review from its own attempt', () => {
  const all = steps('attempts');
  expect(titles(all)).toEqual(['Build', 'Review 1', 'Build', 'Review 1', 'Final review', 'Ready for test']);
  expect([all[1]!.line, all[3]!.line, marks(all[1]!).at(-1)]).toEqual(['2 changes, fixed', 'approved', '2 changes']);
});

test('a review set aside neither decides the line nor shows a verdict', () => {
  const state = stateOf('moved');
  const review = () => steps(state)[1]!;
  expect([review().line, marks(review())]).toEqual(['approved', ['approved', undefined]]);
  delete state.sessions![2]!.setAside; // run again, with nothing that marks the first
  expect([review().line, marks(review())]).toEqual(['approved', ['approved', undefined]]);
  state.sessions!.splice(1, 2, { ...state.sessions![2]!, setAside: true }); // and not run again yet
  expect([review().line, marks(review())[0]]).toEqual([undefined, undefined]);
});

test('its time is the time worked, and the counts go to the reviewer that found them', () => {
  expect(current(steps('resumed')).detail).toBe('1h 4m');
  const silent = steps('silent');
  expect(marks(silent[1]!)).toEqual(['CI passed', '2 changes', 'failed']);
  expect(current(silent).agents[0]!.says).toBe('Checking the fixes');
});

test('an answer is above the agent that asked, or in the step of its stage', () => {
  const state = stateOf('lead');
  const asked = state.sessions!.toReversed()[1]!;
  const answer: Answer = { at: asked.startedAt + 1, stage: 'ship', round: null, slot: null, text: 'Keep it', option: null, files: [], side: null };
  const step = steps(state, { answers: [answer] }).find(({ answers }) => answers.length > 0)!;
  const rows = rowsOf(step).map((row) => ('answer' in row ? 'you' : row.agent.id));
  expect(rows[rows.indexOf('you') + 1]).toBe(asked.executionId);
  expect(steps({ ...state, sessions: [] }, { answers: [{ ...answer, stage: 'lead' }] }).find(({ answers }) => answers.length > 0)!.kind).toBe('final');
  const sided = (['author', 'reviewer', 'more', 'brand_new'] as Answer['side'][]).map((side) => ({ ...answer, stage: 'lead' as const, text: null, side }));
  expect(steps({ ...state, sessions: [] }, { answers: sided }).flatMap(({ answers }) => answers.map(({ side }) => side))).toEqual(['Go with the builder', 'Go with the reviewer', 'Let them go on with more reviews', 'You decided the disagreement']);
});

test.each(['stopped', 'ask'])('%s does not wait any more once it is answered', (name) => {
  const { sessions: [last] = [] } = stateOf(name);
  const asking = steps(name, { hasBox: true });
  const answered = steps(name, { isAnswered: true, note: 'Saved.' });
  expect(current(asking).agents[0]).toMatchObject({ mark: { text: 'waiting for you' }, says: last!.result!.summary });
  expect(current(answered).agents[0]).toMatchObject({ mark: { text: 'asked', tone: 'secondary' }, says: last!.result!.reason ?? last!.result!.summary });
  expect([current(asking).state, current(answered).state]).toEqual(['stopped', 'current']);
  expect(answered.flatMap(({ note }) => note ?? [])).toEqual(['Saved.']);
  expect(next(asking)).not.toBe(next(answered));
});

test('with Fleet stopped the working step is left halfway, and one that needs the person says to start it', () => {
  const step = steps('r2', { isOff: true }).find(({ state }) => state === 'halfway')!;
  expect([step.title, step.detail]).toEqual(['Review 2 of 5', undefined]);
  expect(step.agents[0]).toMatchObject({ isWorking: false, mark: { text: 'cut' }, says: 'It goes on in the same session when you start Fleet.' });
  expect(next(steps('stopped', { isOff: true }))).toBe('Start Fleet to answer or resume it.');
});
