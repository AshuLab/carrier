import { readFileSync } from 'node:fs';
import { expect, test } from 'vitest';
import type { EpicDetail, Run } from '../../../core/fleet/epics/history.ts';
import { epicRows, type ActiveEpic, type EpicRow, type Snapshot } from '../../../core/fleet/epics/rows.ts';
import { preferenceDefaults as chosen } from '../../../../../src/client/preferences/preferences.generated.ts';
import { agentSession, askerOf } from './agent-session.ts';
import { questionOf } from './answer-words.ts';
import { epicPanel } from './panel-words.ts';
import { modelWords } from './timeline-agents.ts';
import { timeline, type TimelineInput } from './timeline.ts';

// The cases of `AgentSessionTests`, `EpicPanelTests` and `EpicAnswerTests` in `apple/Tests/CarrierCoreTests/Epics/`.

type State = { name: string; active?: ActiveEpic; done?: Snapshot['done'][number]; finished?: Snapshot['finished'][number]; sessions?: Run[]; reply?: EpicDetail };
const file = JSON.parse(readFileSync(new URL('../../../../../apple/Tests/Fixtures/timeline-epics.json', import.meta.url), 'utf8')) as { now: number; epics: State[] };
const times = { now: file.now, chosen };
const stateOf = (name: string) => structuredClone(file.epics.find((epic) => epic.name === name)!);
const rowOf = ({ active, done, finished }: Partial<State>): EpicRow => epicRows({ epics: active ? [active] : [], queue: [], done: done ? [done] : [], finished: finished ? [finished] : [] } as unknown as Snapshot)[0]!;

type Extra = { round?: number; slot?: string; status?: string; account?: string; outcome?: string; failure?: string; conversation?: string; setAside?: true };
const run = (executionId: string, stage: string, startedAt: number, { round, slot, status = 'finished', account = 'work', outcome, failure, conversation, setAside }: Extra = {}) => ({
  executionId, stage, startedAt, role: stage === 'review' ? 'reviewer' : 'author', reviewer: slot, round, agent: { harness: 'claude', model: 'm', provider: account }, status, finishedAt: status === 'running' ? null : startedAt + 10,
  resume: status === 'running' || conversation === undefined ? null : { harness: 'claude', sessionId: conversation, cwd: '/w' }, setAside, result: outcome ? { outcome, summary: 's' } : null, failure: failure ? { kind: failure, detail: '' } : null,
}) as unknown as Run;
const epic = (more: object = {}) => ({ repo: 'acme/web', issue: 1, title: 't', status: 'running', stage: 'fix', round: 2, maxReviews: 5, blockers: 0, stageSince: 0, lastActivityAt: 0, issueUrl: '', slices: null, executionId: null, labels: [], queuedAt: 0, startedAt: 0, ...more }) as unknown as ActiveEpic;
const inputOf = (history: Run[], more: Partial<TimelineInput> = {}): TimelineInput => ({ row: rowOf({ active: epic() }), history, times: { ...times, now: 1000 }, ...more });
const open = (id: string, history: Run[], more?: Partial<TimelineInput>) => agentSession(id, inputOf(history, more));
const ids = (id: string, history: Run[]) => open(id, history)?.runs.map((one) => one.id);

const history = [
  run('ship', 'ship', 0, { outcome: 'completed' }),
  run('r1', 'review', 20, { round: 1, slot: 'reviewer', outcome: 'changes_requested' }), run('s1', 'review', 20, { round: 1, slot: 'security', outcome: 'completed' }),
  run('fix1', 'fix', 40, { round: 1, outcome: 'completed' }),
  run('r2', 'review', 60, { round: 2, slot: 'reviewer', outcome: 'needs_human' }), run('r2b', 'review', 80, { round: 2, slot: 'reviewer', outcome: 'changes_requested' }),
  run('fix2', 'fix', 100, { round: 2, status: 'running' }),
];

test('the builder keeps one session with a cut for each review, and a reviewer has one for each', () => {
  const builder = open('fix1', history)!;
  expect([builder.title, builder.agent.isWorking]).toEqual(['Builder', true]);
  expect(builder.runs.map(({ id, cut }) => [id, cut])).toEqual([['ship', undefined], ['fix1', 'Review 1 · changes requested'], ['fix2', 'Review 2 · changes requested']]);
  expect(open('ship', history)).toEqual(builder);
  expect(open('r2', history)).toMatchObject({ title: 'Reviewer · review 2', runs: [{ id: 'r2', cut: undefined }, { id: 'r2b', cut: undefined }] });
  expect([ids('r1', history), ids('s1', history), ids('gone', history)]).toEqual([['r1'], ['s1'], undefined]);
  const restarted = [run('ship', 'ship', 0), run('old', 'review', 20, { round: 1 }), run('again', 'ship', 40), run('new', 'review', 60, { round: 1 })];
  expect([ids('new', restarted), ids('again', restarted)]).toEqual([['new'], ['ship', 'again']]);
});

test('a second attempt and another account are told apart', () => {
  const attempts = [run('a', 'ship', 0, { status: 'failed', failure: 'timeout' }), run('b', 'ship', 20), run('c', 'fix', 40, { round: 1, account: 'home' })];
  expect(open('a', attempts)).toMatchObject({ runs: [{ id: 'a', failure: 'timeout' }], agent: { attempt: undefined } });
  expect(open('b', attempts)).toMatchObject({ runs: [{ id: 'b' }], agent: { attempt: '2nd attempt' } });
  expect(open('c', attempts)).toMatchObject({ runs: [{ id: 'c' }], agent: { attempt: undefined } });
});

const [ship, review] = [['ship', {}], ['review', { round: 1 }]] as const;
test.each([
  ['an interrupted one goes on', ship, { status: 'interrupted', conversation: 'one' }, { status: 'running' }, true],
  ['the same conversation', ship, { status: 'interrupted', conversation: 'one' }, { conversation: 'one' }, true],
  ['a failed review is retried in it', review, { status: 'failed', failure: 'api_error', conversation: 'one' }, { status: 'running' }, true],
  ['the conversation was lost', ship, { status: 'failed', failure: 'session_lost', conversation: 'one' }, { status: 'running' }, false],
  ['another conversation', ship, { status: 'failed', failure: 'session_lost', conversation: 'one' }, { conversation: 'two' }, false],
  ['a review set aside', review, { outcome: 'completed', conversation: 'one', setAside: true }, { status: 'running' }, false],
  ['a review launched again', review, { outcome: 'changes_requested', conversation: 'one' }, { status: 'running' }, false],
  ['a review cut and begun again', review, { status: 'interrupted', conversation: 'one' }, { conversation: 'two' }, false],
  ['a review that timed out', review, { status: 'timed_out', failure: 'timeout', conversation: 'one' }, { status: 'running' }, false],
] as [string, readonly [string, Extra], Extra, Extra, boolean][])('%s', (_, [stage, both], first, second, goesOn) => {
  expect(ids('b', [run('a', stage, 0, { ...both, ...first }), run('b', stage, 20, { ...both, ...second })])).toEqual(goesOn ? ['a', 'b'] : ['b']);
});

test('the fix that follows a review shows what it left once', () => {
  const runs = [run('ship', 'ship', 0), run('r1', 'review', 20, { round: 1, outcome: 'changes_requested' }), run('fix', 'fix', 40, { round: 1, status: 'interrupted', conversation: 'one' }), run('again', 'fix', 60, { round: 1, conversation: 'one' })];
  expect(open('fix', runs)!.runs.map(({ answers }) => answers)).toEqual([false, true, false]);
  const restarted = [...runs.slice(0, 3), run('ship2', 'ship', 80), run('new', 'review', 100, { round: 1 }), run('fix2', 'fix', 120, { round: 1 })];
  expect(open('fix2', restarted)!.runs.filter(({ answers }) => answers).map(({ id }) => id)).toEqual(['fix2']);
});

test('Fleet stopping cuts the run it was in, and no other', () => {
  expect(open('ship', history, { isOff: true })).toMatchObject({ isCut: true, agent: { isWorking: false } });
  expect(open('a', [run('a', 'ship', 0, { status: 'interrupted' })], { isOff: true })!.isCut).toBe(true);
  expect(open('r1', history, { isOff: true })!.isCut).toBe(false);
});

test('the cut says what the review left', () => {
  const cuts = (name: string, id: string) => {
    const state = stateOf(name);
    return agentSession(id, { row: rowOf(state), history: state.sessions!.toReversed(), detail: state.reply, times })!.runs.map(({ cut }) => cut);
  };
  expect(cuts('fix', 't4')).toEqual([undefined, 'Review 1 · 2 changes']);
  expect(cuts('obs', 't30')).toEqual([undefined, 'Review 1 · 2 changes', 'Review 2 · approved, 2 suggestions']);
});

test('only the session of the agent that asks has the box, and a disagreement none', () => {
  const runs = [run('ship', 'ship', 0, { outcome: 'completed' }), run('r1', 'review', 20, { round: 1, slot: 'reviewer', outcome: 'needs_human' })];
  const asker = (id: string, needsHumanKind: string) => {
    const stopped = epic({ status: 'needs_human', stage: 'review', round: 1, needsHumanKind });
    const input = inputOf(runs, { row: rowOf({ active: stopped }) });
    return askerOf(agentSession(id, input)!, stopped, timeline(input))?.id;
  };
  expect([asker('r1', 'agent_needs_human'), asker('ship', 'agent_needs_human'), asker('r1', 'review_limit')]).toEqual(['r1', undefined, undefined]);
});

const asking = (more: object = {}) => epic({ status: 'needs_human', stage: 'ship', round: null, needsHumanKind: 'agent_needs_human', needsHumanReason: 'Which column?', ...more });

test('the question is the title with short options, and the words under it otherwise', () => {
  const needsHumanOptions = [{ title: 'A' }, { title: 'B' }];
  expect(questionOf(asking({ needsHumanOptions }))).toMatchObject({ title: 'Which column?', words: undefined, subtitle: 'The builder asks · choose one or write' });
  expect(questionOf(asking({ stage: 'review' }))).toMatchObject({ title: 'The reviewer needs your answer', words: 'Which column?', subtitle: 'It stopped during the review' });
  expect(questionOf(asking({ needsHumanOptions, needsHumanReason: 'x'.repeat(121) }))!.title).toBe('The builder needs your answer');
  for (const needsHumanKind of ['review_limit', 'lead_limit', 'usage_limit', 'timeout', 'auth', 'brand_new']) expect(questionOf(asking({ needsHumanKind })), needsHumanKind).toBeUndefined();
  expect(questionOf(asking({ status: 'running' }))).toBeUndefined();
});

test('a triage that left it to a person shows what it said', () => {
  const triage = { ...run('e1', 'triage', 1, { outcome: 'completed' }), result: { outcome: 'completed', summary: 'A product decision is missing' } } as Run;
  const left = asking({ needsHumanKind: 'triage_human', preparing: 'triage' });
  expect([questionOf(left, [triage])!.words, questionOf(left)!.words]).toEqual(['A product decision is missing', 'Triage left a decision for you.']);
});

const disputed = (more: object = {}, { slot = 'reviewer', name, blockers = ['Drop the column'], summary = 'Clients read it.' as string | null, count = 5 as number | undefined }: { slot?: string; name?: string; blockers?: string[]; summary?: string | null; count?: number } = {}) =>
  asking({ needsHumanKind: 'review_limit', stage: 'review', round: 2, positions: { reviewer: { slot, name, blockers }, author: summary === null ? null : { summary }, more: count }, ...more });

test('each position of a disagreement says who defends it', () => {
  const question = questionOf(disputed())!;
  expect(question).toMatchObject({ isDisagreement: true, title: 'The reviewer and the builder do not agree', subtitle: 'Review limit reached · choose one or write', both: [] });
  expect(question.options).toEqual([
    { side: 'reviewer', title: 'Go with the reviewer', detail: 'Drop the column' },
    { side: 'author', title: 'Go with the builder', detail: 'Clients read it.' },
    { side: 'more', title: 'Let them go on for 5 more reviews', detail: 'Without your decision' },
  ]);
  const lead = questionOf(disputed({ needsHumanKind: 'lead_limit' }, { slot: 'lead', blockers: ['a', 'b'], summary: null }))!;
  expect([lead.title, lead.options[0]!.title, lead.options[0]!.detail, lead.options[1]!.detail]).toEqual(['The lead reviewer and the builder do not agree', 'Go with the lead reviewer', '• a\n• b', 'The builder left no summary.']);
  expect(questionOf(disputed({}, { slot: 'security', name: 'Security' }))!.options[0]!.title).toBe('Go with Security');
  expect(questionOf(disputed({ positions: { reviewer: { slot: 'reviewer', blockers: ['a'] } } }))!.options[2]!.title).toBe('Let them go on with more reviews');
  expect(questionOf(disputed({}, { blockers: [] }))).toBeUndefined();
});

test('both sides are marked from whoever built and whoever reviewed', () => {
  const by = (harness: string, one: Run) => ({ ...one, agent: { ...one.agent, harness } }) as Run;
  const runs = [by('claude', run('s', 'ship', 1)), by('codex', run('r', 'review', 2)), by('agy', run('x', 'review', 3, { slot: 'security' }))];
  expect(questionOf(disputed(), runs)!.both).toEqual(['claude', 'codex']);
  expect(questionOf(disputed({}, { slot: 'security' }), runs)!.both).toEqual(['claude', 'agy']);
  expect(questionOf(disputed({ needsHumanKind: 'lead_limit' }, { slot: 'lead' }), runs)!.both).toEqual(['claude']);
});

const panel = (name: string, change: (state: State) => void = () => {}, isOff = false) => {
  const state = stateOf(name);
  change(state);
  return epicPanel(rowOf(state), state.reply, times, isOff);
};

test('the panel says what fails on the pull request and what was left unresolved', () => {
  const { state, line, pullRequest, comments, readAt } = panel('fix');
  expect([state, line]).toEqual(['draft', undefined]);
  expect(pullRequest).toMatchObject([
    { mark: 'bad', title: '3 checks fail', detail: 'Tests on Linux, Bundle (arm64) and 1 more', url: 'https://github.com/acme/web/pull/2260/checks' }, { mark: 'bad', title: 'Has conflicts' },
    { title: 'Changed files', url: 'https://github.com/acme/web/pull/2260/files' },
  ]);
  expect(comments.map(({ title, detail }) => [title, detail])).toEqual([['CSV dates carry no time zone', 'src/export.ts:42 · acme-reviewer (bot)'], ['Rename this', 'src/old.ts · acme-reviewer (bot)']]);
  expect(readAt).toMatch(/^Read from GitHub · /);
});

test('each state of the checks and of the conflicts has its row', () => {
  const rows = (checks: object | null, mergeState = 'CLEAN', state = 'open') => panel('fix', ({ reply }) => void Object.assign(reply!.pr!, { checks, mergeState, state })).pullRequest;
  expect(rows({ passing: 1, failing: 0, pending: 0 }).map(({ title }) => title)).toEqual(['1 check passes', 'No conflicts', 'Changed files']);
  expect(rows({ passing: 1, failing: 0, pending: 2 }, 'UNKNOWN').map(({ mark }) => mark)).toEqual(['running', 'waiting', undefined]);
  expect(rows(null)[0]).toEqual({ mark: 'waiting', title: 'No checks' });
  expect(rows(null, 'CLEAN', 'merged').map(({ title }) => title)).toEqual(['No checks', 'Changed files']);
});

test('before the pull request the panel says when it opens and which slices are under way', () => {
  const { state, line, slices, pullRequest } = panel('con');
  expect([state, line, pullRequest]).toEqual(['not yet', `Opens when the ${slices!.total} slices are done.`, []]);
  expect(slices!.rows.length).toBeGreaterThan(0);
  expect(slices!.rows.every(({ mark, url }) => mark === 'running' && url!.startsWith('https://github.com/acme/'))).toBe(true);
  expect(panel('con', undefined, true).slices!.rows.every(({ mark, detail }) => mark === 'waiting' && detail!.includes('·') === false)).toBe(true);
  expect(panel('single').slices).toBeUndefined();
});

test('one not read yet and one that is over say only what is known', () => {
  const unread = panel('fix', ({ reply }) => void (reply!.pr = null));
  expect([unread.state, unread.line]).toEqual([undefined, 'Not read from GitHub yet.']);
  expect(panel('merged')).toMatchObject({ state: 'merged' });
  expect(panel('merged').pullRequest.some(({ title }) => title === 'No conflicts')).toBe(false);
  expect(panel('cancelled', (state) => {
    delete state.reply;
    state.finished!.prNumber = null;
  })).toMatchObject({ line: 'It has no pull request.', readAt: undefined });
  const older = panel('fix', ({ reply }) => {
    Object.assign(reply!.pr!, { failing: undefined, files: undefined, state: undefined });
    Object.assign(reply!, { threads: undefined });
  });
  expect([older.pullRequest.map(({ title }) => title), older.pullRequest[0]!.detail, older.comments]).toEqual([['3 checks fail', 'Has conflicts'], undefined, []]);
});

test('a model is said by its name', () => {
  expect(['claude-opus-5', 'gpt-6'].map(modelWords)).toMatchInlineSnapshot(`
    [
      "opus 5",
      "gpt-6",
    ]
  `);
});
