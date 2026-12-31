import { existsSync, mkdirSync, mkdtempSync, readdirSync, readFileSync, rmSync, symlinkSync, truncateSync, writeFileSync } from 'node:fs';
import { tmpdir } from 'node:os';
import { join } from 'node:path';
import { afterEach, beforeEach, expect, test, vi } from 'vitest';
import type { EffectiveRepoConfig, ExtraReviewer } from '../config/resolve.ts';
import { resolveReviewSkills, resolveSkills, savedSkills, solveSkills } from '../config/skills.ts';
import { openDatabase, type Db } from '../storage/db.ts';
import { eq } from 'drizzle-orm';
import { epics } from '../storage/schema.ts';
import type { QuotaSnapshot } from '../usage/types.ts';
import { createEngine, type EngineSettings } from './engine.ts';
import { DismissRefused } from './dismiss-refused.ts';
import { ReloadRefused } from './reload-refused.ts';
import type { RecoverRefused, RecoverRefusal } from './recover-refused.ts';
import type { ResumeRefused, ResumeRefusal } from './resume-refused.ts';
import { FakeAgentRunner, FakeWorkspaces, type Behavior } from '../execution/fake.ts';
import { BranchInProjectFolder } from '../execution/workspaces.ts';
import type { AgentFailure, AgentTask } from '../execution/agent-runner.ts';
import { epicOf } from '../control/epic.ts';
import { eventsOf as eventsReplyOf, lastEventOf } from '../control/events.ts';
import { startPanel } from '../terminal/dashboard/panel.ts';
import { buildSnapshot } from '../status/snapshot.ts';
import { epicEvents, executionEvents } from '../storage/events.ts';
import { executions } from '../storage/executions.ts';
import { callerResults } from '../storage/caller-results.ts';
import { answers, type Answer } from '../storage/answers.ts';
import { latestBlockers } from './blockers.ts';
import { buildPrompt } from '../prompts/build-prompt.ts';
import { FakeClock, FakeGitHub, FakeQuota } from './fake.ts';
import { AuthError, GitHubRejected, GitHubUnavailable, type EpicSlice, type PullRequestBlock, type ReviewThread } from './github.ts';
import { epicReviewThreads } from '../storage/epic-review-threads.ts';
import { epicSlices } from '../storage/epic-slices.ts';
import { enginePlacesOf } from '../config/places.ts';
import { defaultLabels } from './github.ts';
import { FakeSkills } from '../harnesses/fake-skills.ts';

const MIN = 60_000;
const agents = {
  author: { profile: 'a', option: 'o', harness: 'claude' as const, model: 'm' },
  reviewer: { profile: 'b', option: 'o', harness: 'codex' as const, model: 'm' },
};
const repos: EffectiveRepoConfig[] = ['AshuLab/a', 'AshuLab/b'].map((name) => ({ name, agents }));

let dir: string;
let dbs: Db[];
let github: FakeGitHub;
let clock: FakeClock;
let runner: FakeAgentRunner;
let fakeQuota: FakeQuota;
let workspaces: FakeWorkspaces;
let skills: FakeSkills;
let settings: EngineSettings; // what the engine reads: a test changes it the way a reload does
let watched: EffectiveRepoConfig[]; // the repos the engine reads, changed the same way
let declaredProfile: (name: string) => boolean; // whether the configuration declares a profile, changed the same way
beforeEach(() => {
  runner = new FakeAgentRunner();
  fakeQuota = new FakeQuota();
  workspaces = new FakeWorkspaces();
  skills = new FakeSkills();
  dir = mkdtempSync(join(tmpdir(), 'carrier-'));
  dbs = [];
  github = new FakeGitHub();
  github.triageLabel = () => settings.labels.triage;
  github.readyLabel = () => settings.labels.ready; // an entry of `ready` is listed while its issue carries the ready label the engine runs with
  workspaces.reviewerCommit = (repo, pr) => github.pulls[`${repo}#${pr}`]?.headSha ?? SHA; // a checkout is at the PR's head as GitHub has it when it is made
  clock = new FakeClock();
  declaredProfile = () => true;
});
afterEach(() => {
  for (const db of dbs) db.$client.close();
  rmSync(dir, { recursive: true, force: true });
});

// Slots default to 0 so the polling tests see the queue untouched.
function open() {
  const db = openDatabase(join(dir, 'carrier.db'));
  dbs.push(db);
  return db;
}
async function start(maxConcurrentEpics = 0, config = repos, maxExecutionHours: number | 'unlimited' = 4, maxExecutionRetries = 3, maxReviews = 5, autoResume = false) {
  const db = open();
  settings = { pollIntervalMs: 5 * MIN, labels: defaultLabels, maxConcurrentEpics, maxExecutionHours, maxExecutionRetries, maxReviews, maxLeadRounds: 3, autoResume, autoResumeMaxHours: 12 };
  watched = config;
  const engine = createEngine({ db, github, clock, hostId: 'host', repos: () => watched, settings: () => settings, profileDeclared: (name) => declaredProfile(name), runner, workspaces, quota: fakeQuota.read, places: enginePlacesOf(dir), pendingDir: join(dir, 'pending'), skills });
  await engine.start();
  return Object.assign(engine, { db });
}
const ids = (engine: { queue: () => { repo: string; issue: number }[] }) => engine.queue().map((e) => `${e.repo}#${e.issue}`);

test('every poll refreshes the slice progress by repo and issue; a failed listing skips the repo and keeps the last values', async () => {
  github.ready = { 'AshuLab/a': [{ issue: 1, title: '' }] };
  github.openEpics = { 'AshuLab/a': [{ issue: 1, slices: { done: 1, total: 3 } }, { issue: 2, slices: null }], 'AshuLab/b': [{ issue: 1, slices: { done: 0, total: 0 } }] };
  const engine = await start();
  expect(engine.slices('AshuLab/a', 1)).toBeNull(); // before the first read

  await clock.advance(5 * MIN);
  expect(engine.slices('AshuLab/a', 1)).toEqual({ done: 1, total: 3 });
  expect(engine.slices('AshuLab/a', 2)).toBeNull();
  expect(engine.slices('AshuLab/b', 1)).toEqual({ done: 0, total: 0 });

  github.openEpics['AshuLab/a'] = [{ issue: 1, slices: { done: 2, total: 3 } }];
  await clock.advance(5 * MIN);
  expect(engine.slices('AshuLab/a', 1)).toEqual({ done: 2, total: 3 });

  github.openEpicsUnavailable = new GitHubUnavailable('network', 'down');
  github.openEpics['AshuLab/a'] = [{ issue: 1, slices: { done: 3, total: 3 } }];
  github.ready = { 'AshuLab/a': [{ issue: 1, title: '' }, { issue: 5, title: '' }] };
  await clock.advance(5 * MIN);
  expect(engine.slices('AshuLab/a', 1)).toEqual({ done: 2, total: 3 }); // the stale value stays
  expect(engine.error).toBeNull();
  expect(engine.lastCheck('AshuLab/a')).toMatchObject({ ok: false });
  expect(ids(engine)).toEqual(['AshuLab/a#1']); // the repo is skipped for the cycle: nothing new is queued from it

  github.openEpicsUnavailable = null;
  await clock.advance(5 * MIN);
  expect(engine.slices('AshuLab/a', 1)).toEqual({ done: 3, total: 3 });
  expect(ids(engine)).toEqual(['AshuLab/a#1', 'AshuLab/a#5']);
});

test('GitHubUnavailable keeps queue and state, exposes the error and backs off to max(interval, retryAfter)', async () => {
  github.ready = { 'AshuLab/a': [{ issue: 1, title: '' }], 'AshuLab/b': [] };
  const engine = await start();
  await clock.advance(5 * MIN);
  expect(ids(engine)).toEqual(['AshuLab/a#1']);

  github.ready = { 'AshuLab/a': [], 'AshuLab/b': [{ issue: 2, title: '' }] };
  github.unavailable = new GitHubUnavailable('server_error', 'HTTP 503', 12 * MIN);
  const calls = github.calls;
  await clock.advance(5 * MIN);
  expect(engine.error).toBeNull(); // every repo was skipped with its reason: the poll itself did not fail
  expect(engine.lastCheck('AshuLab/b')).toEqual({ at: 10 * MIN, ok: false, error: github.unavailable.message });
  expect(ids(engine)).toEqual(['AshuLab/a#1']);
  expect(engine.queue()[0]?.status).toBe('queued');

  await clock.advance(12 * MIN - 1);
  expect(github.calls).toBe(calls + 2); // each cycle reads both repos, and both fail
  github.unavailable = new GitHubUnavailable('network', 'down'); // no retryAfter: falls back to the interval
  await clock.advance(1);
  expect(github.calls).toBe(calls + 4);

  await clock.advance(5 * MIN);
  expect(github.calls).toBe(calls + 6);

  github.unavailable = null;
  await clock.advance(5 * MIN);
  expect(engine.error).toBeNull();
  expect(ids(engine)).toEqual(['AshuLab/a#1', 'AshuLab/b#2']);
});

const unavailable = (kind: 'server_error' | 'network' | 'timeout' | 'rate_limited', retryAfterMs?: number) => new GitHubUnavailable(kind, kind === 'server_error' ? 'HTTP 502' : 'down', retryAfterMs);
const failingRepo = (repo: string, failure: GitHubUnavailable) => {
  const listed = github.listOpenEpics.bind(github);
  github.listOpenEpics = async (name, label) => {
    if (name === repo) throw failure;
    return listed(name, label);
  };
};

test('the longest wait GitHub asked for among the repos that failed is the wait before the next cycle', async () => {
  failingRepo('AshuLab/a', unavailable('server_error', 7 * MIN));
  const listed = github.listOpenEpics.bind(github);
  github.listOpenEpics = async (repo, label) => {
    if (repo === 'AshuLab/b') throw unavailable('server_error', 12 * MIN);
    return listed(repo, label);
  };
  const engine = await start();
  await clock.advance(5 * MIN);
  expect(engine.nextPollAt).toBe(5 * MIN + 12 * MIN);
});

// A rate limit is the account's: whichever read gets it, the poll ends, the repos after it are not read and Carrier waits what GitHub asked for.
test.each([
  ['the progress read', () => { github.openEpicsUnavailable = unavailable('rate_limited', 9 * MIN); }],
  ['the slices read', () => { github.slicesUnavailable = unavailable('rate_limited', 9 * MIN); }],
  ['the pull request read', () => { github.pullRequestUnavailable = unavailable('rate_limited', 9 * MIN); }],
])('a rate limit in %s ends the poll and makes the engine wait what GitHub asked for', async (_name, limit) => {
  seedEpic(open(), 1, { status: 'ready_for_test', prNumber: 50 });
  github.ready = { 'AshuLab/b': ready(2) };
  const engine = await start();
  limit();
  await clock.advance(5 * MIN);
  expect(engine.error).toBeInstanceOf(GitHubUnavailable);
  expect((engine.error as GitHubUnavailable).kind).toBe('rate_limited');
  expect(engine.nextPollAt).toBe(5 * MIN + 9 * MIN);
  expect(engine.queue().map((e) => e.repo)).toEqual([]); // nothing queued: the second repo was not read
  expect(engine.lastCheck('AshuLab/b')).toMatchObject({ ok: false });
});

test('each repo keeps its last check: when, whether it worked and why not, from a failure to its recovery', async () => {
  const engine = await start();
  expect(engine.lastCheck('AshuLab/a')).toBeUndefined();

  await clock.advance(5 * MIN);
  expect(engine.lastCheck('AshuLab/a')).toEqual({ at: 5 * MIN, ok: true, error: null });
  expect(engine.lastCheck('AshuLab/b')).toEqual({ at: 5 * MIN, ok: true, error: null });

  // b fails: a was read in that cycle, b was not.
  github.listOpenEpics = async (repo, label) => {
    if (repo === 'AshuLab/b') throw new GitHubUnavailable('server_error', 'HTTP 502');
    return [];
  };
  await clock.advance(5 * MIN);
  expect(engine.lastCheck('AshuLab/a')).toEqual({ at: 10 * MIN, ok: true, error: null });
  expect(engine.lastCheck('AshuLab/b')).toEqual({ at: 10 * MIN, ok: false, error: 'GitHub unavailable (server_error: HTTP 502)' });

  github.listOpenEpics = FakeGitHub.prototype.listOpenEpics.bind(github);
  await clock.advance(5 * MIN);
  expect(engine.lastCheck('AshuLab/b')).toEqual({ at: 15 * MIN, ok: true, error: null });

  // A rejected profile fails every repo, naming the profile and nothing else.
  github.authError = new AuthError('orchestrator');
  await clock.advance(5 * MIN);
  expect(engine.lastCheck('AshuLab/a')).toEqual({ at: 20 * MIN, ok: false, error: 'authentication error for profile orchestrator' });
});

const ready = (...issues: number[]) => issues.map((issue) => ({ issue, title: '' }));
const rows = (db: Db) => db.select().from(epics).all();
const byStatus = (db: Db, status: string) => rows(db).filter((e) => e.status === status).map((e) => e.issue);
const labelsOf = (issue: number, repo = 'AshuLab/a') => github.issue(repo, issue).labels;

test('an epic is queued by solve:ready, and one with the label of before Solve 0.35.0 is not', async () => {
  github.openEpics = { 'AshuLab/a': [{ issue: 1, slices: null }, { issue: 2, slices: null }] };
  github.issues = { 'AshuLab/a#1': { state: 'open', labels: ['solve:epic', 'solve:ready'] }, 'AshuLab/a#2': { state: 'open', labels: ['solve:epic', 'solve:epic:ready'] } };
  const engine = await start(1);
  await clock.advance(5 * MIN);
  expect(rows(engine.db).map(({ issue }) => issue)).toEqual([1]);
});

test('GitHubUnavailable on the label change keeps the epic reserved and the next cycle reconciles it once', async () => {
  github.ready = { 'AshuLab/a': ready(4) };
  github.setLabelsUnavailable = new GitHubUnavailable('network', 'down');
  const engine = await start(1);
  await clock.advance(5 * MIN);
  expect(rows(engine.db)[0]).toMatchObject({ status: 'running', labelPending: true });
  expect(labelsOf(4)).toEqual(['solve:ready']);
  expect(engine.error).toBe(github.setLabelsUnavailable);

  github.setLabelsUnavailable = null;
  await clock.advance(5 * MIN);
  expect(rows(engine.db)[0]).toMatchObject({ status: 'running', labelPending: false });
  expect(labelsOf(4)).toEqual(['carrier:status:running']);
  await clock.advance(5 * MIN);
  expect(labelsOf(4)).toEqual(['carrier:status:running']);
});

test('a closed issue is cancelled, a lost ready too, and the slot goes to the next epic', async () => {
  github.ready = { 'AshuLab/a': ready(1, 2, 3) };
  github.issue('AshuLab/a', 1).state = 'closed';
  const list = github.listOpenEpics.bind(github);
  github.listOpenEpics = async (repo, label) => {
    const listed = await list(repo, label);
    github.issue('AshuLab/a', 2).labels = []; // the label goes after the listing, before the slot is reserved
    return listed;
  };
  const engine = await start(1);
  await clock.advance(5 * MIN);
  expect(rows(engine.db).map((e) => [e.issue, e.status, e.cancelReason])).toEqual([
    [1, 'cancelled', 'closed before it started'],
    [2, 'cancelled', 'ready label removed'],
    [3, 'running', null],
  ]);
});

test('an issue that cannot be checked goes back to the queue in its place', async () => {
  github.ready = { 'AshuLab/a': ready(1, 2) };
  const engine = await start(1);
  github.getIssue = async () => {
    throw new GitHubUnavailable('network', 'down');
  };
  await clock.advance(5 * MIN);
  expect(ids(engine)).toEqual(['AshuLab/a#1', 'AshuLab/a#2']);
  expect(rows(engine.db)[0]).toMatchObject({ startedAt: null, config: null });
});

test.each([
  ['ready removed', 'ready_removed', 'ready label removed'],
  ['issue closed', 'issue_closed', 'closed before it started'],
] as const)('an epic cancelled before it started (%s) goes back to the queue when ready comes back, with nothing of the cancel left', async (_, kind, reason) => {
  github.ready = { 'AshuLab/a': ready(1, 2) };
  const list = github.listOpenEpics.bind(github);
  github.listOpenEpics = async (repo, label) => {
    const listed = await list(repo, label);
    if (kind === 'ready_removed') github.issue('AshuLab/a', 2).labels = [];
    else github.issue('AshuLab/a', 2).state = 'closed'; // the issue closes after the listing, before the slot is reserved
    return listed;
  };
  runner.behavior = () => ({ exit: 'hang' });
  const engine = await start(2);
  await clock.advance(5 * MIN);
  expect(rows(engine.db)[1]).toMatchObject({ status: 'cancelled', cancelKind: kind, cancelReason: reason });
  expect(rows(engine.db)[1]?.cleanedAt).not.toBeNull();

  github.listOpenEpics = list;
  github.issue('AshuLab/a', 2).labels = [defaultLabels.ready];
  github.issue('AshuLab/a', 2).state = 'open';
  settings.maxConcurrentEpics = 1; // the first epic holds the only slot: the requeued one waits
  await clock.advance(5 * MIN);
  expect(rows(engine.db)[1]).toMatchObject({ status: 'queued', queuedAt: 10 * MIN, cancelKind: null, cancelReason: null, cleanedAt: null, finishedAt: null, resumeAt: null });
  expect(eventsOf(engine.db).filter((e) => e.type === 'requeued')).toMatchObject([{ epicId: 2, at: 10 * MIN, data: { kind, reason } }]);
});

test.each([
  ['it already had an execution', { cancelKind: 'ready_removed' as const }, true],
])('an epic stays cancelled when ready comes back if %s', async (_, extra, ran) => {
  const db = open();
  seedEpic(db, 1, { status: 'cancelled', cancelReason: 'why', finishedAt: MIN, cleanedAt: MIN, stage: null, ...extra });
  if (ran) seedExecution(db, 'x1', 1, { status: 'finished' });
  db.$client.close();
  dbs.pop();
  github.ready = { 'AshuLab/a': ready(1) };
  const engine = await start(1);
  await clock.advance(5 * MIN);
  expect(rows(engine.db)[0]).toMatchObject({ status: 'cancelled', cancelReason: 'why', finishedAt: MIN, cleanedAt: MIN });
  expect(eventsOf(engine.db)).toEqual([]);
});

test('the open epics are listed by the epic label the config names', async () => {
  github.openEpics = { 'AshuLab/a': [{ issue: 1, slices: null }] };
  await start();
  settings.labels = { ...defaultLabels, epic: 'carrier:epic' };
  await clock.advance(5 * MIN);
  expect(github.openEpicsAsked.length).toBeGreaterThan(0);
  expect(new Set(github.openEpicsAsked)).toEqual(new Set(['carrier:epic', 'carrier:triage'])); // the epics, and the issues labelled for triage
});

test('labels: when creating them fails with GitHubUnavailable the epic keeps labelPending and is not launched; the next poll with GitHub back creates them and launches', async () => {
  github.ready = { 'AshuLab/a': [{ issue: 1, title: '' }] };
  const createLabel = github.createLabel.bind(github);
  github.createLabel = async () => {
    throw new GitHubUnavailable('network', 'down');
  };
  const engine = await start(1);
  await clock.advance(5 * MIN);
  expect(rows(engine.db)[0]).toMatchObject({ status: 'running', labelPending: true });
  expect(runner.tasks).toHaveLength(0);
  expect(github.repoLabels['AshuLab/a'] ?? []).toEqual([]);

  github.createLabel = createLabel;
  await clock.advance(5 * MIN);
  await vi.waitFor(() => expect(runner.tasks).toHaveLength(1));
  expect(github.repoLabels['AshuLab/a']).toEqual(['carrier:status:running', 'carrier:status:ready-for-test', 'carrier:status:needs-human', 'carrier:triage']);
  expect(rows(engine.db)[0]).toMatchObject({ labelPending: false });
});

// --- ship stage ---

const SHA = 'a'.repeat(40);
const result = (task: AgentTask, extra: object): Behavior['write'] => ({
  executionId: task.executionId, repo: task.repo, epic: task.epic, stage: task.stage, summary: 'done', ...extra,
});
const completed = (task: AgentTask, pr = { number: 50, headSha: SHA }) =>
  result(task, { outcome: 'completed', pr, verification: { ci: 'absent', evidence: 'no CI' } });
const pull = (number: number, extra: Partial<{ state: 'open' | 'closed' | 'merged'; body: string; headSha: string; headRef: string }> = {}, issue = 1, repo = 'AshuLab/a') => {
  github.pulls[`${repo}#${number}`] = { state: 'open', body: `Final PR\n\nCloses #${issue}`, headSha: SHA, ...extra };
};
const executionsOf = (db: Db) => db.select().from(executions).all();

test('an epic reserved before options existed, whose saved config has no option, runs with the harness, model and provider it saved', async () => {
  github.ready = { 'AshuLab/a': ready(1) };
  const legacy = { profile: 'p', harness: 'codex', model: 'x', provider: 'ollama' };
  const engine = await start(1, [{ name: 'AshuLab/a', agents: { author: legacy, reviewer: legacy } } as unknown as EffectiveRepoConfig]);
  await clock.advance(5 * MIN);
  expect(runner.tasks[0]).toMatchObject({ stage: 'ship', harness: 'codex', model: 'x', provider: 'ollama' });
  expect(executionsOf(engine.db)[0]).toMatchObject({ harness: 'codex', model: 'x', provider: 'ollama' });
});

test('unlimited means no timeout', async () => {
  github.ready = { 'AshuLab/a': ready(1) };
  await start(1, repos, 'unlimited');
  await clock.advance(5 * MIN);
  expect(runner.tasks[0]?.timeoutMs).toBeNull();
});

test('the whole output of an execution is saved per stream under its logs folder', async () => {
  github.ready = { 'AshuLab/a': ready(1) };
  runner.behavior = () => ({ output: [['stdout', 'one\n'], ['stderr', 'oops\n'], ['stdout', 'two\n']], exit: 'hang' });
  await start(1);
  await clock.advance(5 * MIN);
  const folder = join(dir, 'engine', 'logs', 'executions', runner.tasks[0]!.executionId);
  expect(readFileSync(join(folder, 'stdout.log'), 'utf8')).toBe('one\ntwo\n');
  expect(readFileSync(join(folder, 'stderr.log'), 'utf8')).toBe('oops\n');
});

test('the events a run reports are stored per chunk with the execution, the arrival time for those without their own', async () => {
  github.ready = { 'AshuLab/a': ready(1) };
  runner.behavior = () => ({
    events: [
      [{ at: 42, kind: 'say', text: 'hi' }, { kind: 'tool_start', callId: 'c', tool: 'Bash', arg: 'ls' }],
      [{ kind: 'tool_end', callId: 'c', tool: 'Bash', status: 'ok', output: ['a'] }],
    ],
    exit: 'hang',
  });
  const engine = await start(1);
  await clock.advance(5 * MIN);
  const stored = engine.db.select().from(executionEvents).all();
  expect(stored.map((e) => [e.executionId, e.at - clock.now() === 0 ? 'arrival' : e.at, e.kind])).toEqual([
    [runner.tasks[0]!.executionId, 42, 'say'],
    [runner.tasks[0]!.executionId, 'arrival', 'tool_start'],
    [runner.tasks[0]!.executionId, 'arrival', 'tool_end'],
  ]);
  expect(stored[2]!.payload).toEqual({ output: ['a'] });
});

test('the snapshot gives a running session its newest event as soon as the chunk that carried it is read', async () => {
  github.ready = { 'AshuLab/a': ready(1) };
  runner.behavior = () => ({ events: [[{ at: 42, kind: 'say', text: 'hi' }], [{ at: 43, kind: 'tool_start', callId: 'c', tool: 'Bash', arg: 'ls' }]], exit: 'hang' });
  const engine = await start(1);
  await clock.advance(5 * MIN);
  const snapshot = buildSnapshot(engine.db, {
    now: clock.now(), maxConcurrentEpics: 1, maxReviews: 5, finishedWindowDays: 15, startedAt: 0, repos: 1, nextCheckAt: null, problem: null, paused: false,
    slices: engine.slices, version: '0', pollIntervalMs: 1, labels: defaultLabels, lastEvent: (id) => lastEventOf(engine.db, id),
  });
  expect(snapshot.sessions).toMatchObject([{ executionId: runner.tasks[0]!.executionId, last: { kind: 'tool_start', text: 'Bash ls', at: 43 } }]);
});

test('with a label named for a kind of stop, the issue shows it beside needs-human, and only that kind', async () => {
  github.ready = { 'AshuLab/a': ready(1) };
  runner.behavior = (task) => ({ write: result(task, { outcome: 'needs_human', reason: 'a credential is missing' }) });
  const engine = await start(1);
  settings.labels = { ...defaultLabels, reasons: { agent_needs_human: 'carrier:asked', timeout: 'carrier:slow' } };
  await clock.advance(5 * MIN);
  await engine.idle();
  expect(rows(engine.db)[0]).toMatchObject({ status: 'needs_human', needsHumanKind: 'agent_needs_human' });
  expect([...labelsOf(1)].sort()).toEqual(['carrier:asked', 'carrier:status:needs-human']);
});

test.each([
  ['a missing PR', undefined, 'does not exist', 'epic.stop.pullRequestMissing', { pr: 50 }],
  ['a closed PR', { state: 'closed' as const }, 'is not open', 'epic.stop.pullRequestNotOpen', { pr: 50 }],
  ['a PR that does not reference the epic', { body: 'Closes #2' }, 'does not reference the epic', 'epic.stop.pullRequestNotLinked', { pr: 50, issue: 1 }],
  ['a PR with another head', { headSha: 'b'.repeat(40) }, 'head of PR #50', 'epic.stop.pullRequestHeadMismatch', { pr: 50, found: 'b'.repeat(40), reported: SHA }],
])('%s leaves only that epic in needs_human with the reason, and the slot goes to the next one', async (_, change, reason, code, params) => {
  github.ready = { 'AshuLab/a': ready(1, 2) };
  if (change) pull(50, change);
  pull(51, {}, 2);
  runner.behavior = (task) => (task.stage === 'ship' ? { write: completed(task, { number: task.epic === 1 ? 50 : 51, headSha: SHA }) } : { exit: 'stopped' });
  const engine = await start(1);
  await clock.advance(5 * MIN);
  await engine.idle();

  const [first, second] = rows(engine.db);
  expect(first).toMatchObject({ issue: 1, status: 'needs_human', needsHumanKind: 'pr_invalid', finishedAt: 5 * MIN, labelPending: false });
  expect(first?.needsHumanReason).toContain(reason);
  expect(first).toMatchObject({ needsHumanCode: code, needsHumanParams: params });
  expect(labelsOf(1)).toEqual(['carrier:status:needs-human']);
  // The second one started right away, with no new poll, and was not affected.
  expect(second).toMatchObject({ issue: 2, status: 'running', stage: 'review' });
  expect(labelsOf(2)).toEqual(['carrier:status:running']);
});

// --- failures: retries and timeout ---

const eventsOf = (db: Db) => db.select().from(epicEvents).all();
// What the engine records when it spends a retry or a recovery attempt on an epic.
const retriesOf = (db: Db) => eventsOf(db).filter((e) => e.type === 'execution_retried' || e.type === 'recovered');
const statuses = (db: Db) => executionsOf(db).map((e) => e.status);

test.each([
  ['the result is broken JSON', { sessionId: 's-1', write: '{nope' }],
])('%s: the stage runs again resuming the session, verifying the state first, after reading the PR without creating anything', async (_, first) => {
  github.ready = { 'AshuLab/a': ready(1) };
  pull(50, { state: 'open' });
  runner.behavior = (task) => (task.resumeSession ? { exit: 'hang' } : first);
  const engine = await start(1);
  await clock.advance(5 * MIN);
  await vi.waitFor(() => expect(runner.tasks).toHaveLength(2));

  expect(runner.tasks).toHaveLength(2);
  const [initial, again] = runner.tasks as [AgentTask, AgentTask];
  expect(initial.resumeSession).toBeUndefined();
  expect(initial.context.verifyStateFirst).toBeUndefined();
  expect(again).toMatchObject({ stage: 'ship', workspace: initial.workspace, resumeSession: 's-1', context: { verifyStateFirst: true } });
  expect(again.executionId).not.toBe(initial.executionId);
  expect(statuses(engine.db)).toEqual(['exit' in first ? 'failed' : 'invalid_result', 'running']);
  expect(eventsOf(engine.db)).toMatchObject([
    { epicId: 1, at: 5 * MIN, type: 'execution_retried', data: { stage: 'ship', failed: initial.executionId, attempt: 2, pr: { number: 50, state: 'open', headSha: SHA } } },
  ]);
  // Read only, and the epic did not move: same stage, no review round.
  expect(github.created).toHaveLength(4); // the owned labels and the trigger of triage, of the first label write, nothing from the retry
  expect(labelsOf(1)).toEqual(['carrier:status:running']);
  expect(rows(engine.db)[0]).toMatchObject({ status: 'running', stage: 'ship', round: null, prNumber: null });
});

// --- failures: the wait before the retry of an api_error ---

const apiError: AgentFailure = { kind: 'api_error', detail: 'HTTP 529: Overloaded', exitCode: 1, signal: null, hostFreeMemMb: null, hostLoad: null };
const startedAts = (db: Db) => executionsOf(db).map((e) => e.startedAt);

test('an api_error is retried after 30 seconds, 2 minutes and 10 minutes with the injected clock, and not before, whatever the polls say', async () => {
  github.ready = { 'AshuLab/a': ready(1) };
  runner.behavior = () => ({ sessionId: 's', exit: 'failed', failure: apiError });
  const engine = await start(1);
  await clock.advance(5 * MIN); // the poll takes the epic, and its first execution fails
  await vi.waitFor(() => expect(rows(engine.db)[0]).toMatchObject({ retryAt: 5 * MIN + 30_000 }));
  expect(runner.tasks).toHaveLength(1);

  await clock.advance(30_000 - 1);
  await flush();
  expect(runner.tasks).toHaveLength(1);
  await clock.advance(1);
  await vi.waitFor(() => expect(runner.tasks).toHaveLength(2));
  await vi.waitFor(() => expect(rows(engine.db)[0]).toMatchObject({ retryAt: 5 * MIN + 30_000 + 2 * MIN }));

  await clock.advance(2 * MIN - 1);
  await flush();
  expect(runner.tasks).toHaveLength(2);
  await clock.advance(1);
  await vi.waitFor(() => expect(runner.tasks).toHaveLength(3));
  const third = 5 * MIN + 30_000 + 2 * MIN;
  await vi.waitFor(() => expect(rows(engine.db)[0]).toMatchObject({ retryAt: third + 10 * MIN }));

  await clock.advance(10 * MIN - 1); // two polls fall inside the wait and start nothing
  await flush();
  expect(runner.tasks).toHaveLength(3);
  await clock.advance(1);
  await vi.waitFor(() => expect(runner.tasks).toHaveLength(4));
  await vi.waitFor(() => expect(rows(engine.db)[0]).toMatchObject({ status: 'needs_human', needsHumanKind: 'retries_exhausted', retryAt: null }));
  expect(startedAts(engine.db)).toEqual([5 * MIN, 5 * MIN + 30_000, third, third + 10 * MIN]);
});

test('an engine stopped while a retry waits stops at once, keeps the due time, and starts nothing afterwards', async () => {
  github.ready = { 'AshuLab/a': ready(1) };
  runner.behavior = () => ({ sessionId: 's', exit: 'failed', failure: apiError });
  const engine = await start(1);
  await clock.advance(5 * MIN);
  await vi.waitFor(() => expect(rows(engine.db)[0]).toMatchObject({ retryAt: 5 * MIN + 30_000 }));

  await engine.shutdown(); // resolves with the clock where it is: it waits for nothing
  expect(clock.now()).toBe(5 * MIN);
  await clock.advance(30 * MIN);
  expect(runner.tasks).toHaveLength(1);
  expect(rows(engine.db)[0]).toMatchObject({ status: 'running', retryAt: 5 * MIN + 30_000 });
});

test('a retry that came due while the engine was down starts at the first poll after it starts', async () => {
  github.ready = { 'AshuLab/a': ready(1) };
  runner.behavior = () => ({ sessionId: 's', exit: 'failed', failure: apiError });
  const first = await start(1);
  await clock.advance(5 * MIN);
  await vi.waitFor(() => expect(rows(first.db)[0]).toMatchObject({ retryAt: 5 * MIN + 30_000 }));
  await first.shutdown();
  dbs.pop()!.$client.close();

  await clock.advance(2 * 3_600_000); // the engine stays down well past the due time
  runner.behavior = (task) => (task.resumeSession ? { exit: 'hang' } : { exit: 'failed', failure: apiError });
  const second = await start(1);
  expect(runner.tasks).toHaveLength(1); // starting alone does not launch it
  expect(rows(second.db)[0]).toMatchObject({ status: 'running', retryAt: 5 * MIN + 30_000 });
  await clock.advance(5 * MIN); // the first poll
  await vi.waitFor(() => expect(runner.tasks).toHaveLength(2));
  expect(runner.tasks[1]).toMatchObject({ stage: 'ship', resumeSession: 's' });
  expect(rows(second.db)[0]).toMatchObject({ status: 'running', retryAt: null });
});

test('a resumed epic gets back the failover options that ran out in its previous attempt', async () => {
  github.ready = { 'AshuLab/a': ready(1) };
  runner.behavior = (task) => outOf('claude', 'spare')(task, { exit: 'hang' });
  const engine = await startFailover(['spare']);
  await vi.waitFor(() => expect(rows(engine.db)[0]).toMatchObject({ status: 'needs_human', needsHumanKind: 'usage_limit' }));
  expect(runner.tasks.map((t) => t.option)).toEqual(['claude', 'spare']);

  await clock.advance(MIN);
  runner.behavior = (task) => outOf('claude')(task, { exit: 'hang' }); // `spare` is back
  const resumed = engine.resumeEpic('AshuLab/a', 1, { author: 'claude' });
  await flush();
  await clock.advance(1000);
  await resumed;
  await vi.waitFor(() => expect(runner.tasks.map((t) => t.option)).toEqual(['claude', 'spare', 'claude', 'spare']));
  expect(rows(engine.db)[0]).toMatchObject({ status: 'running', needsHumanKind: null });
});

const killedBy: AgentFailure = { kind: 'killed', detail: 'SIGKILL', exitCode: null, signal: 'SIGKILL', hostFreeMemMb: 1234, hostLoad: 2.5 };

test('retries exhausted on a missing result says that no result file was written, with the kind', async () => {
  github.ready = { 'AshuLab/a': ready(1) };
  runner.behavior = () => ({ sessionId: 's' });
  const engine = await start(1, repos, 4, 0);
  await clock.advance(5 * MIN);
  await engine.idle();
  expect(rows(engine.db)[0]).toMatchObject({ status: 'needs_human', needsHumanKind: 'retries_exhausted', needsHumanReason: 'ran out of ship retries (1 attempts): the agent ended with an invalid result (invalid_result: no result file was written)' });
  expect(rows(engine.db)[0]).toMatchObject({ needsHumanCode: 'epic.stop.retriesExhausted', needsHumanParams: { stage: 'ship', attempts: 1, failure: 'the agent ended with an invalid result (invalid_result: no result file was written)', idle: 0 } });
});

test('retries exhausted on a process the idle watchdog killed names limits.idleMinutes', async () => {
  github.ready = { 'AshuLab/a': ready(1) };
  const idleKill = { kind: 'killed' as const, detail: 'no output for 2700 seconds', exitCode: null, signal: 'SIGTERM', hostFreeMemMb: 1, hostLoad: 1 };
  runner.behavior = () => ({ sessionId: 's', exit: 'failed', failure: idleKill });
  const engine = await start(1, repos, 4, 0);
  await clock.advance(5 * MIN);
  await engine.idle();
  expect(rows(engine.db)[0]?.needsHumanReason).toBe('ran out of ship retries (1 attempts): the agent process ended with an error (killed: no output for 2700 seconds) · limits.idleMinutes ended it: raise it or remove it');
  expect(rows(engine.db)[0]).toMatchObject({ needsHumanCode: 'epic.stop.retriesExhausted', needsHumanParams: { stage: 'ship', attempts: 1, failure: 'the agent process ended with an error (killed: no output for 2700 seconds)', idle: 1 } });
});

const outOfCredits: AgentFailure = { kind: 'usage_limit', detail: "You've hit your session limit · resets 12:40pm", exitCode: 1, signal: null, hostFreeMemMb: null, hostLoad: null };

test('an unexpected error while settling one epic stops only that epic with engine_error and a redacted reason, and the other keeps running', async () => {
  github.ready = { 'AshuLab/a': ready(1, 2) };
  pull(50);
  runner.behavior = (task) => (task.epic === 1 ? { write: completed(task) } : { exit: 'hang' });
  const getPullRequest = github.getPullRequest.bind(github);
  github.getPullRequest = async () => {
    throw new Error('exploded with token ghp_abcdefghijklmnopqrstuvwxyz0123456789\nsecond line');
  };
  const engine = await start(2);
  await clock.advance(5 * MIN);
  await vi.waitFor(() => expect(rows(engine.db)[0]).toMatchObject({ status: 'needs_human', needsHumanKind: 'engine_error' }));

  const [stopped, other] = rows(engine.db);
  expect(stopped?.needsHumanReason).toMatch(/^exploded with token \S+ second line$/);
  expect(stopped).toMatchObject({ needsHumanCode: 'epic.stop.engineError', needsHumanParams: { detail: stopped?.needsHumanReason } });
  expect(stopped?.needsHumanReason).not.toContain('ghp_abcdefghijklmnopqrstuvwxyz0123456789');
  expect(other).toMatchObject({ issue: 2, status: 'running' });
  expect(labelsOf(1)).toEqual(['carrier:status:needs-human']);
  github.getPullRequest = getPullRequest;
});

test('an error that leaves a launched execution running ends it as failed and does not leave the epic running', async () => {
  github.ready = { 'AshuLab/a': ready(1, 2) };
  let launches = 0;
  const run = runner.run.bind(runner);
  runner.run = (task) => {
    if (task.epic === 1 && ++launches === 2) throw new Error('could not spawn the retry');
    return run(task);
  };
  runner.behavior = (task) => (task.epic === 1 ? { exit: 'failed' } : { exit: 'hang' });
  const engine = await start(2);
  await clock.advance(5 * MIN);
  await vi.waitFor(() => expect(rows(engine.db)[0]).toMatchObject({ status: 'needs_human', needsHumanKind: 'engine_error', needsHumanReason: 'could not spawn the retry' }));

  expect(executionsOf(engine.db).filter((e) => e.epicId === 1).map((e) => e.status)).toEqual(['failed', 'failed']);
  expect(rows(engine.db)[1]).toMatchObject({ issue: 2, status: 'running' });
});

// Two epics whose finished executions wait for the poll: GitHub was down when their results arrived.
async function startWithResultsPending() {
  github.ready = { 'AshuLab/a': ready(1, 2) };
  pull(50);
  pull(51, {}, 2);
  runner.behavior = (task) => (task.stage === 'ship' ? { write: completed(task, { number: 50 + task.epic - 1, headSha: SHA }) } : { exit: 'hang' });
  const engine = await start(2);
  const getPullRequest = github.getPullRequest.bind(github);
  github.getPullRequest = async () => {
    throw new GitHubUnavailable('network', 'down');
  };
  await clock.advance(5 * MIN);
  await engine.idle();
  expect(executionsOf(engine.db).map((e) => e.status)).toEqual(['finished', 'finished']);
  return { engine, getPullRequest };
}

test('an error settling the first of two pending results stops that epic with engine_error, the second is settled and launched, and the poll finishes', async () => {
  const { engine, getPullRequest } = await startWithResultsPending();
  github.getPullRequest = async (repo, number) => {
    if (number === 50) throw new Error('could not read the pull request');
    return getPullRequest(repo, number);
  };
  await clock.advance(5 * MIN);

  expect(rows(engine.db)[0]).toMatchObject({ status: 'needs_human', needsHumanKind: 'engine_error', needsHumanReason: 'could not read the pull request' });
  expect(rows(engine.db)[1]).toMatchObject({ issue: 2, status: 'running', stage: 'review', round: 1 });
  expect(runner.tasks.filter((t) => t.epic === 2).map((t) => t.stage)).toEqual(['ship', 'review']);
  expect(engine.nextPollAt).toBe(15 * MIN);
});

test('an error retrying the first of two epics with a retry pending stops that epic with engine_error, the second is retried, and the poll finishes', async () => {
  github.ready = { 'AshuLab/a': ready(1, 2) };
  const launched = new Set<number>();
  runner.behavior = (task) => (launched.has(task.epic) ? { exit: 'hang' } : (launched.add(task.epic), { exit: 'failed' })); // each epic's first run fails, its retry hangs
  const engine = await start(2);
  const findPullRequest = github.findPullRequest.bind(github);
  github.findPullRequest = async () => {
    throw new GitHubUnavailable('network', 'down');
  };
  await clock.advance(5 * MIN);
  await engine.idle();
  expect(runner.tasks).toHaveLength(2); // nothing was retried: GitHub was down

  github.findPullRequest = async (repo, issue) => {
    if (issue === 1) throw new Error('could not look for the pull request');
    return findPullRequest(repo, issue);
  };
  await clock.advance(5 * MIN);

  expect(rows(engine.db)[0]).toMatchObject({ status: 'needs_human', needsHumanKind: 'engine_error', needsHumanReason: 'could not look for the pull request' });
  expect(rows(engine.db)[1]).toMatchObject({ issue: 2, status: 'running' });
  expect(runner.tasks.filter((t) => t.epic === 2)).toHaveLength(2);
  expect(engine.nextPollAt).toBe(15 * MIN);
});

test('an error about the whole engine while settling stops the poll with its message and parks no epic', async () => {
  const { engine } = await startWithResultsPending();
  const fail = Object.assign(new Error('attempt to write a readonly database'), { code: 'SQLITE_READONLY' });
  github.getPullRequest = async () => {
    throw fail;
  };
  const logged = vi.spyOn(console, 'error').mockImplementation(() => {});
  try {
    await clock.advance(5 * MIN);
    expect(logged.mock.calls.flat().join(' ')).toContain('attempt to write a readonly database');
  } finally {
    logged.mockRestore();
  }
  expect(rows(engine.db).map((e) => e.status)).toEqual(['running', 'running']);
});

// Failover: three options, the author on `claude` and the reviewer on `codex`; `spare` is the one only the list can name.
type Steps = { provider: string; model?: string; effort?: 'low' | 'medium' | 'high' | 'xhigh' | 'max' }[];
const failoverRepos = (roles?: { author?: Steps; reviewer?: Steps }): EffectiveRepoConfig[] =>
  choosing({ claude: claudeOption, codex: codexOption, spare: { harness: 'agy', model: 'flash' } }).map((repo) => ({ ...repo, ...(roles && { failover: { roles } }) }));
// Reserves the epic, which starts at once on the defaults.
async function startFailover(order: string[], slots = 1) {
  const steps = order.map((provider) => ({ provider }));
  return startWith(failoverRepos({ author: steps, reviewer: steps }), slots);
}
async function startWith(config: EffectiveRepoConfig[], slots = 1) {
  const engine = await start(slots, config);
  await clock.advance(5 * MIN);
  return engine;
}
const outOf = (...options: string[]) => (task: AgentTask, otherwise: Behavior): Behavior =>
  task.option !== undefined && options.includes(task.option) ? { sessionId: `s-${task.option}`, exit: 'failed', failure: outOfCredits } : otherwise;

test("a role's effort goes with it when it moves to the next step", async () => {
  github.ready = { 'AshuLab/a': ready(1) };
  pull(50);
  runner.behavior = (task) => outOf('claude')(task, task.stage === 'ship' ? { sessionId: 's-spare', write: completed(task) } : { exit: 'hang' });
  const config = failoverRepos({ author: [{ provider: 'spare' }] }).map((repo) => ({ ...repo, agents: { ...repo.agents, author: { ...repo.agents.author, effort: 'high' as const } } }));
  await startWith(config);
  await vi.waitFor(() => expect(runner.tasks).toHaveLength(3));
  expect(runner.tasks[1]).toMatchObject({ option: 'spare', effort: 'high' });
});

test('a failover step with its own effort runs on it, and one without keeps the effort the role was running with', async () => {
  github.ready = { 'AshuLab/a': ready(1) };
  pull(50);
  runner.behavior = (task) => (task.option === 'codex' ? { sessionId: 's-3', write: completed(task) } : outOf(task.option === 'claude' ? 'claude' : 'spare')(task, { exit: 'hang' }));
  const config = failoverRepos({ author: [{ provider: 'spare', effort: 'low' }, { provider: 'codex' }] }).map((repo) => ({ ...repo, agents: { ...repo.agents, author: { ...repo.agents.author, effort: 'high' as const } } }));
  await startWith(config);
  await vi.waitFor(() => expect(runner.tasks.length).toBeGreaterThanOrEqual(3));
  expect(runner.tasks[1]).toMatchObject({ option: 'spare', effort: 'low' });
  expect(runner.tasks[2]).toMatchObject({ option: 'codex', effort: 'low' });
});

test('a step names its own model, and the same provider on another model is a step of its own', async () => {
  github.ready = { 'AshuLab/a': ready(1) };
  pull(50);
  runner.behavior = (task) => (task.model === 'opus' ? outOf('claude')(task, { exit: 'hang' }) : task.stage === 'ship' ? { sessionId: 's-1', write: completed(task) } : { exit: 'hang' });
  const author = [{ provider: 'claude', model: 'haiku' }, { provider: 'spare', model: 'pro' }];
  const engine = await startWith(failoverRepos({ author }));
  await vi.waitFor(() => expect(runner.tasks).toHaveLength(3));

  expect(runner.tasks.map((t) => [t.stage, t.option, t.model])).toEqual([['ship', 'claude', 'opus'], ['ship', 'claude', 'haiku'], ['review', 'codex', 'gpt']]);
  expect(eventsOf(engine.db)).toMatchObject([{ type: 'option_switched', data: { role: 'author', from: 'claude', fromModel: 'opus', to: 'claude', toModel: 'haiku' } }]);
});

test('a step that ran out is not tried again, and when none is left the epic stops naming each step', async () => {
  github.ready = { 'AshuLab/a': ready(1) };
  runner.behavior = (task) => outOf('claude', 'spare')(task, { exit: 'hang' });
  const engine = await startWith(failoverRepos({ author: [{ provider: 'claude', model: 'haiku' }, { provider: 'spare', model: 'pro' }] }));
  await vi.waitFor(() => expect(rows(engine.db)[0]!.status).toBe('needs_human'));

  expect(runner.tasks.map((t) => [t.option, t.model])).toEqual([['claude', 'opus'], ['claude', 'haiku'], ['spare', 'pro']]);
  expect(rows(engine.db)[0]?.needsHumanReason).toContain('no step left in failover, ran out: claude opus, claude haiku, spare pro');
  expect(rows(engine.db)[0]).toMatchObject({ needsHumanCode: 'epic.stop.usageLimit', needsHumanParams: { ranOut: 'claude opus, claude haiku, spare pro' } });
});

test('failover across harnesses without a model on the provider uses that harness default model rather than leaking the previous model', async () => {
  github.ready = { 'AshuLab/a': ready(1) };
  pull(50);
  runner.behavior = (task) => outOf('claude')(task, task.stage === 'ship' ? { sessionId: 's-codex', write: completed(task) } : { exit: 'hang' });
  const repos = choosing({ claude: claudeOption, codexBare: { harness: 'codex' as const } }).map((repo) => ({
    ...repo,
    failover: { roles: { author: [{ provider: 'codexBare' }] } },
  }));
  const engine = await startWith(repos);
  await vi.waitFor(() => expect(runner.tasks).toHaveLength(3));
  expect(runner.tasks[1]).toMatchObject({ harness: 'codex', model: 'gpt-5.3-codex', option: 'codexBare' });
});

test('failover on rate_limit failure switches provider', async () => {
  github.ready = { 'AshuLab/a': ready(1) };
  pull(50);
  const rateLimitFailure: AgentFailure = { kind: 'api_error', detail: 'HTTP 429: Rate limit exceeded', exitCode: 1, signal: null, hostFreeMemMb: null, hostLoad: null };
  runner.behavior = (task) =>
    task.option === 'claude'
      ? { sessionId: 's-claude', exit: 'failed', failure: rateLimitFailure }
      : task.stage === 'ship'
        ? { sessionId: 's-spare', write: completed(task) }
        : { exit: 'hang' };
  const engine = await startFailover(['spare']);
  await vi.waitFor(() => expect(runner.tasks).toHaveLength(3));

  expect(runner.tasks.map((t) => [t.stage, t.option])).toEqual([['ship', 'claude'], ['ship', 'spare'], ['review', 'codex']]);
  expect(executionsOf(engine.db)[0]).toMatchObject({ option: 'claude', status: 'failed', error: null, failureKind: 'api_error' });
});

test('a stop that comes from a provider\'s 5xx says that the provider answered with a server error, and not that the epic ran out of usage', async () => {
  github.ready = { 'AshuLab/a': ready(1) };
  const down: AgentFailure = { kind: 'api_error', detail: 'HTTP 503: Service unavailable', exitCode: 1, signal: null, hostFreeMemMb: null, hostLoad: null };
  runner.behavior = () => ({ sessionId: 's', exit: 'failed', failure: down });
  const engine = await startFailover(['spare']);
  await vi.waitFor(() => expect(rows(engine.db)[0]!.status).toBe('needs_human'));

  expect(rows(engine.db)[0]).toMatchObject({ needsHumanKind: 'usage_limit' });
  const reason = rows(engine.db)[0]!.needsHumanReason!;
  expect(reason).toBe('the provider answered the ship execution on option spare with a server error, not a usage limit · wait and resume the epic, or carrier restart AshuLab/a#1 --author <option> · HTTP 503: Service unavailable; no step left in failover, ran out: claude opus, spare flash');
  expect(reason).not.toContain('ran out of usage');
});

// Auto-resume: the epic keeps the time its window comes back, read from the quota of the account of each option that ran out.
const HOUR = 60 * MIN;
const claudeAccount = { harness: 'claude' as const, model: 'opus', configDir: '/cfg/claude' };
const spareAccount = { harness: 'codex' as const, model: 'gpt', configDir: '/cfg/spare' };
const quotaRepos = (failover?: boolean): EffectiveRepoConfig[] => [{
  name: 'AshuLab/a',
  providers: { claude: claudeAccount, spare: spareAccount } as any,
  ...(failover && { failover: { roles: { author: [{ provider: 'spare' }], reviewer: [] } } }),
  agents: { author: { profile: 'a', option: 'claude', ...claudeAccount }, reviewer: { profile: 'b', option: 'spare', ...spareAccount } },
}];
const full = (provider: 'claude' | 'codex', resetsAt: number): QuotaSnapshot => ({ provider, status: 'ok', checkedAt: 0, windows: [{ id: 'w', label: 'w', usedPercent: 100, resetsAt }] });
// The author runs out on `claude` (and on `spare` with failover) and the epic stops; `on` is auto-resume.
async function stopOnQuota(over: { autoResume?: boolean; failover?: boolean; autoResumeMaxHours?: number } = {}) {
  github.ready = { 'AshuLab/a': ready(1) };
  runner.behavior = (task) => outOf('claude', 'spare')(task, { exit: 'hang' });
  const engine = await start(1, quotaRepos(over.failover));
  settings = { ...settings, autoResume: over.autoResume ?? true, ...(over.autoResumeMaxHours && { autoResumeMaxHours: over.autoResumeMaxHours }) }; // a reload before the stop
  await clock.advance(5 * MIN);
  await vi.waitFor(() => expect(rows(engine.db)[0]).toMatchObject({ status: 'needs_human', needsHumanKind: 'usage_limit' }));
  return engine;
}

test('with auto-resume on and a time within the maximum the epic keeps resumeAt, writes auto_resume_scheduled, and the reason says when', async () => {
  fakeQuota.snapshots['/cfg/claude'] = full('claude', 5 * MIN + 3 * HOUR);
  const engine = await stopOnQuota();

  expect(fakeQuota.asked).toEqual([{ provider: 'claude', configDir: '/cfg/claude' }]);
  expect(rows(engine.db)[0]).toMatchObject({ resumeAt: 5 * MIN + 3 * HOUR });
  expect(rows(engine.db)[0]?.needsHumanReason).toBe(`the ship execution ran out of usage on option claude · carrier restart AshuLab/a#1 --author <option> · resumes by itself at 1970-01-01T03:05:00.000Z · ${outOfCredits.detail}`);
  expect(rows(engine.db)[0]).toMatchObject({ needsHumanCode: 'epic.stop.usageLimit', needsHumanParams: { wake: 'scheduled', when: '1970-01-01T03:05:00.000Z', hours: 12 } });
  expect(eventsOf(engine.db)).toMatchObject([{ epicId: 1, at: 5 * MIN, type: 'auto_resume_scheduled', data: { resumeAt: 5 * MIN + 3 * HOUR } }]);
  expect(buildSnapshot(engine.db, { now: clock.now(), maxConcurrentEpics: 1, maxReviews: 5, finishedWindowDays: 15, startedAt: 0, repos: 1, nextCheckAt: null, problem: null, paused: false, slices: engine.slices, version: 'x', pollIntervalMs: 1, labels: defaultLabels }).epics[0]).toMatchObject({ status: 'needs_human', resumeAt: 5 * MIN + 3 * HOUR });
});

test.each([
  ['the probe is rate limited', () => { fakeQuota.snapshots['/cfg/claude'] = { provider: 'claude', status: 'rate_limited', checkedAt: 0, windows: [], message: 'x' }; }],
  ['the probe throws', () => { fakeQuota.failing = true; }],
])('with no known time (%s) resumeAt is not set and the reason says why', async (_, setUp) => {
  fakeQuota.snapshots['/cfg/claude'] = { provider: 'claude', status: 'ok', checkedAt: 0, windows: [{ id: 'w', label: 'w', usedPercent: 40 }] };
  setUp();
  const engine = await stopOnQuota();

  expect(rows(engine.db)[0]).toMatchObject({ status: 'needs_human', needsHumanKind: 'usage_limit', resumeAt: null });
  expect(rows(engine.db)[0]?.needsHumanReason).toContain('it will not resume by itself: the provider did not say when the window comes back');
  expect(rows(engine.db)[0]).toMatchObject({ needsHumanCode: 'epic.stop.usageLimit', needsHumanParams: { wake: 'unknown' } });
  expect(eventTypes(engine.db)).toEqual([]);
});

test('a wait longer than autoResumeMaxHours is not scheduled and the reason says when the window comes back', async () => {
  fakeQuota.snapshots['/cfg/claude'] = full('claude', 5 * MIN + 13 * HOUR);
  const engine = await stopOnQuota();

  expect(rows(engine.db)[0]).toMatchObject({ resumeAt: null });
  expect(rows(engine.db)[0]?.needsHumanReason).toContain('the window comes back at 1970-01-01T13:05:00.000Z, more than 12 h away: it will not resume by itself');
  expect(rows(engine.db)[0]).toMatchObject({ needsHumanCode: 'epic.stop.usageLimit', needsHumanParams: { wake: 'far', when: '1970-01-01T13:05:00.000Z', hours: 12 } });
  expect(eventTypes(engine.db)).toEqual([]);
});

// The wake-up: at the first poll after `resumeAt` the quota is read again, and the epic resumes only when its window is below 100%.
const back = (provider: 'claude' | 'codex' = 'claude'): QuotaSnapshot => ({ provider, status: 'ok', checkedAt: 0, windows: [{ id: 'w', label: 'w', usedPercent: 20, resetsAt: 9 * HOUR }] });
const WAKE = 5 * MIN + 3 * HOUR; // the epic stops at 5 minutes and its window says it is back 3 hours later
async function stoppedForQuota(over: Parameters<typeof stopOnQuota>[0] = {}) {
  fakeQuota.snapshots['/cfg/claude'] = full('claude', WAKE);
  const engine = await stopOnQuota(over);
  runner.behavior = () => ({ exit: 'hang' });
  return engine;
}
const shipTasks = () => runner.tasks.filter((t) => t.stage === 'ship').length;

test.each([
  ['the probe fails', () => { fakeQuota.failing = true; }],
  ['the probe has no data for the account', () => { delete fakeQuota.snapshots['/cfg/claude']; }],
])('when %s the epic waits for the next poll and nothing is guessed, and resumes at the poll that finds it back', async (_, setUp) => {
  const engine = await stoppedForQuota();
  setUp();
  await clock.advance(3 * HOUR); // past resumeAt: the poll at its time asks
  const asked = fakeQuota.asked.length;

  expect(asked).toBeGreaterThan(1);
  expect(rows(engine.db)[0]).toMatchObject({ status: 'needs_human', resumeAt: WAKE, autoResumes: 0 });
  expect(shipTasks()).toBe(1);

  fakeQuota.failing = false;
  fakeQuota.snapshots['/cfg/claude'] = back();
  await clock.advance(5 * MIN);
  expect(rows(engine.db)[0]).toMatchObject({ status: 'running', autoResumes: 1 });
  expect(shipTasks()).toBe(2);
});

test('an epic that stopped at review does not wake up when its pull request head changed', async () => {
  const db = open();
  seedEpic(db, 1, { status: 'needs_human', stage: 'review', round: 2, prNumber: 50, prHeadSha: SHA, workspace: '/w/epic', needsHumanKind: 'usage_limit', resumeAt: MIN, config: quotaRepos()[0] });
  seedExecution(db, 'x1', 1, { status: 'failed', stage: 'review', option: 'claude', harness: 'claude', model: 'opus', configDir: '/cfg/claude', failureKind: 'usage_limit' });
  pull(50, { headSha: 'b'.repeat(40) });
  fakeQuota.snapshots['/cfg/claude'] = back();
  db.$client.close();
  dbs.pop();
  const engine = await start(1, quotaRepos());
  settings = { ...settings, autoResume: true };
  await clock.advance(10 * MIN);

  expect(rows(engine.db)[0]).toMatchObject({ status: 'needs_human', resumeAt: null, autoResumes: 0 });
  expect(fakeQuota.asked).toEqual([]);
});

test('an epic wakes up at most three times in a row: the stop after the third stays in needs-human', async () => {
  // Each stop reads the window full for an hour, each wake-up finds it back.
  fakeQuota.read = async (target) => {
    fakeQuota.asked.push(target);
    return fakeQuota.asked.length % 2 === 1 ? full('claude', clock.now() + HOUR) : back();
  };
  github.ready = { 'AshuLab/a': ready(1) };
  runner.behavior = (task) => outOf('claude')(task, { exit: 'hang' });
  const engine = await start(1, quotaRepos());
  settings = { ...settings, autoResume: true };
  await clock.advance(5 * MIN);
  await clock.advance(6 * HOUR);

  expect(shipTasks()).toBe(4);
  expect(fakeQuota.asked).toHaveLength(7); // the fourth stop asks when the window comes back and schedules nothing
  expect(rows(engine.db)[0]).toMatchObject({ status: 'needs_human', needsHumanKind: 'usage_limit', resumeAt: null, autoResumes: 3 });
  expect(rows(engine.db)[0]?.needsHumanReason).toContain('it already resumed by itself 3 times in a row: it will not again');
  expect(rows(engine.db)[0]).toMatchObject({ needsHumanCode: 'epic.stop.usageLimit', needsHumanParams: { wake: 'spent', times: 3 } });
  expect(eventTypes(engine.db).filter((t) => t === 'auto_resumed')).toHaveLength(3);
});

test('with the engine paused nothing resumes, and it resumes once the engine is not paused', async () => {
  const engine = await stoppedForQuota();
  fakeQuota.snapshots['/cfg/claude'] = back();
  await engine.setPaused(true);
  await clock.advance(4 * HOUR);

  expect(fakeQuota.asked).toHaveLength(1);
  expect(rows(engine.db)[0]).toMatchObject({ status: 'needs_human', resumeAt: WAKE });

  await engine.setPaused(false);
  await clock.advance(5 * MIN);
  expect(rows(engine.db)[0]).toMatchObject({ status: 'running', autoResumes: 1 });
});

const off = () => { settings = { ...settings, autoResume: false }; };
const noWake = { status: 'needs_human', resumeAt: null, quotaBackAt: WAKE, needsHumanParams: { wake: 'off', when: '' } };

test('turning limits.autoResume off by a reload drops the wake it scheduled, so the epic needs a person again', async () => {
  const engine = await stoppedForQuota();
  fakeQuota.snapshots['/cfg/claude'] = back();
  engine.reload(off);

  expect(rows(engine.db)[0]).toMatchObject(noWake);
  expect(rows(engine.db)[0]!.needsHumanReason).not.toContain('resumes by itself');
  await clock.advance(4 * HOUR);
  expect(shipTasks()).toBe(1);
});

test('the wake is dropped with the engine paused too, and on the start after the setting changed while it was off', async () => {
  const engine = await stoppedForQuota();
  await engine.setPaused(true);
  off();
  await clock.advance(5 * MIN);
  expect(rows(engine.db)[0]).toMatchObject(noWake);

  const db = engine.db;
  await engine.stop();
  db.update(epics).set({ resumeAt: WAKE }).run();
  dbs.pop()!.$client.close();
  const again = await start(0, quotaRepos());
  expect(rows(again.db)[0]).toMatchObject({ status: 'needs_human', resumeAt: null });
});

test('turning limits.autoResume off leaves a wait a person asked for', async () => {
  const engine = await stoppedForQuota();
  await engine.waitForQuota('AshuLab/a', 1);
  engine.reload(off);
  expect(rows(engine.db)[0]).toMatchObject({ resumeAt: WAKE, waitAsked: true });
});

test('a time that passed with the window still full moves to the new time the probe gives', async () => {
  const engine = await stoppedForQuota();
  fakeQuota.snapshots['/cfg/claude'] = full('claude', 9 * HOUR);
  await clock.advance(3 * HOUR);

  expect(rows(engine.db)[0]).toMatchObject({ status: 'needs_human', resumeAt: 9 * HOUR, quotaBackAt: 9 * HOUR, needsHumanParams: { wake: 'scheduled', when: '1970-01-01T09:00:00.000Z' } });
  expect(rows(engine.db)[0]!.needsHumanReason).toContain('resumes by itself at 1970-01-01T09:00:00.000Z');
  expect(rows(engine.db)[0]!.needsHumanReason).not.toContain('03:05');
});

test('a new time further than autoResumeMaxHours ends a wake nobody asked for and keeps the time to wait for', async () => {
  const engine = await stoppedForQuota();
  fakeQuota.snapshots['/cfg/claude'] = full('claude', 40 * HOUR);
  await clock.advance(3 * HOUR);

  expect(rows(engine.db)[0]).toMatchObject({ resumeAt: null, quotaBackAt: 40 * HOUR, needsHumanParams: { wake: 'far' } });
});

test('a window still full with no time ends the wait and offers no other', async () => {
  const engine = await stoppedForQuota();
  fakeQuota.snapshots['/cfg/claude'] = { provider: 'claude', status: 'ok', checkedAt: 0, windows: [{ id: 'w', label: 'w', usedPercent: 100 }] };
  await clock.advance(3 * HOUR);

  expect(rows(engine.db)[0]).toMatchObject({ status: 'needs_human', resumeAt: null, quotaBackAt: null, needsHumanParams: { wake: 'unknown' } });
});

test('a probe that cannot answer keeps the wait for an hour and then ends it, once', async () => {
  const engine = await stoppedForQuota();
  fakeQuota.failing = true;
  await clock.advance(3 * HOUR + 50 * MIN);
  expect(rows(engine.db)[0]).toMatchObject({ resumeAt: WAKE });

  await clock.advance(20 * MIN);
  expect(rows(engine.db)[0]).toMatchObject({ status: 'needs_human', resumeAt: null, quotaBackAt: null });
  const asked = fakeQuota.asked.length;
  await clock.advance(HOUR);
  expect(fakeQuota.asked).toHaveLength(asked);
});

test('a failed end the runner gave no failure for is stored as unknown, with no dangling colon', async () => {
  github.ready = { 'AshuLab/a': ready(1) };
  runner.behavior = () => ({ sessionId: 's', exit: 'failed', failure: undefined });
  const engine = await start(1, repos, 4, 0);
  await clock.advance(5 * MIN);
  await engine.idle();
  expect(executionsOf(engine.db)[0]).toMatchObject({ status: 'failed', error: 'the agent process ended with an error (unknown)', failureKind: 'unknown', failureDetail: '' });
});

const usage = { inputTokens: 10, cachedInputTokens: 20, cacheWriteTokens: 3, outputTokens: 4, reasoningTokens: 5, costUsd: 0.5, byModel: { m: { inputTokens: 10, cachedInputTokens: 20, cacheWriteTokens: 3, outputTokens: 4, reasoningTokens: 5, costUsd: 0.5 } } };

test.each([
  ['ok', 'finished', {}],
  ['timed_out', 'timed_out', {}],
] as const)('the usage a run reports is stored on the execution that ends %s', async (exit, status, extra) => {
  github.ready = { 'AshuLab/a': ready(1) };
  pull(50);
  runner.behavior = (task) => ({ sessionId: 's', exit, ...(exit === 'ok' && { write: completed(task) }), ...extra, usage });
  const engine = await start(1, repos, 4, 0);
  await clock.advance(5 * MIN);
  await vi.waitFor(() => expect(executionsOf(engine.db)[0]?.status).toBe(status));
  expect(executionsOf(engine.db)[0]?.usage).toEqual(usage);
});

const noProcess = { exitCode: null, signal: null, hostFreeMemMb: null, hostLoad: null };

const endKinds = [
  ['session_unavailable', 'failed', 'session_lost', 'the agent session is not available', 'the agent session is not available'],
] as const;

test.each(endKinds)('%s records its kind and a detail on the execution, with the error it already had', async (exit, status, kind, detail, error) => {
  github.ready = { 'AshuLab/a': ready(1) };
  runner.behavior = (task) => (task.resumeSession ? { exit: 'hang' } : { sessionId: 's', exit });
  const engine = await start(1);
  await clock.advance(5 * MIN);
  await engine.idle();
  expect(executionsOf(engine.db)[0]).toMatchObject({ status, failureKind: kind, failureDetail: detail, error, ...noProcess });
});

test('a lost session is rebuilt because of its kind, whatever the error text says', async () => {
  const db = open();
  seedEpic(db, 1);
  seedExecution(db, 'e0', 1, { status: 'failed', error: 'some other words', failureKind: 'session_lost', failureDetail: 'gone' });
  pull(50);
  await start(1);
  await clock.advance(5 * MIN);
  await vi.waitFor(() => expect(runner.tasks).toHaveLength(1));
  expect(runner.tasks[0]!.resumeSession).toBeUndefined();
  expect(eventTypes(db)).toEqual(['session_rebuilt']);
});

test('a GitHub query error before a relaunch is not an attempt: the poll relaunches it once GitHub answers', async () => {
  github.ready = { 'AshuLab/a': ready(1) };
  runner.behavior = () => ({ sessionId: 's', exit: 'failed' });
  const down = new GitHubUnavailable('network', 'down');
  const find = github.findPullRequest.bind(github);
  github.findPullRequest = async () => {
    throw down;
  };
  const engine = await start(1);
  await clock.advance(5 * MIN);
  await engine.idle();
  for (let i = 0; i < 5; i++) await clock.advance(5 * MIN);
  expect(engine.error).toBe(down);
  expect(runner.tasks).toHaveLength(1);
  expect(rows(engine.db)[0]).toMatchObject({ status: 'running' });

  github.findPullRequest = find;
  await clock.advance(5 * MIN);
  await engine.idle();
  // The five failed queries consumed nothing: the epic still got all four attempts.
  expect(runner.tasks).toHaveLength(4);
  expect(rows(engine.db)[0]).toMatchObject({ status: 'needs_human' });
});

test('with unlimited the engine never times an execution out by itself', async () => {
  github.ready = { 'AshuLab/a': ready(1) };
  runner.behavior = () => ({ sessionId: 's', exit: 'hang' });
  const engine = await start(1, repos, 'unlimited');
  await clock.advance(5 * MIN);
  engine.stop(); // no more polls: a single jump of the clock
  await clock.advance(1000 * 3_600_000);
  expect(runner.tasks).toHaveLength(1);
  expect(runner.tasks[0]?.timeoutMs).toBeNull();
  expect(runner.stopped).toEqual([]);
  expect(executionsOf(engine.db)[0]).toMatchObject({ status: 'running', finishedAt: null });
  expect(rows(engine.db)[0]).toMatchObject({ status: 'running' });
});

test('after a restart a review failure is retried as a review, with its PR and round', async () => {
  const first = open();
  first.insert(epics).values({ repo: 'AshuLab/a', issue: 1, status: 'running', config: repos[0], stage: 'review', round: 2, prNumber: 50, prHeadSha: SHA, startedAt: 0 }).run();
  first.insert(executions).values({ executionId: 'e0', epicId: 1, stage: 'review', status: 'failed', error: 'boom', sessionId: 's-r', resultPath: '/r', startedAt: 0 }).run();
  const engine = await start(1);
  await clock.advance(5 * MIN);
  await vi.waitFor(() => expect(runner.tasks).toHaveLength(1));
  expect(runner.tasks[0]).toMatchObject({
    stage: 'review', profile: 'b', harness: 'codex', workspace: '/work/AshuLab/a/1/reviewer-50', resumeSession: 's-r',
    context: { pr: { number: 50, headSha: SHA }, round: 2, verifyStateFirst: true },
  });
});

// --- review stage ---

const HEAD2 = 'c'.repeat(40);
// The author ships PR 50; the reviewer answers with `review(task)`.
async function reviewing(review: (task: AgentTask) => Behavior, count = 1) {
  github.ready = { 'AshuLab/a': ready(...Array.from({ length: count }, (_, i) => i + 1)) };
  pull(50);
  runner.behavior = (task) => (task.stage === 'ship' ? { write: completed(task) } : review(task));
  const engine = await start(count);
  await clock.advance(5 * MIN);
  await engine.idle();
  return engine;
}
const reviewerTask = () => runner.tasks.find((t) => t.stage === 'review')!;

test('the reviewer is told the commit its checkout was made at, and a result that carries another head is invalid and retried', async () => {
  const checkout = 'c'.repeat(40);
  github.ready = { 'AshuLab/a': ready(1) };
  pull(50, { headSha: checkout });
  let attempt = 0;
  runner.behavior = (task) =>
    task.stage === 'ship' ? { write: completed(task, { number: 50, headSha: checkout }) } : { write: result(task, { outcome: 'completed', pr: { number: 50, headSha: ++attempt === 1 ? SHA : checkout }, verification: { ci: 'passed', evidence: 'ok' } }) };
  const engine = await start(1);
  await clock.advance(5 * MIN);
  await engine.idle();

  const reviews = runner.tasks.filter((t) => t.stage === 'review');
  expect(reviews).toHaveLength(2);
  for (const task of reviews) expect(task.context.pr).toEqual({ number: 50, headSha: checkout });
  const [first, second] = executionsOf(engine.db).filter((e) => e.stage === 'review');
  expect(first).toMatchObject({ status: 'invalid_result', failureKind: 'invalid_result', headSha: checkout });
  expect(first!.error).toContain(`not ${checkout}`);
  expect(second).toMatchObject({ headSha: checkout, status: 'finished' });
  expect(rows(engine.db)[0]).toMatchObject({ status: 'ready_for_test', reviewedSha: checkout });
});

const HEAD3 = 'd'.repeat(40);
const HEAD4 = 'e'.repeat(40);
// A reviewer whose run is made at the head it was given and, for each head in `pushes`, lands a commit while it works: the head GitHub has at its end is the next one.
const reviewedWhile = (pushes: string[], outcome: (task: AgentTask) => object = () => ({ outcome: 'completed', verification: { ci: 'passed', evidence: 'ok' } })) => (task: AgentTask) => {
  const next = pushes.shift();
  if (next) pull(50, { headSha: next });
  return { write: result(task, { ...outcome(task), pr: { number: 50, headSha: task.context.pr!.headSha } }) };
};

test('the review that hits the cap of repeats is superseded too: a resume at review never reads its verdict or its blockers', async () => {
  const engine = await reviewing(reviewedWhile([HEAD2, HEAD3, HEAD4], () => ({ outcome: 'changes_requested', blockers: [{ title: 'about a head that is gone' }] })));
  expect(rows(engine.db)[0]).toMatchObject({ status: 'needs_human', needsHumanKind: 'pr_invalid', headRepeats: 2 });
  expect(engine.db.select().from(callerResults).all().map((r) => r.outcome)).toEqual(['completed', 'superseded', 'superseded', 'superseded']); // the ship result, then the three reviews
  expect(latestBlockers(engine.db, rows(engine.db)[0]!)).toEqual([]);
  expect((await epicOf(engine.db, 'AshuLab/a', 1))?.rounds).toEqual([]); // no round of its own either
});

test('a review after one that completed gets no blockers, even when an earlier round asked for changes; a review after one that asked for changes still gets its blockers', async () => {
  github.ready = { 'AshuLab/a': ready(1) };
  pull(50);
  runner.behavior = (task) => {
    if (task.stage === 'ship') return { sessionId: 's-ship', write: completed(task) };
    const head = task.context.pr?.headSha ?? SHA;
    if (task.stage === 'fix') {
      if (task.context.observations) pull(50, { headSha: HEAD2 }); // the pass commits
      return fixDone(task, task.context.observations ? HEAD2 : head);
    }
    // round 1 asks for changes, round 2 completes with observations (the pass), round 3 is the review after the pass
    if (task.context.round === 1) return { write: result(task, { outcome: 'changes_requested', pr: { number: 50, headSha: head }, blockers: [{ title: 'answered in round 1' }] }) };
    if (task.context.round === 2) return { write: result(task, { outcome: 'completed', pr: { number: 50, headSha: head }, verification: reviewerVerification, observations: [{ title: 'a nitpick' }] }) };
    return { exit: 'stopped' };
  };
  const engine = await start(1);
  await clock.advance(5 * MIN);
  await engine.idle();
  expect(runner.tasks.map((t) => [t.stage, t.context.round])).toEqual([['ship', undefined], ['review', 1], ['fix', 1], ['review', 2], ['fix', 2], ['review', 3]]);
  expect(runner.tasks[3]!.context.blockers).toEqual([{ title: 'answered in round 1' }]);
  expect(runner.tasks[5]!.context.blockers).toEqual([]);
});

test('the extra reviewers and the lead\'s skills are saved with the epic when it is reserved, a reload changes nothing for it, and an epic saved before reads one reviewer and no lead', async () => {
  const extra = { key: 'seguridad-api', name: 'Seguridad API', type: 'security', profile: 'c', option: 'o', harness: 'claude' as const, model: 'm', skills: resolveReviewSkills('review', solveSkills, undefined, { review: 'my-review' }) };
  const withExtras = (extraReviewers: (typeof extra)[], lead = resolveReviewSkills('lead', solveSkills, undefined, { review: 'my-lead' })): EffectiveRepoConfig => ({
    ...repos[0]!,
    agents: { ...agents, leadReviewer: { profile: 'd', option: 'o', harness: 'claude', model: 'm' }, extraReviewers },
    skills: { ...resolveSkills(solveSkills), lead },
  });
  github.ready = { 'AshuLab/a': ready(1), 'AshuLab/b': ready(2) };
  runner.behavior = () => ({ exit: 'stopped' });
  const engine = await start(2, [withExtras([extra]), repos[1]!]);
  await clock.advance(5 * MIN);
  await engine.idle();
  const saved = () => Object.fromEntries(rows(engine.db).map((row) => [row.repo, row.config!]));

  expect(saved()['AshuLab/a']!.agents.extraReviewers).toEqual([extra]);
  expect(saved()['AshuLab/a']!.skills!.lead).toEqual({ review: { name: 'my-lead', named: true }, publish: { name: 'code-post', named: false } });
  const before = structuredClone(saved()['AshuLab/a']);

  reload(engine, { repos: [withExtras([], resolveReviewSkills('lead', solveSkills, undefined, { review: 'other' })), repos[1]!] });
  await clock.advance(5 * MIN);
  await engine.idle();
  expect(saved()['AshuLab/a']).toEqual(before);

  expect(saved()['AshuLab/b']!.agents.extraReviewers).toBeUndefined();
  expect(savedSkills(saved()['AshuLab/b']!).lead).toBeUndefined();
});

// --- skill_missing: a skill the person named that the role's harness does not find ---

const namedShip = resolveSkills(solveSkills, { ship: 'my-ship' });
const namedFix = resolveSkills(solveSkills, { fix: 'my-fix' });
const skillStop = (engine: Awaited<ReturnType<typeof start>>) => rows(engine.db)[0]!;
// A resume that stops again at once: the command sees no restart.
const resumeStopping = async (engine: Awaited<ReturnType<typeof start>>, options: Parameters<typeof engine.resumeEpic>[2]) => {
  const resumed = refusal(engine.resumeEpic('AshuLab/a', 1, options));
  await flush();
  await clock.advance(60_000);
  expect(await resumed).toBe('did not restart');
};
// The requeue freezes the repo's configuration again, so the skills must be in the one the engine runs with.
const watching = (skillsOf: ReturnType<typeof resolveSkills>) => { watched = watched.map((repo) => ({ ...repo, skills: skillsOf })); };

test('the skill_missing stop has its own reason label when the person names one', async () => {
  skills.answers['my-ship'] = 'absent';
  github.ready = { 'AshuLab/a': ready(1) };
  const engine = await start(1, [{ ...repos[0]!, skills: namedShip }, repos[1]!]);
  settings = { ...settings, labels: { ...defaultLabels, reasons: { skill_missing: 'carrier:reason:skill-missing' } } };
  await clock.advance(5 * MIN);
  await engine.idle();
  expect(labelsOf(1)).toEqual(['carrier:status:needs-human', 'carrier:reason:skill-missing']);
});

test('the check covers every skill the role invokes: a named fix skill stops the epic before ship, and the reviewer checks review and publish', async () => {
  skills.answers['my-fix'] = 'absent';
  github.ready = { 'AshuLab/a': ready(1) };
  const engine = await start(1, [{ ...repos[0]!, skills: namedFix }, repos[1]!]);
  await clock.advance(5 * MIN);
  await engine.idle();
  expect(runner.tasks).toEqual([]);
  expect(skillStop(engine)).toMatchObject({ needsHumanKind: 'skill_missing' });
  expect(skillStop(engine).needsHumanReason).toContain('my-fix (skills.fix)');

});

test('a resume from a stage stops with skill_missing when the named skill is absent, and goes on once the person installed it', async () => {
  const engine = await start(1);
  stoppedAt(engine.db, 'fix');
  watching(namedFix);
  skills.answers['my-fix'] = 'absent';
  await resumeStopping(engine, { from: 'fix' });
  expect(runner.tasks).toEqual([]);
  expect(executionsOf(engine.db).filter((e) => e.stage === 'fix')).toEqual([]);
  expect(rows(engine.db)[0]).toMatchObject({ status: 'needs_human', needsHumanKind: 'skill_missing' });

  skills.answers = {}; // installed
  await resumeFrom(engine, 'fix');
  expect(runner.tasks.map((t) => t.stage)).toEqual(['fix']);
  expect(rows(engine.db)[0]).toMatchObject({ status: 'running', stage: 'fix', needsHumanKind: null });
});

test('a failover onto an option whose harness lacks a named skill stops the epic with skill_missing, spending no run on it', async () => {
  github.ready = { 'AshuLab/a': ready(1) };
  runner.behavior = (task) => outOf('claude')(task, { exit: 'hang' });
  skills.has = async (harness) => (harness === 'agy' ? 'absent' : 'present');
  const engine = await startWith(failoverRepos({ author: [{ provider: 'spare' }] }).map((repo) => ({ ...repo, skills: namedShip })));
  await engine.idle();

  expect(runner.tasks.map((t) => t.option)).toEqual(['claude']);
  expect(skillStop(engine)).toMatchObject({ status: 'needs_human', needsHumanKind: 'skill_missing' });
  expect(skillStop(engine).needsHumanReason).toContain('agy lists the skills of the account it runs on');
  expect(executionsOf(engine.db)).toHaveLength(1);
});

test('restarting on another option checks the skills for that option\'s harness', async () => {
  const engine = await stoppedOnCodex();
  watching(namedShip);
  skills.has = async (harness) => (harness === 'claude' ? 'absent' : 'present');
  await resumeStopping(engine, { author: 'claude' });

  expect(runner.tasks).toHaveLength(1); // only the first run, before the stop
  expect(rows(engine.db)[0]).toMatchObject({ status: 'needs_human', needsHumanKind: 'skill_missing' });

  skills.has = async () => 'present';
  await restartWith(engine, { author: 'claude' });
  expect(runner.tasks.map((t) => t.option)).toEqual(['codex', 'claude']);
});

test('an epic resumed after the config changed keeps the sharedIdentity it started with', async () => {
  const shared = repos.map((r) => ({ ...r, sharedIdentity: true }));
  github.ready = { 'AshuLab/a': ready(1) };
  runner.behavior = (task) => (task.resumeSession ? { write: completed(task) } : { sessionId: 's-1', exit: 'failed' });
  const first = await start(1, shared);
  await clock.advance(5 * MIN);
  await first.idle();
  first.stop();
  const second = await start(1, repos); // the config no longer says shared
  await clock.advance(5 * MIN);
  await second.idle();

  expect(runner.tasks.length).toBeGreaterThan(1);
  expect(runner.tasks.every((t) => t.stage === 'ship' && t.sharedIdentity === true)).toBe(true);
});

test('a fix turn for an epic with no saved workspace goes to needs_human instead of running in another cwd', async () => {
  github.ready = { 'AshuLab/a': ready(1) };
  pull(50);
  let engine!: Awaited<ReturnType<typeof start>>;
  runner.behavior = (task) => {
    if (task.stage === 'ship') return { write: completed(task) };
    engine.db.update(epics).set({ workspace: null }).run(); // as if the row never got it
    return { write: result(task, { outcome: 'changes_requested', pr: { number: 50, headSha: SHA }, blockers: [{ title: 'x' }] }) };
  };
  engine = await start(1);
  await clock.advance(5 * MIN);
  await engine.idle();
  expect(rows(engine.db)[0]).toMatchObject({ status: 'needs_human', needsHumanReason: 'could not prepare the workspace: the epic has no saved worktree' });
  expect(runner.tasks.map((t) => t.stage)).toEqual(['ship', 'review']);
});

test('a fix whose saved workspace is not on disk stops the epic in needs_human with kind workspace and the path, before any agent and with no retry spent', async () => {
  github.ready = { 'AshuLab/a': ready(1) };
  pull(50, { headRef: 'feat/demo/epic' });
  const gone = '/home/me/.solve/worktrees/a/demo';
  workspaces.findWorktree = async () => gone;
  runner.behavior = (task) => {
    if (task.stage === 'ship') return { write: completed(task) };
    workspaces.missing.add(gone); // deleted while the review ran
    return { write: result(task, { outcome: 'changes_requested', pr: { number: 50, headSha: SHA }, blockers: [{ title: 'x' }] }) };
  };
  const engine = await start(1);
  await clock.advance(5 * MIN);
  await engine.idle();

  expect(rows(engine.db)[0]).toMatchObject({ status: 'needs_human', needsHumanKind: 'workspace', needsHumanReason: `could not prepare the workspace: the saved workspace ${gone} does not exist` });
  expect(runner.tasks.map((t) => t.stage)).toEqual(['ship', 'review']);
  expect(executionsOf(engine.db).map((e) => e.stage)).toEqual(['ship', 'review']);
  expect(retriesOf(engine.db)).toEqual([]);
  expect(rows(engine.db)[0]?.recoveries).toBe(0);
});

test('a resume at fix whose saved workspace is not on disk stops the epic with kind workspace and launches no agent', async () => {
  const engine = await start(1);
  stoppedAt(engine.db, 'fix');
  workspaces.missing.add('/w/epic');
  const resumed = refusal(engine.resumeEpic('AshuLab/a', 1, { from: 'fix' }));
  await flush();
  await clock.advance(60_000);
  expect(await resumed).toBe('did not restart'); // it stopped again at once, so the command saw no restart

  expect(runner.tasks).toEqual([]);
  expect(rows(engine.db)[0]).toMatchObject({ status: 'needs_human', needsHumanKind: 'workspace', needsHumanReason: 'could not prepare the workspace: the saved workspace /w/epic does not exist' });
  expect(retriesOf(engine.db)).toEqual([]);
  expect(executionsOf(engine.db).filter((e) => e.stage === 'fix')).toEqual([]);
  expect(rows(engine.db)[0]?.recoveries).toBe(0);
});

test('the poll recovering a fix whose saved workspace is not on disk stops the epic with kind workspace and launches no agent', async () => {
  const engine = await start(1);
  seedEpic(engine.db, 1, { stage: 'fix', round: 1, prNumber: 50, prHeadSha: SHA, workspace: '/w/epic' });
  seedExecution(engine.db, 'r1', 1, { stage: 'review', status: 'finished' });
  engine.db.insert(callerResults).values({ executionId: 'r1', outcome: 'changes_requested', result: JSON.stringify({ summary: 's', blockers: [{ title: 'fix it' }] }) }).run();
  workspaces.missing.add('/w/epic');

  await clock.advance(5 * MIN);
  expect(runner.tasks).toEqual([]);
  expect(rows(engine.db)[0]).toMatchObject({ status: 'needs_human', needsHumanKind: 'workspace', needsHumanReason: 'could not prepare the workspace: the saved workspace /w/epic does not exist' });
  expect(retriesOf(engine.db)).toEqual([]);
  expect(executionsOf(engine.db).filter((e) => e.stage === 'fix')).toEqual([]);
  expect(rows(engine.db)[0]?.recoveries).toBe(0);
});

test('a ship whose epic branch is checked out in the project\'s folder stops the epic with the reason in words, at once', async () => {
  github.ready = { 'AshuLab/a': ready(1) };
  pull(50, { headRef: 'feat/demo/epic' });
  runner.behavior = (task) => ({ write: completed(task, { number: 50, headSha: SHA }) });
  let asked = 0;
  workspaces.findWorktree = async (_repo, branch) => {
    asked++;
    throw new BranchInProjectFolder(branch, '/me/projects/AshuLab/a');
  };
  const engine = await start(1);
  await clock.advance(5 * MIN);
  await engine.idle();

  expect(rows(engine.db)[0]).toMatchObject({
    status: 'needs_human',
    needsHumanKind: 'workspace',
    needsHumanCode: 'epic.stop.branchInProjectFolder',
    needsHumanParams: { branch: 'feat/demo/epic', folder: '/me/projects/AshuLab/a' },
    needsHumanReason: "the branch feat/demo/epic is checked out in the project's folder /me/projects/AshuLab/a, where an epic cannot work: switch that folder to another branch and resume the epic",
  });
  expect(asked).toBe(1);
});

test('a ship result whose epic worktree is not among the worktrees of git sends the epic to needs_human with the branch, at once', async () => {
  github.ready = { 'AshuLab/a': ready(1) };
  pull(50, { headRef: 'feat/demo/epic' });
  runner.behavior = (task) => ({ write: completed(task, { number: 50, headSha: SHA }) });
  let asked = 0;
  workspaces.findWorktree = async () => (asked++, null);
  const engine = await start(1);
  await clock.advance(5 * MIN);
  await engine.idle();

  expect(rows(engine.db).map((e) => [e.status, e.needsHumanKind, e.needsHumanReason, e.workspace, e.prNumber])).toEqual([
    ['needs_human', 'workspace', 'could not find the worktree for branch feat/demo/epic in the clone of AshuLab/a', null, null],
  ]);
  expect(rows(engine.db)[0]).toMatchObject({ needsHumanCode: 'epic.stop.worktreeNotFound', needsHumanParams: { branch: 'feat/demo/epic', repo: 'AshuLab/a' } });
  expect(asked).toBe(1);
  expect(runner.tasks.map((t) => t.stage)).toEqual(['ship']);
});

test('an error of git worktree list after ship leaves the result to be settled again, and the epic goes on once git answers', async () => {
  github.ready = { 'AshuLab/a': ready(1) };
  pull(50, { headRef: 'feat/demo/epic' });
  runner.behavior = (task) => (task.stage === 'ship' ? { write: completed(task, { number: 50, headSha: SHA }) } : { exit: 'hang' });
  let asked = 0;
  workspaces.findWorktree = async () => {
    if (++asked <= 3) throw new Error('git broke');
    return '/home/me/.solve/worktrees/a/demo';
  };
  const engine = await start(1);
  for (let i = 0; i < 5; i++) await clock.advance(5 * MIN);

  expect(asked).toBe(4);
  expect(rows(engine.db)[0]).toMatchObject({ status: 'running', stage: 'review', workspace: '/home/me/.solve/worktrees/a/demo', needsHumanKind: null });
  expect(runner.tasks.map((t) => t.stage)).toEqual(['ship', 'review']);
});

test('the fourth error of git worktree list after ship stops the epic with kind workspace, never engine_error', async () => {
  github.ready = { 'AshuLab/a': ready(1) };
  pull(50, { headRef: 'feat/demo/epic' });
  runner.behavior = (task) => ({ write: completed(task, { number: 50, headSha: SHA }) });
  let asked = 0;
  workspaces.findWorktree = async () => {
    asked++;
    throw new Error('git broke');
  };
  const engine = await start(1);
  await clock.advance(5 * MIN);
  await engine.idle();
  expect(rows(engine.db)[0]).toMatchObject({ status: 'running', stage: 'ship' }); // the first three leave it to be settled again

  for (let i = 0; i < 5; i++) await clock.advance(5 * MIN);
  await engine.idle();

  expect(asked).toBe(4);
  expect(rows(engine.db)[0]).toMatchObject({ status: 'needs_human', needsHumanKind: 'workspace', needsHumanReason: 'could not list the worktrees of the clone of AshuLab/a after 4 attempts: git broke', prNumber: null });
  expect(rows(engine.db)[0]).toMatchObject({ needsHumanCode: 'epic.stop.worktreeListFailed', needsHumanParams: { repo: 'AshuLab/a', attempts: 4, error: 'git broke' } });
  expect(runner.tasks.map((t) => t.stage)).toEqual(['ship']);
});

test('last activity is written from the first output and then at most once every 10 s; stage start and last error follow the stage', async () => {
  github.ready = { 'AshuLab/a': ready(1) };
  let emit!: (stream: 'stdout' | 'stderr', chunk: string) => void;
  let finish!: (exit: 'failed' | 'ok') => void;
  runner.run = (task) => {
    runner.tasks.push(task);
    return {
      onSession() {},
      onOutput: (cb) => void (emit = cb),
      onEvent() {},
      done: new Promise((resolve) => (finish = (exit) => resolve(exit === 'failed' ? { exit, failure: { ...killedBy, kind: 'crashed', detail: 'exit code 1', exitCode: 1, signal: null } } : { exit }))),
      stop: async () => {},
    };
  };
  const engine = await start(1);
  await clock.advance(5 * MIN);
  const row = () => rows(engine.db)[0]!;
  expect(row()).toMatchObject({ stage: 'ship', stageStartedAt: 5 * MIN, lastActivityAt: null, lastError: null });

  emit('stdout', 'a\n');
  expect(row().lastActivityAt).toBe(5 * MIN);
  await clock.advance(9_999);
  emit('stdout', 'b\n');
  expect(row().lastActivityAt).toBe(5 * MIN);
  await clock.advance(1);
  emit('stderr', 'c');
  expect(row().lastActivityAt).toBe(5 * MIN + 10_000);
  expect(readFileSync(join(dir, 'engine', 'logs', 'executions', runner.tasks[0]!.executionId, 'stdout.log'), 'utf8')).toBe('a\nb\n'); // every chunk is logged, only the write is limited

  finish('failed');
  await vi.waitFor(() => expect(runner.tasks).toHaveLength(2)); // the retry
  expect(row()).toMatchObject({ lastError: 'the agent process ended with an error (crashed: exit code 1)', stage: 'ship', stageStartedAt: 5 * MIN });
});

test('an invalid result is a retried failure; importing the next result clears the last error and starts the review stage', async () => {
  github.ready = { 'AshuLab/a': ready(1) };
  pull(50);
  let attempt = 0;
  runner.behavior = (task) =>
    task.stage === 'ship' ? (++attempt === 1 ? { write: '{broken' } : { write: completed(task) }) : { exit: 'stopped' };
  const engine = await start(1);
  await clock.advance(5 * MIN);
  await engine.idle();
  expect(runner.tasks.map((t) => t.stage)).toEqual(['ship', 'ship', 'review']);
  expect(rows(engine.db)[0]).toMatchObject({ stage: 'review', stageStartedAt: 5 * MIN, lastError: null });
  expect(executionsOf(engine.db)[0]).toMatchObject({ status: 'invalid_result', failureKind: 'invalid_result', ...noProcess });
  expect(executionsOf(engine.db)[0]!.failureDetail).toBe(executionsOf(engine.db)[0]!.error);
});

// ship -> review (changes_requested up to round `asking`, then it stops) -> fix -> review ...
async function fixing(fix: (task: AgentTask) => Behavior, maxReviews = 5, asking = 1) {
  github.ready = { 'AshuLab/a': ready(1) };
  pull(50);
  runner.behavior = (task) =>
    task.stage === 'ship' ? { sessionId: 's-ship', write: completed(task) }
    : task.stage === 'review' ? task.context.round! > asking ? { exit: 'stopped' } : { write: result(task, { outcome: 'changes_requested', pr: { number: 50, headSha: SHA }, blockers: [{ title: `round ${task.context.round}` }] }) }
    : fix(task);
  const engine = await start(1, repos, 4, 3, maxReviews);
  await clock.advance(5 * MIN);
  await engine.idle();
  return engine;
}
const fixDone = (task: AgentTask, headSha = SHA) => ({ write: result(task, { outcome: 'completed', pr: { number: 50, headSha }, verification: { ci: 'absent', evidence: 'ok' } }) });

test('a fix whose head is not the current one goes to needs_human', async () => {
  const engine = await fixing((task) => {
    pull(50, { headSha: HEAD2 });
    return fixDone(task, SHA);
  });
  expect(rows(engine.db)[0]).toMatchObject({ status: 'needs_human' });
  expect(rows(engine.db)[0]!.needsHumanReason).toContain('head of PR #50');
  expect(runner.tasks.map((t) => t.stage)).toEqual(['ship', 'review', 'fix']);
});

// --- the observations pass ---

const observations = [{ id: 'o1', title: 'rename the helper', url: 'https://github.com/AshuLab/a/pull/50#discussion_r9' }, { title: 'typo in a comment' }];
const reviewerVerification = { ci: 'passed', evidence: 'pnpm test ok' } as const;
// ship -> review round 1 completed with `listed` observations -> the pass (`fix`) -> reviews of the next rounds answer with `later`.
async function passing(fix: (task: AgentTask) => Behavior, { listed = observations as object[] | undefined, later = (() => ({ exit: 'stopped' })) as (task: AgentTask) => Behavior, maxReviews = 5 } = {}) {
  github.ready = { 'AshuLab/a': ready(1) };
  pull(50);
  runner.behavior = (task) =>
    task.stage === 'ship' ? { sessionId: 's-ship', write: completed(task) }
    : task.stage === 'review' ? task.context.round === 1 ? { write: result(task, { outcome: 'completed', pr: { number: 50, headSha: SHA }, verification: reviewerVerification, ...(listed && { observations: listed }) }) } : later(task)
    : fix(task);
  const engine = await start(1, repos, 4, 3, maxReviews);
  await clock.advance(5 * MIN);
  await engine.idle();
  return engine;
}

test('with maxReviews 2 the review after a pass with a new head is the last one: observations there go to ready for test, changes_requested to a person', async () => {
  const commit = (task: AgentTask) => {
    pull(50, { headSha: HEAD2 });
    return fixDone(task, HEAD2);
  };
  const engine = await passing(commit, {
    maxReviews: 2,
    later: (task) => ({ write: result(task, { outcome: 'completed', pr: { number: 50, headSha: HEAD2 }, verification: { ci: 'passed', evidence: 'second look' }, observations: [{ title: 'one more' }] }) }),
  });
  expect(runner.tasks.map((t) => t.stage)).toEqual(['ship', 'review', 'fix', 'review']);
  expect(rows(engine.db)[0]).toMatchObject({ status: 'ready_for_test', round: 2, reviewedSha: HEAD2, verification: { ci: 'passed', evidence: 'second look' } });
});

test('a review completed with observations at the last round goes to ready for test without a pass', async () => {
  const engine = await passing(() => ({ exit: 'stopped' }), { maxReviews: 1 });
  expect(runner.tasks.map((t) => t.stage)).toEqual(['ship', 'review']);
  expect(rows(engine.db)[0]).toMatchObject({ status: 'ready_for_test', round: 1, reviewedSha: SHA, verification: reviewerVerification, observationsPassAt: null });
});

test('a review for a PR that no longer references the epic goes to needs_human', async () => {
  const engine = await reviewing((task) => {
    pull(50, { state: 'closed' });
    return { write: result(task, { outcome: 'completed', pr: { number: 50, headSha: SHA }, verification: { ci: 'passed', evidence: 'ok' } }) };
  });
  expect(rows(engine.db)[0]).toMatchObject({ status: 'needs_human', needsHumanReason: 'PR #50 is not open' });
  expect(rows(engine.db)[0]).toMatchObject({ needsHumanCode: 'epic.stop.pullRequestNotOpen', needsHumanParams: { pr: 50 } });
});

test('a reviewer workspace that cannot be prepared leaves the epic in needs_human', async () => {
  workspaces.prepareReviewer = async () => {
    throw new Error('checkout failed');
  };
  const engine = await reviewing(() => ({}));
  expect(rows(engine.db)[0]).toMatchObject({ status: 'needs_human', needsHumanKind: 'workspace', needsHumanReason: 'could not prepare the workspace: checkout failed' });
  expect(labelsOf(1)).toEqual(['carrier:status:needs-human']);
  expect(runner.tasks.map((t) => t.stage)).toEqual(['ship']); // no review run was spent
  expect(executionsOf(engine.db).map((e) => e.stage)).toEqual(['ship']);
});

test('a ready label that did not reach GitHub is retried on the next poll', async () => {
  github.ready = { 'AshuLab/a': ready(1) };
  pull(50);
  runner.behavior = (task) =>
    task.stage === 'ship' ? { write: completed(task) } : { write: result(task, { outcome: 'completed', pr: { number: 50, headSha: SHA }, verification: { ci: 'passed', evidence: 'ok' } }) };
  const engine = await start(1);
  const setLabels = github.setLabels.bind(github);
  github.setLabels = async (repo, issue, change) => {
    if (change.add.includes('carrier:status:ready-for-test')) throw new GitHubUnavailable('network', 'down');
    return setLabels(repo, issue, change);
  };
  await clock.advance(5 * MIN);
  await engine.idle();
  expect(rows(engine.db)[0]).toMatchObject({ status: 'ready_for_test', labelPending: true });

  github.setLabels = setLabels;
  await clock.advance(5 * MIN);
  expect(rows(engine.db)[0]).toMatchObject({ labelPending: false });
  expect(labelsOf(1)).toEqual(['carrier:status:ready-for-test']);
});

test('the reviewer receives the summaries of earlier review and fix turns, oldest first', async () => {
  github.ready = { 'AshuLab/a': ready(1) };
  pull(50);
  runner.behavior = (task) => {
    if (task.stage !== 'ship') return {};
    const db = dbs[0]!; // history left by turns before this review
    db.insert(executions).values([
      { executionId: 'e-fix', epicId: 1, stage: 'fix', resultPath: 'y', startedAt: 2 },
      { executionId: 'e-old', epicId: 1, stage: 'review', resultPath: 'x', startedAt: 1 },
    ]).run();
    db.insert(callerResults).values([
      { executionId: 'e-fix', outcome: 'completed', result: JSON.stringify({ summary: 'fixed' }) },
      { executionId: 'e-old', outcome: 'changes_requested', result: JSON.stringify({ summary: 'round one' }) },
    ]).run();
    return { write: completed(task) };
  };
  const engine = await start(1);
  await clock.advance(5 * MIN);
  await engine.idle();
  expect(reviewerTask().context.previousSummaries).toEqual(['round one', 'fixed']);
});

// The epic ends from outside: its final PR is merged or closed, or its issue is closed.
// idle() would wait forever for the hung reviewer, so wait for its launch instead.
async function reviewingHung() {
  github.ready = { 'AshuLab/a': ready(1) };
  pull(50);
  runner.behavior = (task) => (task.stage === 'ship' ? { write: completed(task) } : { sessionId: 's-r', exit: 'hang' });
  const engine = await start(1);
  await clock.advance(5 * MIN);
  await vi.waitFor(() => expect(runner.tasks.map((t) => t.stage)).toEqual(['ship', 'review']));
  return engine;
}

test('a merged epic has its worktrees and branches cleaned up once, and a failed clean-up is tried again at the next poll', async () => {
  const engine = await reviewingHung();
  const branch = rows(engine.db)[0]!.branch;
  workspaces.failCleanUp = new Error('git worktree remove failed');
  pull(50, { state: 'merged' });
  await clock.advance(5 * MIN);
  await engine.idle();
  expect(rows(engine.db)[0]).toMatchObject({ status: 'merged', cleanedAt: null }); // the failure blocks nothing

  workspaces.failCleanUp = null;
  await clock.advance(5 * MIN);
  await engine.idle();
  expect(workspaces.cleanedUp).toEqual([{ repo: 'AshuLab/a', epic: 1, branch }]);
  expect(rows(engine.db)[0]).toMatchObject({ status: 'merged', cleanedAt: 15 * MIN });

  await clock.advance(5 * MIN);
  await engine.idle();
  expect(workspaces.cleanedUp).toHaveLength(1);
});

test('a clean-up that kept a worktree or a branch still marks the epic as cleaned, so it does not repeat, and what was kept is an event of the epic', async () => {
  const engine = await reviewingHung();
  workspaces.kept = ['/w/epic', 'feat/f1/001-x'];
  pull(50, { state: 'merged' });
  await clock.advance(5 * MIN);
  await engine.idle();
  expect(rows(engine.db)[0]).toMatchObject({ status: 'merged', cleanedAt: 10 * MIN });
  expect(eventsOf(engine.db).filter((e) => e.type === 'cleanup_kept')).toMatchObject([{ epicId: 1, at: 10 * MIN, data: { kept: ['/w/epic', 'feat/f1/001-x'] } }]);
  // The same read as the events reply of the epic's last execution.
  const last = executionsOf(engine.db).at(-1)!;
  expect(eventsReplyOf(engine.db, last.executionId, 0, 100)?.events.filter((e) => e.kind === 'note' && e.text?.includes('kept'))).toMatchObject([{ at: 10 * MIN, text: expect.stringContaining('/w/epic, feat/f1/001-x') }]);

  await clock.advance(5 * MIN);
  await engine.idle();
  expect(workspaces.cleanedUp).toHaveLength(1);
  expect(eventsOf(engine.db).filter((e) => e.type === 'cleanup_kept')).toHaveLength(1);
  expect(eventsReplyOf(engine.db, last.executionId, 0, 100)?.events.filter((e) => e.text?.includes('clean-up'))).toHaveLength(1);
});

test.each(['needs_human'] as const)('a %s epic whose final PR is merged or whose issue is closed ends too', async (parked) => {
  const engine = await reviewingHung();
  engine.db.update(epics).set({ status: parked }).where(eq(epics.issue, 1)).run();
  pull(50, { state: 'merged' });
  await clock.advance(5 * MIN);
  await engine.idle();
  expect(rows(engine.db)[0]).toMatchObject({ status: 'merged', labelPending: false });

  engine.db.update(epics).set({ status: parked, cancelReason: null }).where(eq(epics.issue, 1)).run();
  pull(50, { state: 'open' });
  github.issue('AshuLab/a', 1).state = 'closed';
  await clock.advance(5 * MIN);
  await engine.idle();
  expect(rows(engine.db)[0]).toMatchObject({ status: 'cancelled', cancelKind: 'issue_closed', cancelReason: 'the epic issue was closed without merging' });
});

test('a final PR closed without merge cancels the epic with the reason and stops its executions', async () => {
  const engine = await reviewingHung();
  pull(50, { state: 'closed' });
  await clock.advance(5 * MIN);
  await engine.idle();

  expect(rows(engine.db)[0]).toMatchObject({ status: 'cancelled', cancelKind: 'pr_closed', cancelReason: 'the final PR #50 was closed without merging', finishedAt: 10 * MIN });
  expect(runner.stopped).toHaveLength(1);
  expect(labelsOf(1)).toEqual([]);
});

// --- an epic that ended outside Carrier is found with what the same poll read, and GitHub is asked only for what that poll did not bring ---

/** Epics parked in ready-for-test with a final PR, each listed as open and with its pull request block, as the poll reads them. */
async function parkedWithPullRequests(count: number, { listed = true }: { listed?: boolean } = {}) {
  const db = open();
  for (let n = 1; n <= count; n++) {
    seedEpic(db, n, { status: 'ready_for_test', stage: null, prNumber: 50 + n });
    pull(50 + n, {}, n);
    github.pullRequestBlocks[`AshuLab/a#${50 + n}`] = { number: 50 + n, url: `https://github.com/AshuLab/a/pull/${50 + n}`, draft: false, mergeState: 'CLEAN', reviewDecision: null, checks: null };
    github.issue('AshuLab/a', n).labels = ['solve:epic', 'carrier:status:ready-for-test'];
  }
  if (listed) github.openEpics = { 'AshuLab/a': Array.from({ length: count }, (_, i) => ({ issue: i + 1, slices: null })) };
  const engine = await start(0, [repos[0]!]);
  return { engine, getPullRequest: vi.spyOn(github, 'getPullRequest'), getIssue: vi.spyOn(github, 'getIssue') };
}

test('a final PR that the poll read as merged ends the epic with no other question', async () => {
  const { engine, getPullRequest } = await parkedWithPullRequests(2);
  pull(51, { state: 'merged' }, 1);
  await clock.advance(5 * MIN);
  await engine.idle();
  expect(rows(engine.db).map((r) => r.status)).toEqual(['merged', 'ready_for_test']);
  expect(getPullRequest).not.toHaveBeenCalled();
});

test('an epic that the poll did not list as open is asked about: closed ends it, and one that only lost its label stays', async () => {
  const { engine, getIssue } = await parkedWithPullRequests(2);
  github.openEpics = { 'AshuLab/a': [] }; // neither is listed: `solve:epic` came off one, the other was closed
  github.issue('AshuLab/a', 2).state = 'closed';
  await clock.advance(5 * MIN);
  await engine.idle();
  expect(rows(engine.db).map((r) => r.status)).toEqual(['ready_for_test', 'cancelled']);
  expect([...new Set(getIssue.mock.calls.map((c) => c[1]))].sort()).toEqual([1, 2]);
});

test('with the pull request read unavailable the final PR is asked about, as before', async () => {
  const { engine, getPullRequest } = await parkedWithPullRequests(1);
  github.pullRequestUnavailable = new GitHubUnavailable('network', 'down');
  pull(51, { state: 'merged' }, 1);
  await clock.advance(5 * MIN);
  await engine.idle();
  expect(getPullRequest).toHaveBeenCalledOnce();
  expect(rows(engine.db)[0]).toMatchObject({ status: 'merged' });
});

test('a closed epic issue cancels the epic even before it has a final PR', async () => {
  github.ready = { 'AshuLab/a': ready(1) };
  runner.behavior = () => ({ exit: 'hang' });
  const engine = await start(1);
  await clock.advance(5 * MIN);
  expect(rows(engine.db)[0]).toMatchObject({ status: 'running', stage: 'ship', prNumber: null });

  github.issue('AshuLab/a', 1).state = 'closed';
  await clock.advance(5 * MIN);
  await engine.idle();
  expect(rows(engine.db)[0]).toMatchObject({ status: 'cancelled', cancelKind: 'issue_closed', cancelReason: 'the epic issue was closed without merging', finishedAt: 10 * MIN });
  expect(runner.stopped).toHaveLength(1);
  expect(labelsOf(1)).toEqual([]);
});

test('a review result still waiting for GitHub is not imported once the epic was merged', async () => {
  const getPullRequest = github.getPullRequest.bind(github);
  const engine = await reviewing((task) => {
    github.getPullRequest = async () => {
      throw new GitHubUnavailable('network', 'down');
    };
    return { write: result(task, { outcome: 'completed', pr: { number: 50, headSha: SHA }, verification: { ci: 'passed', evidence: 'ok' } }) };
  });
  expect(rows(engine.db)[0]).toMatchObject({ status: 'running', stage: 'review' });

  github.getPullRequest = getPullRequest;
  pull(50, { state: 'merged' });
  await clock.advance(5 * MIN);
  await engine.idle();
  expect(rows(engine.db)[0]).toMatchObject({ status: 'merged', reviewedSha: null, needsHumanReason: null });
  expect(engine.db.select().from(callerResults).all().map((r) => r.outcome)).toEqual(['completed']); // only ship's
});

test('shutdown stops every active run without waiting for its stage, keeps the epics running and writes nothing to GitHub', async () => {
  github.ready = { 'AshuLab/a': ready(1, 2, 3) };
  runner.behavior = (task) => ({ sessionId: `s-${task.epic}`, exit: 'hang' });
  const engine = await start(2);
  await clock.advance(5 * MIN);
  const calls = github.calls;
  const labels = [labelsOf(1), labelsOf(2), labelsOf(3)].map((l) => [...l]);

  await engine.shutdown();

  expect(runner.stopped).toHaveLength(2);
  expect(executionsOf(engine.db).map((e) => [e.status, e.sessionId])).toEqual([['interrupted', 's-1'], ['interrupted', 's-2']]);
  expect(byStatus(engine.db, 'running')).toEqual([1, 2]);
  expect(byStatus(engine.db, 'queued')).toEqual([3]);

  // Nothing wakes up afterwards: no poll, no reservation, no GitHub call or label change.
  await clock.advance(20 * MIN);
  expect(github.calls).toBe(calls);
  expect(runner.tasks).toHaveLength(2);
  expect([labelsOf(1), labelsOf(2), labelsOf(3)]).toEqual(labels);
  expect(byStatus(engine.db, 'queued')).toEqual([3]);
});

// --- restart: reconcile and resume ---

const seedEpic = (db: Db, issue: number, extra: Partial<typeof epics.$inferInsert> = {}) =>
  db.insert(epics).values({ repo: 'AshuLab/a', issue, status: 'running', config: repos[0], stage: 'ship', startedAt: 0, ...extra }).run();
const seedExecution = (db: Db, executionId: string, epicId: number, extra: Partial<typeof executions.$inferInsert> = {}) =>
  db.insert(executions).values({ executionId, epicId, stage: 'ship', status: 'running', sessionId: `s-${executionId}`, resultPath: join(dir, `${executionId}.json`), startedAt: 0, ...extra }).run();
const statusOf = (db: Db, executionId: string) => db.select().from(executions).where(eq(executions.executionId, executionId)).get()!.status;
const eventTypes = (db: Db) => db.select().from(epicEvents).all().map((e) => e.type);

// A check can arrive while the start recovers (the control socket opens before the recovery): it must wait for that recovery, not run a second one.
async function startWhileRecovering() {
  const db = open();
  seedEpic(db, 1);
  seedExecution(db, 'e0', 1, { status: 'interrupted' });
  let open1!: () => void;
  const gate = new Promise<void>((resolve) => (open1 = resolve));
  workspaces.prepareAuthor = async (repo, epic) => (await gate, `/work/${repo}/${epic}/author`);
  runner.behavior = () => ({ exit: 'hang' });
  settings = { pollIntervalMs: 5 * MIN, labels: defaultLabels, maxConcurrentEpics: 1, maxExecutionHours: 4, maxExecutionRetries: 3, maxReviews: 5, maxLeadRounds: 3, autoResume: false, autoResumeMaxHours: 12 };
  watched = repos;
  const engine = createEngine({ db, github, clock, hostId: 'host', repos: () => watched, settings: () => settings, profileDeclared: () => true, runner, workspaces, quota: fakeQuota.read, places: enginePlacesOf(dir), pendingDir: join(dir, 'pending'), skills: new FakeSkills() });
  const started = engine.start();
  const checked = engine.pollNow();
  await settle();
  open1();
  await Promise.all([started, checked]);
  await settle();
  return engine;
}

test('a check asked while the start recovers shares that recovery: one agent per interrupted epic', async () => {
  const engine = await startWhileRecovering();
  expect(runner.tasks).toHaveLength(1);
  engine.stop();
});

test('a check asked while the start recovers leaves one chain of polls, not two', async () => {
  const engine = await startWhileRecovering();
  const before = github.calls;
  await clock.advance(5 * MIN);
  expect(github.calls - before).toBe(2 * repos.length); // two listings per repo for the interval: the epics and the issues to triage
  await clock.advance(5 * MIN);
  expect(github.calls - before).toBe(4 * repos.length);
  engine.stop();
});

test('a restart leaves alone a live agent this root never launched', async () => {
  const db = open();
  seedEpic(db, 1);
  seedExecution(db, 'e0', 1);
  runner.alive.add('e0');
  runner.alive.add('another-carriers-agent'); // marked like ours, found in the machine's process list, absent from this SQLite
  await start(1);
  expect(runner.stopped).toEqual(['e0']);
});

test('the recovery at start ignores the executions of an earlier attempt: its last one is not this stop', async () => {
  const db = open();
  seedEpic(db, 1, { stage: 'ship', startedAt: 10 * MIN }); // restarted: the stage was claimed and no execution inserted before the cut
  seedExecution(db, 'old', 1, { stage: 'ship', status: 'interrupted', startedAt: 5 * MIN });
  await start(1);
  expect(runner.tasks).toHaveLength(1);
  expect(runner.tasks[0]!.resumeSession).toBeUndefined(); // not the old execution continued
  expect(runner.tasks[0]!.context?.verifyStateFirst).toBeFalsy();
  expect(executionsOf(db).find((e) => e.executionId === 'old')!.status).toBe('interrupted');
});

test('a lost session starts a new one with the same profile and the context rebuilt from SQLite and GitHub, and leaves session_rebuilt', async () => {
  const db = open();
  seedEpic(db, 1, { stage: 'review', round: 2, prNumber: 50, prHeadSha: SHA });
  seedExecution(db, 'old', 1, { stage: 'review', status: 'finished' });
  db.insert(callerResults).values({ executionId: 'old', outcome: 'changes_requested', result: JSON.stringify({ summary: 'round 1 findings', blockers: [] }) }).run();
  seedExecution(db, 'e0', 1, { stage: 'review', status: 'interrupted' });
  pull(50, { headSha: HEAD2 }); // the author pushed while the review was cut
  runner.behavior = (task) => (task.resumeSession ? { exit: 'session_unavailable' } : { exit: 'hang' });

  const engine = await start(1);
  await vi.waitFor(() => expect(runner.tasks).toHaveLength(2));
  expect(runner.tasks[0]).toMatchObject({ resumeSession: 's-e0' });
  expect(runner.tasks[1]).toMatchObject({
    stage: 'review', profile: 'b', harness: 'codex', workspace: '/work/AshuLab/a/1/reviewer-50',
    context: { pr: { number: 50, headSha: HEAD2 }, round: 2, previousSummaries: ['round 1 findings'], verifyStateFirst: true },
  });
  expect(runner.tasks[1]!.resumeSession).toBeUndefined();
  expect(eventTypes(engine.db)).toEqual(['session_rebuilt']);
  expect(engine.db.select().from(epicEvents).get()!.data).toMatchObject({ stage: 'review', pr: { number: 50, headSha: HEAD2 } });
  expect(byStatus(engine.db, 'running')).toEqual([1]);
});

test('a requeued epic that has not launched yet is not stopped again by the usage limit of its old history', async () => {
  const db = open();
  seedEpic(db, 1, { stage: null });
  seedExecution(db, 'e0', 1, { status: 'failed', option: 'claude', failureKind: 'usage_limit', failureDetail: 'resets 12:40pm' });
  const engine = await start(1);
  expect(rows(engine.db)[0]).toMatchObject({ status: 'running', needsHumanKind: null });
});

test('a result the interrupted agent had written is imported exactly once and the agent is not launched again', async () => {
  const db = open();
  seedEpic(db, 1);
  seedExecution(db, 'e0', 1, { status: 'interrupted' });
  writeFileSync(join(dir, 'e0.json'), JSON.stringify({
    executionId: 'e0', repo: 'AshuLab/a', epic: 1, stage: 'ship', summary: 'done', outcome: 'completed', pr: { number: 50, headSha: SHA }, verification: { ci: 'absent', evidence: 'no CI' },
  }));
  pull(50);

  const first = await start(1);
  expect(runner.tasks.map((t) => t.stage)).toEqual(['review']); // the next stage, not ship again
  expect(first.db.select().from(callerResults).all().map((r) => r.executionId)).toEqual(['e0']);
  expect(rows(first.db)[0]).toMatchObject({ stage: 'review', round: 1, prNumber: 50 });
  first.stop();
  dbs.pop()!.$client.close();

  const second = await start(1); // restarting again imports nothing more
  expect(runner.tasks.map((t) => t.stage)).toEqual(['review', 'review']); // the interrupted review is resumed
  expect(second.db.select().from(callerResults).all()).toHaveLength(1);
});

test('a restart in the middle of the pass resumes the fix as a pass with the same observations', async () => {
  const db = open();
  seedEpic(db, 1, { stage: 'fix', round: 1, prNumber: 50, prHeadSha: SHA, workspace: '/w/epic', observationsPassAt: 1, reviewedSha: SHA });
  seedExecution(db, 'r1', 1, { stage: 'review', status: 'finished' });
  db.insert(callerResults).values({ executionId: 'r1', outcome: 'completed', result: JSON.stringify({ summary: 's', observations: [{ title: 'rename it' }] }) }).run();
  seedExecution(db, 'f1', 1, { stage: 'fix', status: 'interrupted', startedAt: 1 });
  await start(1);
  expect(runner.tasks).toHaveLength(1);
  expect(runner.tasks[0]).toMatchObject({ stage: 'fix', resumeSession: 's-f1', context: { observations: [{ title: 'rename it' }], round: 1, verifyStateFirst: true } });
  expect(runner.tasks[0]!.context.blockers).toBeUndefined();
});

// --- repo removed from the config ---

const githubRepoCalls = () => {
  const touched: string[] = [];
  for (const method of ['listOpenEpics', 'getIssue', 'getPullRequest', 'findPullRequest', 'setLabels', 'listLabels', 'createLabel'] as const) {
    const original = github[method].bind(github) as (repo: string, ...rest: unknown[]) => Promise<unknown>;
    (github as unknown as Record<string, unknown>)[method] = (repo: string, ...rest: unknown[]) => (touched.push(`${method} ${repo}`), original(repo, ...rest));
  }
  return touched;
};

test('a repo configured again resumes its epics where they were, except the ones that needed a person', async () => {
  const db = open();
  seedEpic(db, 1, { stage: 'review', round: 2, prNumber: 50, prHeadSha: SHA });
  seedExecution(db, 'e1', 1, { stage: 'review' });
  seedEpic(db, 2, { status: 'queued', stage: null, config: null, startedAt: null });
  seedEpic(db, 3, { status: 'needs_human', needsHumanReason: 'needs a decision' });
  seedEpic(db, 4, { status: 'queued', stage: null, config: null, startedAt: null });
  github.issues = { 'AshuLab/a#1': { state: 'open', labels: ['carrier:status:running'] }, 'AshuLab/a#3': { state: 'open', labels: ['carrier:status:needs-human'] } };
  runner.behavior = () => ({ exit: 'hang' });

  await (await start(2, [repos[1]!])).idle(); // the repo is gone
  expect(byStatus(db, 'repo_removed')).toEqual([1, 2, 3, 4]);
  expect(runner.tasks).toEqual([]);

  const engine = await start(2); // and back
  await clock.advance(5 * MIN);
  expect(byStatus(engine.db, 'needs_human')).toEqual([3]);
  expect(byStatus(engine.db, 'running')).toEqual([1, 2]); // 1 resumed, 2 reserved first in queue order
  expect(byStatus(engine.db, 'queued')).toEqual([4]);
  expect(runner.tasks[0]).toMatchObject({ epic: 1, stage: 'review', resumeSession: 's-e1', context: { verifyStateFirst: true, round: 2 } });
  expect(runner.tasks.map((t) => t.epic)).toEqual([1, 2]);
  expect(rows(engine.db).every((e) => e.removedFrom === null && e.removedReason === null)).toBe(true);
  expect(eventTypes(engine.db).filter((t) => t === 'repo_restored')).toHaveLength(4);
  expect(labelsOf(3)).toEqual(['carrier:status:needs-human']);
});

test('a repo removed while the author\'s workspace is prepared keeps its epic parked: no execution, no run, no label written after', async () => {
  github.ready = { 'AshuLab/a': ready(1) };
  let open!: () => void;
  const gate = new Promise<void>((resolve) => (open = resolve));
  workspaces.prepareAuthor = async (repo, epic) => (await gate, `/work/${repo}/${epic}/author`);
  const engine = await start(1);
  void clock.advance(5 * MIN);
  await vi.waitFor(() => expect(rows(engine.db)[0]).toMatchObject({ status: 'running', stage: 'ship' })); // claimed, waiting for the workspace
  const touched = githubRepoCalls();

  reload(engine, { repos: [repos[1]!] });
  open();
  await settle();
  await engine.idle();

  expect(rows(engine.db)[0]).toMatchObject({ status: 'repo_removed', removedFrom: 'running' });
  expect(runner.tasks).toEqual([]);
  expect(executionsOf(engine.db)).toEqual([]);
  expect(touched.filter((c) => c.endsWith('AshuLab/a'))).toEqual([]);
});

test('a repo removed while a finished run\'s result is being imported keeps its epic where it was, and adding it back imports the result', async () => {
  github.ready = { 'AshuLab/a': ready(1) };
  pull(50);
  let open!: () => void;
  const gate = new Promise<void>((resolve) => (open = resolve));
  const found = github.getPullRequest.bind(github);
  let asked = 0;
  github.getPullRequest = async (repo, number) => (asked++, await gate, found(repo, number));
  runner.behavior = (task) => (task.stage === 'ship' ? { write: completed(task) } : { exit: 'hang' });
  const engine = await start(1);
  void clock.advance(5 * MIN);
  await vi.waitFor(() => expect(asked).toBe(1)); // the ship run is done and GitHub is being asked about its PR

  reload(engine, { repos: [repos[1]!] });
  open();
  await settle();
  await engine.idle();

  expect(rows(engine.db)[0]).toMatchObject({ status: 'repo_removed', removedFrom: 'running', stage: 'ship', prNumber: null });
  expect(runner.tasks.map((t) => t.stage)).toEqual(['ship']); // no reviewer for a parked epic

  reload(engine, { repos });
  await vi.waitFor(() => expect(runner.tasks.map((t) => t.stage)).toEqual(['ship', 'review'])); // back: the result is imported once and the reviewer starts
  expect(rows(engine.db)[0]).toMatchObject({ status: 'running', stage: 'review', prNumber: 50 });
});

test('purges expired logs and sessions when the engine starts and every 24 hours after', async () => {
  const db = open();
  const old = db.insert(epics).values({ repo: 'AshuLab/a', issue: 1, status: 'merged', finishedAt: -30 * 24 * 60 * MIN }).returning().get();
  db.insert(executions).values({ executionId: 'x-old', epicId: old.id, stage: 'ship', sessionId: 's-old', resultPath: 'r', startedAt: 0 }).run();
  const logs = join(dir, 'engine', 'logs', 'executions', 'x-old');
  mkdirSync(logs, { recursive: true });
  const engine = createEngine({ db, github, clock, hostId: 'host', profileDeclared: () => true, repos: () => repos, settings: () => ({ pollIntervalMs: 5 * MIN, labels: defaultLabels, maxConcurrentEpics: 0, maxExecutionHours: 4, maxExecutionRetries: 3, maxReviews: 5, maxLeadRounds: 3, autoResume: false, autoResumeMaxHours: 12 }), runner, workspaces, quota: fakeQuota.read, places: enginePlacesOf(dir), pendingDir: join(dir, 'pending'), skills: new FakeSkills() });
  await engine.start();
  expect(existsSync(logs)).toBe(false);
  mkdirSync(logs, { recursive: true });
  await clock.advance(24 * 60 * MIN);
  expect(existsSync(logs)).toBe(false);
  engine.stop();
});

// --- Forge authentication errors ---

test('a second auth_failed stops only the running epics of that profile and their runs; other profiles go on and nothing is relaunched', async () => {
  const other = { author: { ...agents.author, profile: 'c' }, reviewer: { ...agents.reviewer, profile: 'd' } };
  const config = [{ name: 'AshuLab/a', agents }, { name: 'AshuLab/b', agents: other }];
  github.ready = { 'AshuLab/a': ready(1, 2), 'AshuLab/b': ready(3) };
  let release!: () => void;
  const bothRunning = new Promise<void>((resolve) => (release = resolve));
  runner.behavior = (task) => (task.epic === 1 ? { sessionId: 's-1', exit: 'auth_failed', when: bothRunning } : { exit: 'hang' });
  const engine = await start(3, config);
  await clock.advance(5 * MIN);
  await vi.waitFor(() => expect(runner.tasks).toHaveLength(3));
  release();
  await vi.waitFor(() => expect(byStatus(engine.db, 'needs_human')).toEqual([1, 2]));

  const [first, second, third] = rows(engine.db);
  expect(first).toMatchObject({ issue: 1, status: 'needs_human', needsHumanKind: 'auth', needsHumanReason: 'authentication error for profile a', finishedAt: 5 * MIN, labelPending: false });
  expect(first).toMatchObject({ needsHumanCode: 'epic.stop.auth', needsHumanParams: { profile: 'a', detail: '' } });
  expect(second).toMatchObject({ issue: 2, status: 'needs_human', needsHumanReason: 'authentication error for profile a' });
  expect(third).toMatchObject({ issue: 3, status: 'running' });
  expect(labelsOf(1)).toEqual(['carrier:status:needs-human']);
  expect(labelsOf(2)).toEqual(['carrier:status:needs-human']);
  expect(labelsOf(3, 'AshuLab/b')).toEqual(['carrier:status:running']);
  // The run of epic 2 was stopped, the one of epic 3 was not.
  const taskOf = (epic: number) => runner.tasks.find((t) => t.epic === epic)!;
  expect(runner.stopped).toEqual([taskOf(2).executionId]);
  expect(executionsOf(engine.db).map((e) => [e.epicId, e.status])).toEqual([[1, 'failed'], [2, 'interrupted'], [3, 'running'], [1, 'failed']]);
  // The first signal was retried (and failed the same way); nothing is relaunched after the stop, nor under another profile.
  await clock.advance(10 * MIN);
  expect(runner.tasks.map((t) => [t.epic, t.profile])).toEqual([[1, 'a'], [2, 'a'], [3, 'c'], [1, 'a']]);
});

test('a second auth_failed of the reviewer profile stops the epic in review', async () => {
  const engine = await reviewing(() => ({ exit: 'auth_failed' }));
  expect(rows(engine.db)[0]).toMatchObject({ status: 'needs_human', needsHumanReason: 'authentication error for profile b' });
  expect(runner.tasks.map((t) => t.profile)).toEqual(['a', 'b', 'b']); // the first signal was retried
});

// ADR 0050: the first authentication signal of a profile is a technical failure that retries; the second stops the profile.
const authFailure = (detail: string): AgentFailure => ({ kind: 'auth', detail, exitCode: null, signal: null, hostFreeMemMb: null, hostLoad: null });
const notLoggedIn = 'Not logged in · Please run /login';
const runsOf = (epic: number) => runner.tasks.filter((t) => t.epic === epic);

// The profile `x` in the roles that are not the author's, to see the rule across roles (ADR 0050, ADR 0048).
const asX = (agent: object) => ({ ...agent, profile: 'x' });

test('a second signal of a profile stops, with the kind auth, the running epics that use it in an extra reviewer or in the lead and their runs, and leaves the others alone', async () => {
  const configs = [
    { name: 'AshuLab/a', agents: { ...agents, extraReviewers: [asX(extraReviewer)] } },
    { name: 'AshuLab/b', agents: { ...agents, leadReviewer: asX({ option: 'o', harness: 'claude', model: 'm' }) } },
    { name: 'AshuLab/c', agents },
  ] as EffectiveRepoConfig[];
  github.ready = { 'AshuLab/a': ready(1), 'AshuLab/b': ready(2), 'AshuLab/c': ready(3) };
  pull(50);
  let secondLaunched!: () => void;
  const second = new Promise<void>((resolve) => (secondLaunched = resolve));
  runner.behavior = (task) => {
    if (task.epic === 1 && task.stage === 'ship') return { write: completed(task) };
    if (task.reviewer === 'seguridad-api') return { exit: 'auth_failed', failure: authFailure(notLoggedIn), when: second }; // the first signal retries, the second stops
    if (task.epic === 2) secondLaunched();
    return { exit: 'hang' };
  };
  const engine = await start(3, configs);
  await clock.advance(5 * MIN);
  await vi.waitFor(() => expect(rows(engine.db).map((e) => e.status)).toEqual(['needs_human', 'needs_human', 'running']));
  await vi.waitFor(() => expect(rows(engine.db).map((e) => e.labelPending)).toEqual([false, false, false]));
  await vi.waitFor(() => expect(runner.stopped).toHaveLength(2));

  const reason = `authentication error for profile x: ${notLoggedIn}`;
  expect(rows(engine.db)).toMatchObject([
    { status: 'needs_human', needsHumanKind: 'auth', needsHumanReason: reason, labelPending: false },
    { status: 'needs_human', needsHumanKind: 'auth', needsHumanReason: reason, labelPending: false },
    { status: 'running' },
  ]);
  expect(runsOf(1).map((t) => t.reviewer)).toEqual([undefined, 'reviewer', 'seguridad-api', 'seguridad-api']);
  const running = (epic: number) => runsOf(epic).filter((t) => t.reviewer !== 'seguridad-api').map((t) => t.executionId);
  expect(new Set(runner.stopped)).toEqual(new Set([...running(1).slice(1), ...running(2)])); // the epic that has the profile only in the lead stops its author, the third epic's run goes on
  expect(runsOf(3)).toHaveLength(1);
});

test('the stop of a profile that several slots of one epic use leaves the epic in needs-human once with one reason, and the memory of the signal goes only with all its runs', async () => {
  const config = twoReviewers({ agents: { author: agents.author, reviewer: asX(agents.reviewer), extraReviewers: [asX(extraReviewer)] } as EffectiveRepoConfig['agents'] });
  github.ready = { 'AshuLab/a': ready(1) };
  pull(50);
  const { when, open } = lateOpen();
  let stopped = false;
  runner.behavior = (task) => {
    if (task.stage === 'ship') return { write: completed(task) };
    if (stopped) return task.reviewer === 'reviewer' && runsOf(1).filter((t) => t.reviewer === 'reviewer').length === 3 ? { exit: 'auth_failed', failure: authFailure(notLoggedIn) } : { exit: 'hang' };
    return { exit: 'auth_failed', failure: authFailure(notLoggedIn), when }; // both slots signal in the same turn: a first one and a second one
  };
  const engine = await start(1, [config]);
  await clock.advance(5 * MIN);
  await vi.waitFor(() => expect(runner.tasks.filter((t) => t.stage === 'review')).toHaveLength(2));
  open();
  await vi.waitFor(() => expect(byStatus(engine.db, 'needs_human')).toEqual([1]));
  await engine.idle();

  expect(rows(engine.db)[0]).toMatchObject({ status: 'needs_human', needsHumanKind: 'auth', needsHumanReason: `authentication error for profile x: ${notLoggedIn}` });
  expect(labelsOf(1)).toEqual(['carrier:status:needs-human']);
  expect(executionsOf(engine.db).filter((e) => e.status === 'running')).toEqual([]);

  // Forgotten with every run stopped: another epic of the profile gets the retry of a first signal.
  const other = { name: 'AshuLab/b', agents: { ...agents, author: asX(agents.author) } } as EffectiveRepoConfig;
  watched = [config, other];
  github.ready = { 'AshuLab/b': ready(2) };
  runner.behavior = (task) => (task.epic === 2 && runsOf(2).length === 1 ? { exit: 'auth_failed', failure: authFailure(notLoggedIn) } : { exit: 'hang' });
  await clock.advance(5 * MIN);
  await vi.waitFor(() => expect(runsOf(2)).toHaveLength(2));
  expect(rows(engine.db).map((e) => e.status)).toEqual(['needs_human', 'running']);
});

test('the reason an authentication stop keeps is redacted like the other reasons', async () => {
  github.ready = { 'AshuLab/a': ready(1) };
  runner.behavior = () => ({ exit: 'auth_failed', failure: authFailure('rejected token ghp_abcDEF123456 for the account') });
  const engine = await start(1);
  await clock.advance(5 * MIN);
  await vi.waitFor(() => expect(byStatus(engine.db, 'needs_human')).toEqual([1]));
  expect(rows(engine.db)[0]?.needsHumanReason).toBe('authentication error for profile a: rejected token [redacted] for the account');
});

test('an AuthError of the orchestrator profile suspends every GitHub operation, keeps queue and state, and the next cycle that works resumes them', async () => {
  github.ready = { 'AshuLab/a': ready(1, 2) };
  const error = new AuthError('a');
  // Epic 1 ends technically with a result written while the profile fails: label and PR check must wait.
  pull(50);
  runner.behavior = (task) => {
    github.authError = error;
    return { sessionId: 's', write: completed(task) };
  };
  const engine = await start(1);
  await clock.advance(5 * MIN);
  await engine.idle();
  expect(engine.error).toBe(error);
  expect(executionsOf(engine.db)[0]).toMatchObject({ status: 'finished' });
  expect(rows(engine.db)[0]).toMatchObject({ issue: 1, status: 'running', stage: 'ship', prNumber: null });
  expect(ids(engine)).toEqual(['AshuLab/a#2']);

  // From now on only the poll's probe reaches the port, one call per cycle, and nothing else changes.
  const attempts = github.attempts;
  for (let i = 1; i <= 3; i++) {
    await clock.advance(5 * MIN);
    await engine.idle();
    expect(github.attempts).toBe(attempts + i);
    expect(engine.error).toBe(error);
  }
  expect(ids(engine)).toEqual(['AshuLab/a#2']);
  expect(rows(engine.db)[0]).toMatchObject({ status: 'running', stage: 'ship' });
  expect(runner.tasks).toHaveLength(1);

  github.authError = null;
  runner.behavior = () => ({ exit: 'hang' });
  await clock.advance(5 * MIN);
  await vi.waitFor(() => expect(runner.tasks).toHaveLength(2));
  expect(engine.error).toBeNull();
  expect(rows(engine.db)[0]).toMatchObject({ issue: 1, status: 'running', stage: 'review', prNumber: 50 });
  expect(runner.tasks.map((t) => [t.epic, t.stage, t.profile])).toEqual([[1, 'ship', 'a'], [1, 'review', 'b']]);
});

test('a label change that cannot reach GitHub because the orchestrator profile fails waits and is applied once it works', async () => {
  github.ready = { 'AshuLab/a': ready(1) };
  runner.behavior = () => {
    github.authError = new AuthError('a');
    return { exit: 'timed_out' };
  };
  const engine = await start(1);
  await clock.advance(5 * MIN);
  await engine.idle();
  expect(rows(engine.db)[0]).toMatchObject({ status: 'needs_human', labelPending: true });
  expect(labelsOf(1)).toEqual(['carrier:status:running']);

  const attempts = github.attempts;
  await clock.advance(5 * MIN);
  expect(github.attempts).toBe(attempts + 1);
  expect(labelsOf(1)).toEqual(['carrier:status:running']);

  github.authError = null;
  await clock.advance(5 * MIN);
  expect(rows(engine.db)[0]).toMatchObject({ status: 'needs_human', labelPending: false });
  expect(labelsOf(1)).toEqual(['carrier:status:needs-human']);
});

test('pollNow polls at once and the interval counts from then; a poll that is already running is not doubled', async () => {
  const engine = await start();
  await clock.advance(2 * MIN);
  const calls = github.calls;
  await Promise.all([engine.pollNow(), engine.pollNow()]);
  expect(github.calls).toBeGreaterThan(calls); // it polled now, not in 3 minutes
  const after = github.calls;
  await clock.advance(5 * MIN - 1);
  expect(github.calls).toBe(after); // the timer was re-armed from the manual poll
  await clock.advance(1);
  expect(github.calls).toBeGreaterThan(after);
});

test('paused: new epics are queued but not reserved, running ones go on, and resuming starts them at once', async () => {
  github.ready = { 'AshuLab/a': ready(1, 2), 'AshuLab/b': [] };
  const engine = await start(1);
  await clock.advance(5 * MIN);
  expect(byStatus(engine.db, 'running')).toEqual([1]);
  await engine.setPaused(true);
  expect(engine.paused).toBe(true);
  github.ready = { 'AshuLab/a': ready(1, 2, 3), 'AshuLab/b': [] };
  await clock.advance(5 * MIN);
  expect(byStatus(engine.db, 'running')).toEqual([1]); // the one that was running still is
  expect(byStatus(engine.db, 'queued')).toEqual([2, 3]); // queued, not started, even with GitHub polled
  await engine.setPaused(false);
  expect(engine.paused).toBe(false);
});

// --- slices: a cache of GitHub (ADR 0008) ---

const slice = (number: number, extra: Partial<EpicSlice> = {}): EpicSlice => ({ number, title: `Slice ${number}`, state: 'ready', blockedBy: [], assignee: null, prNumber: null, prState: null, prMergedAt: null, closedAt: null, ...extra });
const cached = (db: Db) => db.select().from(epicSlices).all().map((r) => `${r.epicId}:${r.number}:${r.state}@${r.readAt}`);

// Epic 1 running (its author is cut, so it stays so), epic 2 queued behind it.
async function runningWithSlices() {
  github.ready = { 'AshuLab/a': ready(1, 2) };
  github.slices = { 'AshuLab/a#1': { slices: [slice(10, { state: 'closed', closedAt: 1000 }), slice(11, { state: 'waiting', blockedBy: [12] })] }, 'AshuLab/a#2': { slices: [slice(20)] } };
  runner.behavior = () => ({ exit: 'stopped' });
  const engine = await start(1);
  await clock.advance(5 * MIN); // registers and reserves epic 1, reading its slices as it starts
  return engine;
}

// --- slices: read again when the agent changes them, and every minute as a net ---

const claim = 'gh issue edit 10 --add-assignee @me';
// Epic 1 running with an agent that hangs, epic 2 queued; the clock is 10 s past the poll that started it, outside the window of its first read.
async function working() {
  github.ready = { 'AshuLab/a': ready(1, 2) };
  github.slices = { 'AshuLab/a#1': { slices: [slice(10)] } };
  const engine = await start(1);
  await clock.advance(5 * MIN);
  await clock.advance(10_000);
  github.sliceReads.length = 0;
  const executionId = runner.tasks[0]!.executionId;
  const run = (callId: string, command: string, status: 'ok' | 'err' | null = 'ok') => {
    runner.emit(executionId, [{ kind: 'tool_start', callId, tool: 'Bash', arg: command }]);
    if (status) runner.emit(executionId, [{ kind: 'tool_end', callId, tool: 'Bash', status }]);
  };
  const states = () => cached(engine.db).map((r) => r.split('@')[0]);
  return { engine, run, states };
}
const settle = () => new Promise((resolve) => setTimeout(resolve, 0));

test('a burst of commands reads at most once every ten seconds and the last read sees the last change', async () => {
  const { run, states } = await working();
  run('c1', claim);
  await settle();
  expect(github.sliceReads).toHaveLength(1);
  github.slices['AshuLab/a#1'] = { slices: [slice(10, { state: 'in_progress' })] };
  run('c2', 'gh pr create');
  github.slices['AshuLab/a#1'] = { slices: [slice(10, { state: 'closed', closedAt: 1 })] };
  run('c3', 'gh pr merge 5');
  await settle();
  await clock.advance(9_999);
  expect(github.sliceReads).toHaveLength(1);
  await clock.advance(1);
  expect(github.sliceReads).toHaveLength(2); // one read for the two, at the end of the window
  expect(states()).toEqual(['1:10:closed']);
});

test('a failing read after a command keeps the last rows', async () => {
  const { run, states } = await working();
  const before = states();
  github.slicesUnavailable = new GitHubUnavailable('network', 'down');
  github.slices['AshuLab/a#1'] = { slices: [slice(99)] };
  run('c1', claim);
  await settle();
  expect(github.sliceReads).toEqual(['AshuLab/a#1']);
  expect(states()).toEqual(before);
});

// --- the pull request block: a cache of GitHub ---

const block = (extra: Partial<PullRequestBlock> = {}): PullRequestBlock => ({ number: 50, url: 'https://github.com/AshuLab/a/pull/50', draft: false, mergeState: 'CLEAN', reviewDecision: null, checks: { passing: 3, failing: 0, pending: 0 }, ...extra });
const cachedPr = (db: Db, issue: number) => db.select({ pr: epics.pr }).from(epics).where(eq(epics.issue, issue)).get()?.pr;

test('a failing pull request read keeps the last block and the poll goes on', async () => {
  const engine = await runningWithSlices();
  engine.db.update(epics).set({ prNumber: 50 }).where(eq(epics.issue, 1)).run();
  github.pullRequestBlocks['AshuLab/a#50'] = block();
  await clock.advance(5 * MIN);

  github.pullRequestUnavailable = new GitHubUnavailable('network', 'down');
  github.pullRequestBlocks['AshuLab/a#50'] = block({ draft: true });
  await clock.advance(5 * MIN);
  expect(cachedPr(engine.db, 1)).toMatchObject(block());
  expect(engine.error).toBeNull();

  github.pullRequestUnavailable = null;
  await clock.advance(5 * MIN);
  expect(cachedPr(engine.db, 1)).toMatchObject(block({ draft: true }));
});

test('a finished epic with a pull request and no cached block is read once; one that has a block is never read', async () => {
  const engine = await runningWithSlices();
  engine.db.update(epics).set({ status: 'merged', prNumber: 50 }).where(eq(epics.issue, 1)).run();
  github.pullRequestBlocks['AshuLab/a#50'] = block();
  await clock.advance(5 * MIN);
  expect(github.pullRequestReads).toEqual(['AshuLab/a#50']);
  expect(cachedPr(engine.db, 1)).toMatchObject(block());

  github.pullRequestBlocks['AshuLab/a#50'] = block({ draft: true });
  await clock.advance(5 * MIN);
  expect(github.pullRequestReads).toEqual(['AshuLab/a#50']);
  expect(cachedPr(engine.db, 1)).toMatchObject(block());
});

// --- the pull request read when something changes it, not only by the poll ---

// Epic 1 running with a pull request whose block the poll has read and whose events GitHub sends.
async function workingWithPr() {
  const at = await working();
  at.engine.db.update(epics).set({ prNumber: 50 }).where(eq(epics.issue, 1)).run();
  github.pullRequestBlocks['AshuLab/a#50'] = block();
  await clock.advance(5 * MIN);
  await clock.advance(10_000);
  github.pullRequestReads.length = 0;
  return at;
}

test('what GitHub says of the pull request, a command of the agent and a person looking each read it at once, a burst once per window', async () => {
  const { engine, run } = await workingWithPr();
  github.pullRequestBlocks['AshuLab/a#50'] = block({ checks: { passing: 2, failing: 1, pending: 0 } });
  github.watches.get('AshuLab/a#50')!.onChange();
  await settle();
  expect(cachedPr(engine.db, 1)).toMatchObject(block({ checks: { passing: 2, failing: 1, pending: 0 } }));

  run('c1', 'git push');
  engine.refreshEpic('AshuLab/a', 1);
  await settle();
  expect(github.pullRequestReads).toHaveLength(1);
  github.pullRequestBlocks['AshuLab/a#50'] = block({ draft: true });
  await clock.advance(10_000);
  await settle();
  expect(github.pullRequestReads).toHaveLength(2);
  expect(cachedPr(engine.db, 1)).toMatchObject(block({ draft: true }));

  await clock.advance(10_000);
  run('c2', 'git push');
  await settle();
  await clock.advance(10_000);
  engine.refreshEpic('AshuLab/a', 1);
  await settle();
  expect(github.pullRequestReads).toHaveLength(4);
  engine.refreshEpic('AshuLab/a', 99); // unknown: nothing to read
});

test('a pull request whose conflicts GitHub has not worked out yet is read twice more, not for ever', async () => {
  const { engine } = await workingWithPr();
  github.pullRequestBlocks['AshuLab/a#50'] = block({ mergeState: 'UNKNOWN' });
  github.watches.get('AshuLab/a#50')!.onChange();
  await settle();
  expect(cachedPr(engine.db, 1)).toMatchObject({ mergeState: 'UNKNOWN', state: 'open', readAt: clock.now() });
  await clock.advance(10_000);
  await settle();
  await clock.advance(10_000);
  await settle();
  await clock.advance(30_000);
  await settle();
  expect(github.pullRequestReads).toHaveLength(3);
});

test('a pull request merged on GitHub ends its epic when GitHub says so, and is not watched any more', async () => {
  const { engine } = await workingWithPr();
  github.pulls['AshuLab/a#50'] = { state: 'merged', body: '', headSha: 'x' };
  github.watches.get('AshuLab/a#50')!.onChange();
  await vi.waitFor(() => expect(rows(engine.db)[0]!.status).toBe('merged'));
  await vi.waitFor(() => expect(github.watches.has('AshuLab/a#50')).toBe(false));
});

test('a pull request closed on GitHub is left to the poll: one opened again a moment later keeps its epic', async () => {
  const { engine } = await workingWithPr();
  github.pulls['AshuLab/a#50'] = { state: 'closed', body: '', headSha: 'x' };
  github.watches.get('AshuLab/a#50')!.onChange();
  await settle();
  expect(cachedPr(engine.db, 1)).toMatchObject({ state: 'closed' });
  expect(rows(engine.db)[0]!.status).toBe('running');
  github.pulls['AshuLab/a#50'] = { state: 'open', body: '', headSha: 'x' };
  await clock.advance(5 * MIN);
  expect(rows(engine.db)[0]!.status).toBe('running');
});

test('under a rate limit no event reads before the time GitHub gave, and then one read says it', async () => {
  const { engine } = await workingWithPr();
  github.pullRequestUnavailable = new GitHubUnavailable('rate_limited', 'HTTP 403', 60_000);
  const { onChange } = github.watches.get('AshuLab/a#50')!;
  onChange();
  await settle();
  github.pullRequestUnavailable = null;
  for (let i = 0; i < 5; i++) {
    onChange();
    await clock.advance(10_000);
    await settle();
  }
  expect(github.pullRequestReads).toHaveLength(1);
  github.pullRequestBlocks['AshuLab/a#50'] = block({ draft: true });
  await clock.advance(10_000);
  await settle();
  expect(github.pullRequestReads).toHaveLength(2);
  expect(cachedPr(engine.db, 1)).toMatchObject({ draft: true });
});

test('a watch that ends is tried again at the next poll, and a stop ends them all', async () => {
  const { engine } = await workingWithPr();
  const { onEnd } = github.watches.get('AshuLab/a#50')!;
  github.watches.clear();
  onEnd('unknown command "event" for "gh"');
  expect(github.watches.size).toBe(0);
  await clock.advance(5 * MIN);
  expect([...github.watches.keys()]).toEqual(['AshuLab/a#50']);
  await engine.shutdown();
  expect(github.watches.size).toBe(0);
});

test('an engine that starts again listens at once to the pull request of an epic the last run left', async () => {
  const { engine } = await workingWithPr();
  await engine.shutdown();
  expect(github.watches.size).toBe(0);
  await start(1);
  expect([...github.watches.keys()]).toEqual(['AshuLab/a#50']);
});

// --- the review threads of the pull request: read with the block, a cache of GitHub ---

const thread = (id: string, extra: Partial<ReviewThread> = {}): ReviewThread => ({ id, path: 'src/a.ts', line: 3, resolved: false, outdated: false, author: 'someone', bot: false, firstLine: `Thread ${id}`, commentCount: 1, url: `https://github.com/AshuLab/a/pull/50#discussion_${id}`, ...extra });
const storedThreads = (db: Db, issue: number) =>
  db.select({ id: epicReviewThreads.id, firstLine: epicReviewThreads.firstLine, readAt: epicReviewThreads.readAt, truncated: epicReviewThreads.truncated })
    .from(epicReviewThreads).innerJoin(epics, eq(epics.id, epicReviewThreads.epicId)).where(eq(epics.issue, issue)).orderBy(epicReviewThreads.position).all()
    .map((r) => `${r.id}:${r.firstLine}@${r.readAt}${r.truncated ? ':truncated' : ''}`);

test('a failing read keeps the previous threads; a pull request GitHub does not know leaves them as they were', async () => {
  const engine = await runningWithSlices();
  engine.db.update(epics).set({ prNumber: 50 }).where(eq(epics.issue, 1)).run();
  github.pullRequestBlocks['AshuLab/a#50'] = block();
  github.reviewThreads['AshuLab/a#50'] = { threads: [thread('a')] };
  await clock.advance(5 * MIN);
  const before = storedThreads(engine.db, 1);
  expect(before).toHaveLength(1);

  github.pullRequestUnavailable = new GitHubUnavailable('network', 'down');
  github.reviewThreads['AshuLab/a#50'] = { threads: [thread('b')] };
  await clock.advance(5 * MIN);
  expect(storedThreads(engine.db, 1)).toEqual(before);
  expect(engine.error).toBeNull();

  github.pullRequestUnavailable = null;
  delete github.pullRequestBlocks['AshuLab/a#50'];
  await clock.advance(5 * MIN);
  expect(storedThreads(engine.db, 1)).toEqual(before);
  expect(cachedPr(engine.db, 1)).toMatchObject(block());

  github.pullRequestBlocks['AshuLab/a#50'] = block();
  await clock.advance(5 * MIN);
  expect(storedThreads(engine.db, 1)).toEqual([`b:Thread b@${25 * MIN}`]);
});

test('a finished epic with a pull request and no cached block gets its threads from one read; one that has a block is not read again', async () => {
  const engine = await runningWithSlices();
  engine.db.update(epics).set({ status: 'merged', prNumber: 50 }).where(eq(epics.issue, 1)).run();
  github.pullRequestBlocks['AshuLab/a#50'] = block();
  github.reviewThreads['AshuLab/a#50'] = { threads: [thread('a')] };
  await clock.advance(5 * MIN);
  expect(storedThreads(engine.db, 1)).toEqual([`a:Thread a@${10 * MIN}`]);

  github.reviewThreads['AshuLab/a#50'] = { threads: [thread('b')] };
  await clock.advance(5 * MIN);
  expect(github.pullRequestReads).toEqual(['AshuLab/a#50']);
  expect(storedThreads(engine.db, 1)).toEqual([`a:Thread a@${10 * MIN}`]);
});

// An epic that stopped in needs_human; the next ship hangs, so a restart is seen while it runs.
async function stoppedEpic() {
  github.ready = { 'AshuLab/a': ready(1) };
  runner.behavior = (task) => ({ write: result(task, { outcome: 'needs_human', reason: 'the CI is red' }) });
  const engine = await start(1);
  await clock.advance(5 * MIN);
  await engine.idle();
  expect(rows(engine.db)[0]).toMatchObject({ status: 'needs_human' });
  runner.behavior = () => ({ exit: 'hang' });
  return engine;
}
const flush = () => new Promise<void>((resolve) => setImmediate(resolve));
// the code each reason of a refusal carries ([ADR 0055](../../docs/adr/design/0055-a-refusal-carries-a-code-and-its-parameters-and-its-english-words-are-the-fallback.md)): `refusal` checks it beside the words
const codeOf: Record<ResumeRefusal | RecoverRefusal, string> = {
  'side needs a disagreement': 'resume.sideNeedsDisagreement',
  'side takes no stage': 'resume.sideTakesNoStage',
  'not stopped on quota': 'resume.notOnQuota',
  'quota time unknown': 'resume.quotaTimeUnknown',
  stopping: 'resume.stopping',
  'saved while stopping': 'resume.savedWhileStopping',
  'saved, did not restart': 'resume.savedNotRestarted',
  'shutting down': 'resume.shuttingDown',
  'unknown epic': 'epic.unknown',
  'github unavailable': 'github.unavailable',
  'not stopped': 'resume.notStopped',
  'did not restart': 'resume.didNotRestart',
  'unknown option': 'resume.optionUnknown',
  'no such role': 'resume.roleUnknown',
  'no such extra reviewer': 'resume.extraReviewerUnknown',
  'answer file not accepted': 'resume.answerFileRefused',
  'answer file too large': 'resume.answerFileTooLarge',
  'reviewers without a key': 'resume.reviewersWithoutKey',
  'no pull request': 'resume.noPullRequest',
  'pull request not open': 'resume.pullRequestNotOpen',
  'pull request head changed': 'resume.pullRequestHeadChanged',
  'extra rounds need a stage': 'resume.extraRoundsNeedStage',
  'extra rounds need a review limit': 'resume.extraRoundsNeedReviewLimit',
  'not shipped yet': 'resume.notShippedYet',
  'taken by another host': 'resume.takenByAnotherHost',
  'not running': 'recover.notRunning',
  'agent alive': 'recover.agentAlive',
  'not started': 'recover.notStarted',
  'nothing to recover': 'recover.nothingToRecover',
  'engine unavailable': 'recover.engineUnavailable',
};
const refusal = (promise: Promise<void>, params: object = {}) => promise.then(() => null, (e: ResumeRefused | RecoverRefused) => {
  expect(e.code).toBe(codeOf[e.reason]);
  expect(e.params).toEqual(params);
  return e.reason;
});

test('resumeEpic on an epic the engine does not know is refused as unknown epic', async () => {
  const engine = await start(1);
  expect(await refusal(engine.resumeEpic('AshuLab/a', 9))).toBe('unknown epic');
  expect(github.issues).toEqual({});
});

test.each(['merged', 'cancelled'] as const)('resumeEpic on an epic that is %s is refused as not stopped and touches nothing', async (status) => {
  github.ready = { 'AshuLab/a': ready(1) };
  const engine = await start(0);
  await clock.advance(5 * MIN);
  engine.db.update(epics).set({ status }).run();
  const before = github.issue('AshuLab/a', 1).labels.slice();
  expect(await refusal(engine.resumeEpic('AshuLab/a', 1))).toBe('not stopped');
  expect(labelsOf(1)).toEqual(before);
});

test('resumeEpic with GitHub failing is refused as github unavailable and the epic stays stopped', async () => {
  const engine = await stoppedEpic();
  github.setLabelsUnavailable = new GitHubUnavailable('network', 'down');
  expect(await refusal(engine.resumeEpic('AshuLab/a', 1))).toBe('github unavailable');
  github.setLabelsUnavailable = null;
  expect(rows(engine.db)[0]).toMatchObject({ status: 'needs_human', needsHumanReason: 'the CI is red' });
  expect(labelsOf(1)).toEqual(['carrier:status:needs-human']);
  github.authError = new AuthError('orchestrator');
  expect(await refusal(engine.resumeEpic('AshuLab/a', 1))).toBe('github unavailable');
});

test('a resume asked while the start recovers waits for it up to thirty seconds, and a longer one is refused before the label goes on', async () => {
  const db = open();
  seedEpic(db, 1);
  seedExecution(db, 'e0', 1, { status: 'interrupted' });
  seedEpic(db, 2, { status: 'needs_human' });
  let open1!: () => void;
  const gate = new Promise<void>((resolve) => (open1 = resolve));
  workspaces.prepareAuthor = async (repo, epic) => (await gate, `/work/${repo}/${epic}/author`);
  runner.behavior = () => ({ exit: 'hang' });
  github.ready = { 'AshuLab/a': ready(2) };
  settings = { pollIntervalMs: 5 * MIN, labels: defaultLabels, maxConcurrentEpics: 2, maxExecutionHours: 4, maxExecutionRetries: 3, maxReviews: 5, maxLeadRounds: 3, autoResume: false, autoResumeMaxHours: 12 };
  watched = repos;
  const engine = createEngine({ db, github, clock, hostId: 'host', repos: () => watched, settings: () => settings, profileDeclared: () => true, runner, workspaces, quota: fakeQuota.read, places: enginePlacesOf(dir), pendingDir: join(dir, 'pending'), skills: new FakeSkills() });
  const setLabels = vi.spyOn(github, 'setLabels');
  const started = engine.start();
  const refused = refusal(engine.resumeEpic('AshuLab/a', 2));
  await flush();
  await clock.advance(30_000); // the recovery is still going: the client would give up soon, so the resume says so now
  expect(await refused).toBe('did not restart');
  expect(setLabels).not.toHaveBeenCalledWith('AshuLab/a', 2, expect.anything()); // nothing was changed
  expect(rows(db).find((r) => r.issue === 2)).toMatchObject({ status: 'needs_human' });

  open1();
  await started;
  const resumed = engine.resumeEpic('AshuLab/a', 2); // the recovery is over: it has its own thirty seconds
  await flush();
  await clock.advance(1000);
  await resumed;
  expect(rows(db).find((r) => r.issue === 2)).toMatchObject({ status: 'running' });
  engine.stop();
});

test('an answer that was stored and did not restart the epic is told apart from a resume that stored nothing', async () => {
  const engine = await stoppedEpic();
  github.openEpicsUnavailable = new GitHubUnavailable('network', 'down');
  const resumed = refusal(engine.resumeEpic('AshuLab/a', 1, { answer: { text: 'this' } }));
  await flush();
  await clock.advance(30_000);
  expect(await resumed).toBe('saved, did not restart');
  expect(labelsOf(1)).toContain('solve:ready');
  engine.stop();
});

test('resumeEpic on an epic that has not restarted thirty seconds after the label answers did not restart and leaves the label on', async () => {
  const engine = await stoppedEpic();
  github.openEpicsUnavailable = new GitHubUnavailable('network', 'down'); // the label goes on, the check cannot read
  const resumed = refusal(engine.resumeEpic('AshuLab/a', 1));
  await flush();
  await clock.advance(29_000);
  expect(rows(engine.db)[0]).toMatchObject({ status: 'needs_human' });
  let answered = false;
  void resumed.then(() => (answered = true));
  await flush();
  expect(answered).toBe(false);
  await clock.advance(1000);
  expect(await resumed).toBe('did not restart');
  expect(labelsOf(1)).toContain('solve:ready');
  expect(rows(engine.db)[0]).toMatchObject({ status: 'needs_human' });

  // the next check takes it
  github.openEpicsUnavailable = null;
  await clock.advance(5 * MIN);
  expect(rows(engine.db)[0]).toMatchObject({ status: 'running', stage: 'ship' });
});

test('resumeEpic while a check is already running does not start a second one and answers when that one restarts the epic', async () => {
  const engine = await stoppedEpic();
  let release: () => void = () => {};
  const gate = new Promise<void>((resolve) => (release = resolve));
  const listing = github.listOpenEpics.bind(github);
  let listed = 0;
  github.listOpenEpics = async (repo, label) => {
    listed++;
    await gate;
    return listing(repo, label);
  };
  void engine.pollNow(); // the timer's poll, held on its first read
  await flush();
  github.issue('AshuLab/a', 1).labels = []; // as if the label had not been there yet
  const resumed = engine.resumeEpic('AshuLab/a', 1);
  await flush();
  release();
  await flush();
  await clock.advance(1000);
  await resumed;
  expect(listed).toBe(4); // two per repo of the single poll that ran
  expect(rows(engine.db)[0]).toMatchObject({ status: 'running', stage: 'ship' });
});


// --- the choice of agent options ---

const claudeOption = { harness: 'claude' as const, model: 'opus', provider: 'ollama' as const };
const codexOption = { harness: 'codex' as const, model: 'gpt', configDir: '/cfg/codex' };
const choosing = (options: NonNullable<EffectiveRepoConfig['options']> = { claude: claudeOption, codex: codexOption }): EffectiveRepoConfig[] => [
  { name: 'AshuLab/a', options, providers: options as any, agents: { author: { profile: 'a', option: 'claude', ...claudeOption }, reviewer: { profile: 'b', option: 'codex', ...codexOption } } },
];

// --- resumeEpic on the options chosen ---

// An epic with two options that stopped in needs_human with its author on codex, which wrote session s-1; the next ship hangs.
async function stoppedOnCodex() {
  github.ready = { 'AshuLab/a': ready(1) };
  pull(50);
  runner.behavior = (task) => ({ sessionId: 's-1', write: result(task, { outcome: 'needs_human', reason: 'the CI is red' }) });
  const [repo] = choosing();
  const engine = await start(1, [{ ...repo!, agents: { ...repo!.agents, author: { profile: 'a', option: 'codex', ...codexOption } } }]);
  await clock.advance(5 * MIN);
  await engine.idle();
  expect(rows(engine.db)[0]).toMatchObject({ status: 'needs_human', authorOption: 'codex', reviewerOption: 'codex' });
  runner.behavior = () => ({ exit: 'hang' });
  return engine;
}
async function restartWith(engine: Awaited<ReturnType<typeof stoppedOnCodex>>, chosen: { author?: string; reviewer?: string }) {
  const resumed = engine.resumeEpic('AshuLab/a', 1, chosen);
  await flush();
  await clock.advance(1000);
  await resumed;
}

test('a GitHub error reading the pull request while restarting on another option leaves the epic unstarted, and the poll starts the epic on the chosen option once GitHub answers', async () => {
  const engine = await stoppedOnCodex();
  const find = github.findPullRequest.bind(github);
  let failures = 1;
  github.findPullRequest = async (...args) => {
    if (failures-- > 0) throw new GitHubUnavailable('network', 'down');
    return find(...args);
  };
  await restartWith(engine, { author: 'claude' });
  expect(runner.tasks).toHaveLength(1);
  expect(rows(engine.db)[0]).toMatchObject({ status: 'running', stage: null, authorOption: 'claude' });

  await clock.advance(5 * MIN);
  expect(runner.tasks).toHaveLength(2);
  expect(runner.tasks[1]).toMatchObject({ stage: 'ship', option: 'claude', context: { pr: { number: 50, headSha: SHA } } });
  expect(runner.tasks[1]!.resumeSession).toBeUndefined();
  expect(rows(engine.db)[0]).toMatchObject({ status: 'running', stage: 'ship', authorOption: 'claude' });
  expect(eventTypes(engine.db)).toEqual(['resumed', 'session_rebuilt']);
});

test('a resumeEpic that ends as did not restart forgets its choice: the epic restarted by a later check starts at once on its roles', async () => {
  const engine = await stoppedOnCodex();
  github.openEpicsUnavailable = new GitHubUnavailable('network', 'down'); // the label goes on, the check cannot read
  const resumed = refusal(engine.resumeEpic('AshuLab/a', 1, { author: 'claude' }));
  await flush();
  await clock.advance(30_000);
  expect(await resumed).toBe('did not restart');

  github.openEpicsUnavailable = null;
  await clock.advance(5 * MIN);
  expect(rows(engine.db)[0]).toMatchObject({ status: 'running', stage: 'ship', authorOption: 'codex' });
  expect(runner.tasks).toHaveLength(2);
});

test('resumeEpic with an option that is not declared is refused and changes nothing', async () => {
  const engine = await stoppedOnCodex();
  const before = rows(engine.db);
  const labels = labelsOf(1).slice();
  expect(await refusal(engine.resumeEpic('AshuLab/a', 1, { author: 'nope' }))).toBe('unknown option');
  expect(await refusal(engine.resumeEpic('AshuLab/a', 1, { author: 'claude', reviewer: 'nope' }))).toBe('unknown option');
  expect(rows(engine.db)).toEqual(before);
  expect(labelsOf(1)).toEqual(labels);
});

// An epic with two extra reviewers and a lead, every role on codex.
const everyRole = (lead = true): EffectiveRepoConfig[] => {
  const on = (profile: string) => ({ profile, option: 'codex', ...codexOption });
  const dflt = { review: { name: 'code-review', named: false }, publish: null };
  const [base] = choosing();
  return [{ ...base!, agents: { author: on('a'), reviewer: on('b'), extraReviewers: [{ key: 'seguridad-api', name: 'Seguridad API', type: 'security', ...on('c'), skills: dflt }, { key: 'usabilidad', name: 'Usabilidad', type: 'ux', ...on('d'), skills: dflt }], ...(lead && { leadReviewer: on('e') }) } as unknown as EffectiveRepoConfig['agents'] }];
};

test('resumeEpic with an option for an extra reviewer and the lead runs that slot on it, records it in the event and keeps every other role of the epic', async () => {
  const engine = await start(1, everyRole());
  stoppedAt(engine.db, 'review', { config: everyRole()[0], authorOption: 'codex', reviewerOption: 'codex' });
  runner.behavior = () => ({ exit: 'stopped' }); // each reviewer is launched, so the whole round is seen
  const resumed = engine.resumeEpic('AshuLab/a', 1, { from: 'review', extraReviewers: { usabilidad: 'claude' }, lead: 'claude' });
  await flush();
  await clock.advance(1000);
  await resumed;

  const { agents } = rows(engine.db)[0]!.config!;
  expect([agents.author.option, agents.reviewer.option, ...agents.extraReviewers!.map((r) => r.option), agents.leadReviewer?.option]).toEqual(['codex', 'codex', 'codex', 'claude', 'claude']);
  expect(agents.extraReviewers!.map((r) => r.profile)).toEqual(['c', 'd']); // the profile of each role is its own
  expect(agents.leadReviewer).toMatchObject({ profile: 'e', harness: 'claude', model: 'opus' });
  await vi.waitFor(() => expect(runner.tasks.map((t) => [t.reviewer, t.option])).toEqual([['reviewer', 'codex'], ['seguridad-api', 'codex'], ['usabilidad', 'claude']]));
  expect(eventsOf(engine.db).filter((e) => e.type === 'resumed').map((e) => e.data)).toEqual([{ from: 'review', by: 'command', options: { 'usabilidad': 'claude', lead: 'claude' } }]);
});

test('resumeEpic refuses a slot the epic does not have and an option the repo does not declare, for each extra role, and changes nothing', async () => {
  const engine = await start(1, everyRole(false));
  stoppedAt(engine.db, 'review', { config: everyRole(false)[0] });
  const before = rows(engine.db);
  expect(await refusal(engine.resumeEpic('AshuLab/a', 1, { extraReviewers: { rendimiento: 'claude' } }), { key: 'rendimiento' })).toBe('no such extra reviewer'); // the epic has two, keyed seguridad-api and usabilidad
  expect(await refusal(engine.resumeEpic('AshuLab/a', 1, { lead: 'claude' }))).toBe('no such role');
  expect(await refusal(engine.resumeEpic('AshuLab/a', 1, { extraReviewers: { 'seguridad-api': 'nope' } }))).toBe('unknown option');
  expect(await refusal(engine.resumeEpic('AshuLab/a', 1, { extraReviewers: { 'seguridad-api': 'claude' }, lead: 'nope' }))).toBe('unknown option'); // the name is checked first
  expect(rows(engine.db)).toEqual(before);
  expect(runner.tasks).toEqual([]);
});

test('resumeEpic refuses an epic saved with extra reviewers that have no key, naming the cause, and changes nothing: the epic has to be started again', async () => {
  const keyless = everyRole()[0]!;
  keyless.agents.extraReviewers = keyless.agents.extraReviewers!.map(({ key: _key, name: _name, type: _type, ...rest }) => rest as ExtraReviewer);
  const engine = await start(1, everyRole());
  stoppedAt(engine.db, 'review', { config: keyless });
  const before = rows(engine.db);
  expect(await refusal(engine.resumeEpic('AshuLab/a', 1, { from: 'review' }))).toBe('reviewers without a key');
  expect(rows(engine.db)).toEqual(before);
  expect(runner.tasks).toEqual([]);
});

// --- Reload ---

const reload = (engine: { reload: (swap: () => void) => void }, { repos: next, ...change }: Partial<EngineSettings> & { repos?: EffectiveRepoConfig[] }) =>
  engine.reload(() => {
    settings = { ...settings, ...change };
    if (next) watched = next;
  });

test('a reload that is refused leaves every setting as it was, rethrows the problem and checks nothing', async () => {
  const engine = await start(2);
  const before = settings;
  expect(() => engine.reload(() => { throw new ReloadRefused('config.invalid', 'Invalid config /c.json:\n  limits.maxReviews: Too small'); })).toThrow('limits.maxReviews');
  expect(settings).toBe(before);
  await clock.advance(5 * MIN - 1);
  expect(github.calls).toBe(0); // no check was asked for, and the timer is the one it was
});

test('idleMinutes reaches the run as milliseconds; a reload applies it to the next run only, and absent it no run has one', async () => {
  github.ready = { 'AshuLab/a': ready(1, 2, 3) };
  const engine = await start(1);
  await clock.advance(5 * MIN);
  reload(engine, { idleMinutes: 45, maxConcurrentEpics: 2 });
  await vi.waitFor(() => expect(runner.tasks).toHaveLength(2));
  reload(engine, { idleMinutes: undefined, maxConcurrentEpics: 3 });
  await vi.waitFor(() => expect(runner.tasks).toHaveLength(3));
  expect(runner.tasks.map((t) => [t.epic, t.idleMs])).toEqual([[1, undefined], [2, 45 * MIN], [3, undefined]]);
});

test('a process the watchdog killed is retried as a technical failure, resuming its session', async () => {
  github.ready = { 'AshuLab/a': ready(1) };
  const idleKill = { kind: 'killed' as const, detail: 'no output for 2700 seconds', exitCode: null, signal: 'SIGTERM', hostFreeMemMb: 1, hostLoad: 1 };
  runner.behavior = (task) => (task.resumeSession ? { exit: 'hang' } : { sessionId: 's-1', exit: 'failed', failure: idleKill });
  const engine = await start(1);
  reload(engine, { idleMinutes: 45 });
  await clock.advance(5 * MIN);
  await vi.waitFor(() => expect(runner.tasks).toHaveLength(2));
  expect(runner.tasks[0]!.idleMs).toBe(45 * MIN);
  expect(runner.tasks[1]).toMatchObject({ resumeSession: 's-1', idleMs: 45 * MIN });
  expect(executionsOf(engine.db)[0]).toMatchObject({ status: 'failed', failureKind: 'killed', failureDetail: 'no output for 2700 seconds' });
});

test('a timeout names the limit the run started with, not the one in force when it ended', async () => {
  github.ready = { 'AshuLab/a': ready(1) };
  let end!: () => void;
  runner.behavior = () => ({ sessionId: 's-1', exit: 'timed_out', when: new Promise<void>((resolve) => (end = resolve)) });
  const engine = await start(1);
  await clock.advance(5 * MIN);
  await vi.waitFor(() => expect(runner.tasks).toHaveLength(1));
  reload(engine, { maxExecutionHours: 9 });
  end();
  await engine.idle();
  expect(executionsOf(engine.db)[0]).toMatchObject({ status: 'timed_out', failureDetail: 'exceeded 4 h' });
});

// --- Profiles that a reload removes ---

test('a profile removed while a running epic names it fails the next run naming it and stops the epic in needs_human; putting it back and restarting runs it', async () => {
  github.ready = { 'AshuLab/a': ready(1) };
  const declared = new Set(['a', 'b']); // what the credentials of the real runner look up: a missing profile is auth_failed
  let release!: () => void;
  const firstRunEnds = new Promise<void>((resolve) => (release = resolve));
  declaredProfile = (name) => declared.has(name);
  runner.behavior = (task) => (declared.has(task.profile) ? (runner.tasks.length === 1 ? { exit: 'failed', when: firstRunEnds } : { exit: 'hang' }) : { exit: 'auth_failed' });
  const engine = await start(1);
  await clock.advance(5 * MIN);
  await vi.waitFor(() => expect(runner.tasks).toHaveLength(1));

  declared.delete('a'); // the reload
  release();
  await vi.waitFor(() => expect(rows(engine.db)[0]).toMatchObject({ status: 'needs_human', needsHumanKind: 'auth', needsHumanReason: 'profile a was removed from the configuration: put it back, then restart the epic' }));
  expect(runner.tasks.map((t) => t.profile)).toEqual(['a', 'a']); // the retry was the run that failed, not another profile
  expect(labelsOf(1)).toEqual(['carrier:status:needs-human']);

  declared.add('a');
  const resumed = engine.resumeEpic('AshuLab/a', 1);
  await flush();
  await clock.advance(1000);
  await resumed;
  expect(rows(engine.db)[0]).toMatchObject({ status: 'running', stage: 'ship', needsHumanReason: null });
  expect(runner.tasks).toHaveLength(3);
});

test('a profile removed by a reload stops the epic whose run fails for it and not the other epics of that profile, whose runs go on', async () => {
  github.ready = { 'AshuLab/a': ready(1, 2) };
  const declared = new Set(['a', 'b']);
  declaredProfile = (name) => declared.has(name);
  let release!: () => void;
  const firstRunEnds = new Promise<void>((resolve) => (release = resolve));
  runner.behavior = (task) => {
    if (!declared.has(task.profile)) return { exit: 'auth_failed' };
    return task.epic === 1 && runner.tasks.filter((t) => t.epic === 1).length === 1 ? { exit: 'failed', when: firstRunEnds } : { exit: 'hang' };
  };
  const engine = await start(2);
  await clock.advance(5 * MIN);
  await vi.waitFor(() => expect(runner.tasks).toHaveLength(2));

  declared.delete('a'); // the reload
  release();
  await vi.waitFor(() => expect(byStatus(engine.db, 'needs_human')).toEqual([1]));
  await settle();
  expect(rows(engine.db).find((e) => e.issue === 1)).toMatchObject({ needsHumanKind: 'auth', needsHumanReason: 'profile a was removed from the configuration: put it back, then restart the epic' });
  expect(rows(engine.db).find((e) => e.issue === 1)).toMatchObject({ needsHumanCode: 'epic.stop.authProfileRemoved', needsHumanParams: { profile: 'a' } });
  expect(byStatus(engine.db, 'running')).toEqual([2]); // its run has the token it started with
  expect(runner.stopped).toEqual([]);
});

// --- Repos, roles and accounts that a reload changes ---

test('a repo removed by a reload parks its epics and stops its run without touching GitHub for it; added back, they resume where they were', async () => {
  github.ready = { 'AshuLab/a': ready(1), 'AshuLab/b': ready(2) };
  const engine = await start(2);
  await clock.advance(5 * MIN);
  github.ready = { 'AshuLab/a': ready(1, 4), 'AshuLab/b': ready(2) };
  await clock.advance(5 * MIN); // the slots are full: a#4 waits
  expect(byStatus(engine.db, 'running').sort()).toEqual([1, 2]);
  expect(ids(engine)).toEqual(['AshuLab/a#4']);
  const stopRun = executionsOf(engine.db).find((e) => e.epicId === rows(engine.db).find((r) => r.repo === 'AshuLab/a' && r.issue === 1)!.id)!.executionId;
  const touched = githubRepoCalls();

  reload(engine, { repos: [repos[1]!] });
  await vi.waitFor(() => expect(touched).toContain('listOpenEpics AshuLab/b')); // the check the reload asked for
  await vi.waitFor(() => expect(statusOf(engine.db, stopRun)).toBe('interrupted'));
  await settle();

  expect(rows(engine.db).map((e) => [e.repo, e.issue, e.status, e.removedFrom])).toEqual([
    ['AshuLab/a', 1, 'repo_removed', 'running'],
    ['AshuLab/b', 2, 'running', null],
    ['AshuLab/a', 4, 'repo_removed', 'queued'],
  ]);
  expect(runner.stopped).toEqual([stopRun]); // only the run of the removed repo
  expect(touched.filter((c) => c.endsWith('AshuLab/a'))).toEqual([]);
  expect(runner.tasks).toHaveLength(2);

  reload(engine, { repos });
  await vi.waitFor(() => expect(runner.tasks).toHaveLength(3));
  expect(byStatus(engine.db, 'running').sort()).toEqual([1, 2]); // a#1 resumed on its stage, a#4 queued again behind the limit
  expect(ids(engine)).toEqual(['AshuLab/a#4']);
  expect(runner.tasks[2]).toMatchObject({ repo: 'AshuLab/a', epic: 1, stage: 'ship', context: { verifyStateFirst: true } });
  expect(eventTypes(engine.db).filter((t) => t === 'repo_restored')).toHaveLength(2);
});

test('a restart checks the account names against the accounts of the reload, not the ones the engine started with', async () => {
  const engine = await stoppedOnCodex();
  const [repo] = choosing();
  reload(engine, { repos: [{ ...repo!, options: { codex: codexOption }, providers: { codex: codexOption } as any }] });
  expect(await refusal(engine.resumeEpic('AshuLab/a', 1, { author: 'claude' }))).toBe('unknown option');
});

// --- A reload on a live engine: what the second review found ---

test('a poll that fails in a way nobody planned is logged and the next one is still armed', async () => {
  const db = open();
  seedEpic(db, 1, { status: 'needs_human', prNumber: 50 });
  const engine = await start(0);
  let asked = 0;
  github.getPullRequest = async () => {
    asked++;
    throw new Error('boom');
  };
  await clock.advance(5 * MIN);
  expect(asked).toBe(1); // stopEnded failed in the middle of the cycle
  await clock.advance(5 * MIN);
  expect(asked).toBe(2);
  expect(engine.nextPollAt).toBe(15 * MIN);
});

test('a repo removed and added back before the stop of its run has ended continues the epic once the run has, and launches it once', async () => {
  github.ready = { 'AshuLab/a': ready(1) };
  let stopEnds!: () => void;
  const slowStop = new Promise<void>((resolve) => (stopEnds = resolve));
  const run = runner.run.bind(runner);
  runner.run = (task) => {
    const started = run(task);
    const stop = started.stop;
    started.stop = async () => (await slowStop, stop()); // the process takes its time to die
    return started;
  };
  const engine = await start(1);
  await clock.advance(5 * MIN);
  expect(runner.tasks).toHaveLength(1);

  reload(engine, { repos: [repos[1]!] });
  reload(engine, { repos }); // back at once: the run has not ended
  await settle();
  expect(runner.tasks).toHaveLength(1); // nothing to continue from yet
  expect(rows(engine.db)[0]).toMatchObject({ status: 'running', stage: 'ship' });

  stopEnds();
  await vi.waitFor(() => expect(runner.tasks).toHaveLength(2));
  await settle();
  expect(runner.tasks).toHaveLength(2);
  expect(runner.tasks[1]).toMatchObject({ epic: 1, stage: 'ship', context: { verifyStateFirst: true } });
  expect(executionsOf(engine.db).map((e) => e.status)).toEqual(['interrupted', 'running']);
});

test('a repo removed and added back while the reviewer\'s workspace is prepared launches the reviewer once', async () => {
  github.ready = { 'AshuLab/a': ready(1) };
  pull(50);
  let open!: () => void;
  const gate = new Promise<void>((resolve) => (open = resolve));
  let prepared = 0;
  workspaces.prepareReviewer = async (repo, epic, pr) => (prepared++, await gate, { path: `/work/${repo}/${epic}/reviewer-${pr}`, commit: SHA });
  runner.behavior = (task) => (task.stage === 'ship' ? { write: completed(task) } : { exit: 'hang' });
  const engine = await start(1);
  await clock.advance(5 * MIN);
  await vi.waitFor(() => expect(prepared).toBe(1)); // the reviewer waits for its workspace

  reload(engine, { repos: [repos[1]!] });
  reload(engine, { repos });
  await vi.waitFor(() => expect(prepared).toBe(2)); // the restore launched the stage again, as it found it
  open();
  await vi.waitFor(() => expect(runner.tasks.filter((t) => t.stage === 'review')).toHaveLength(1));
  await settle();

  expect(runner.tasks.filter((t) => t.stage === 'review')).toHaveLength(1);
  expect(executionsOf(engine.db).filter((e) => e.stage === 'review')).toHaveLength(1);
});

test('an epic a reload restores while a recovery is waiting is recovered by the check that follows, not lost', async () => {
  const db = open();
  seedEpic(db, 1, { repo: 'AshuLab/b', status: 'repo_removed', removedFrom: 'running', removedReason: 'x' });
  seedExecution(db, 'e1', 1, { status: 'interrupted' });
  seedEpic(db, 2);
  seedExecution(db, 'e2', 2, { status: 'interrupted' });
  const listActive = runner.listActive.bind(runner);
  runner.listActive = async () => {
    throw new GitHubUnavailable('network', 'down'); // the recovery of the start fails: the first check does it again
  };
  const engine = await start(2, [repos[0]!]);
  runner.listActive = listActive;
  let open2!: () => void;
  const gate = new Promise<void>((resolve) => (open2 = resolve));
  workspaces.prepareAuthor = async (repo, epic) => (await gate, `/work/${repo}/${epic}/author`);
  runner.behavior = () => ({ exit: 'hang' });
  void clock.advance(5 * MIN); // the check recovers epic 2 and waits for its workspace

  await vi.waitFor(() => expect(runner.listActive).toBe(listActive));
  await settle();
  reload(engine, { repos }); // epic 1's repo comes back while that recovery is awaiting
  open2();
  await vi.waitFor(() => expect(runner.tasks.map((t) => t.epic).sort()).toEqual([1, 2]));
});

// --- A reload on a live engine: what the third review found ---

test('a repo GitHub refuses in the middle of the cycle fails its own check; the other repos still settle and start in that same cycle', async () => {
  const db = open();
  seedEpic(db, 1, { repo: 'AshuLab/b', status: 'needs_human', prNumber: 50 });
  github.ready = { 'AshuLab/a': ready(1) };
  const found = github.getPullRequest.bind(github);
  github.getPullRequest = async (repo, number) => {
    if (repo === 'AshuLab/b') throw new GitHubRejected('GitHub answered HTTP 404: Not Found');
    return found(repo, number);
  };
  runner.behavior = () => ({ exit: 'hang' });
  const engine = await start(1);
  await clock.advance(5 * MIN);
  await vi.waitFor(() => expect(runner.tasks.map((t) => t.repo)).toEqual(['AshuLab/a'])); // fillSlots ran after stopEnded failed for the other repo
  expect(engine.lastCheck('AshuLab/b')).toEqual({ at: 5 * MIN, ok: false, error: 'GitHub answered HTTP 404: Not Found' });
  expect(engine.lastCheck('AshuLab/a')).toEqual({ at: 5 * MIN, ok: true, error: null });
});

test('what is not GitHub refusing a repo still surfaces from the listing, and the next poll is armed all the same', async () => {
  github.ready = { 'AshuLab/a': ready(1) };
  const listed = github.listOpenEpics.bind(github);
  github.listOpenEpics = async (repo, label) => {
    if (repo === 'AshuLab/b') throw new Error('database is locked');
    return listed(repo, label);
  };
  const engine = await start(0);
  await clock.advance(5 * MIN);
  expect(engine.lastCheck('AshuLab/b')).toBeUndefined(); // not written off as that repo's failure
  expect(engine.nextPollAt).toBe(10 * MIN);
});

test('an epic whose pull request was merged while its repo was parked ends when the repo is back and is not launched first', async () => {
  github.ready = { 'AshuLab/a': ready(1) };
  pull(50);
  runner.behavior = (task) => (task.stage === 'ship' ? { write: completed(task) } : { exit: 'hang' });
  const engine = await start(1);
  await clock.advance(5 * MIN);
  await vi.waitFor(() => expect(rows(engine.db)[0]).toMatchObject({ stage: 'review' }));
  const reviewers = () => runner.tasks.filter((t) => t.stage === 'review').length;
  await vi.waitFor(() => expect(reviewers()).toBe(1));

  reload(engine, { repos: [repos[1]!] });
  await settle();
  await settle();
  const finalPr = rows(engine.db)[0]!.prNumber!;
  pull(finalPr, { state: 'merged' }); // merged by a person while Carrier did not watch the repo
  reload(engine, { repos });
  await vi.waitFor(() => expect(rows(engine.db)[0]).toMatchObject({ status: 'merged' }));
  await settle();

  expect(reviewers()).toBe(1); // the one that was running before; none was started for an epic that was already over
});

test('an epic a reload parks and restores after its own turn of a recovery is not dropped from the restore', async () => {
  const db = open();
  seedEpic(db, 1);
  seedExecution(db, 'e1', 1, { status: 'interrupted' });
  seedEpic(db, 2);
  seedExecution(db, 'e2', 2, { status: 'interrupted' });
  const listActive = runner.listActive.bind(runner);
  runner.listActive = async () => {
    throw new GitHubUnavailable('network', 'down'); // the recovery of the start fails: the first check does it again
  };
  const engine = await start(2, repos);
  runner.listActive = listActive;
  let open2!: () => void;
  const gate = new Promise<void>((resolve) => (open2 = resolve));
  workspaces.prepareAuthor = async (repo, epic) => (epic === 2 ? (await gate, `/work/${repo}/${epic}/author`) : `/work/${repo}/${epic}/author`);
  runner.behavior = () => ({ exit: 'hang' });
  void clock.advance(5 * MIN); // the check recovers epic 1 (its agent starts), then waits for epic 2's workspace
  await vi.waitFor(() => expect(runner.tasks.map((t) => t.epic)).toEqual([1]));

  reload(engine, { repos: [repos[1]!] }); // both epics are in AshuLab/a: parked, epic 1's agent stopped
  reload(engine, { repos }); // and back, while the recovery is still awaiting epic 2
  open2();
  await vi.waitFor(() => expect(runner.tasks.filter((t) => t.epic === 1).length).toBeGreaterThanOrEqual(2)); // epic 1 continued by the restore
  await settle();
  expect(rows(engine.db).map((e) => e.status)).toEqual(['running', 'running']);
  expect(runner.tasks.filter((t) => t.epic === 2)).toHaveLength(1); // and epic 2, which the recovery was waiting for, once
});

test('a slice read that waited for its window is not made once the repo has left the configuration', async () => {
  const { engine, run } = await working();
  run('c1', claim);
  await settle();
  expect(github.sliceReads).toHaveLength(1);
  run('c2', 'gh pr create'); // inside the window: it waits for its end
  reload(engine, { repos: [repos[1]!] });
  await clock.advance(10_000);
  await settle();
  expect(github.sliceReads).toHaveLength(1);
});

test('a retry whose repo left the configuration while GitHub was asked writes no event and launches nothing', async () => {
  github.ready = { 'AshuLab/a': ready(1) };
  let open!: () => void;
  const gate = new Promise<void>((resolve) => (open = resolve));
  const found = github.findPullRequest.bind(github);
  let asked = 0;
  github.findPullRequest = async (repo, issue) => (asked++, await gate, found(repo, issue));
  runner.behavior = () => ({ exit: 'failed' });
  const engine = await start(1);
  await clock.advance(5 * MIN);
  await vi.waitFor(() => expect(asked).toBe(1)); // the run failed and the retry asks GitHub what it left

  reload(engine, { repos: [repos[1]!] });
  open();
  await settle();
  await engine.idle();

  expect(eventTypes(engine.db)).not.toContain('execution_retried');
  expect(runner.tasks).toHaveLength(1);
  expect(rows(engine.db)[0]).toMatchObject({ status: 'repo_removed', removedFrom: 'running' });
});

test('an epic that ended on GitHub while its repo left the configuration stays parked', async () => {
  const db = open();
  seedEpic(db, 1, { status: 'needs_human', prNumber: 50 });
  pull(50, { state: 'merged' });
  const engine = await start(0);
  let release!: () => void;
  const gate = new Promise<void>((resolve) => (release = resolve));
  const found = github.getPullRequest.bind(github);
  let asked = 0;
  github.getPullRequest = async (repo, number) => (asked++, await gate, found(repo, number));
  void clock.advance(5 * MIN);
  await vi.waitFor(() => expect(asked).toBe(1)); // the poll asks whether its final PR was merged

  reload(engine, { repos: [repos[1]!] });
  release();
  await settle();
  await engine.idle();

  expect(rows(engine.db)[0]).toMatchObject({ status: 'repo_removed', removedFrom: 'needs_human' });
});

// --- A reload on a live engine: what the fourth review found ---

test('an epic restored in a repo GitHub refuses fails that repo\'s check only: the other repos still start in that cycle, and the epic is recovered once the repo answers', async () => {
  const db = open();
  const [a] = failoverRepos({ author: [{ provider: 'spare' }] });
  const failover = [a!, { ...a!, name: 'AshuLab/b' }];
  seedEpic(db, 1, { repo: 'AshuLab/b', status: 'repo_removed', removedFrom: 'running', removedReason: 'x', config: failover[1] });
  seedExecution(db, 'e1', 1, { status: 'failed', option: 'claude', failureKind: 'api_error', failureDetail: 'ECONNREFUSED' });
  github.ready = { 'AshuLab/a': ready(2) };
  const found = github.findPullRequest.bind(github);
  let refusing = true;
  github.findPullRequest = async (repo, issue) => {
    if (refusing && repo === 'AshuLab/b') throw new GitHubRejected('GitHub answered HTTP 404: Not Found');
    return found(repo, issue);
  };
  runner.behavior = () => ({ exit: 'hang' });
  const engine = await start(2, [failover[0]!]);
  reload(engine, { repos: failover }); // epic 1 comes back; recovering it asks GitHub about its pull request
  await vi.waitFor(() => expect(runner.tasks.map((t) => t.epic)).toEqual([2])); // fillSlots ran after the restore was refused
  expect(engine.lastCheck('AshuLab/b')).toMatchObject({ ok: false, error: 'GitHub answered HTTP 404: Not Found' });

  refusing = false;
  await clock.advance(5 * MIN);
  await vi.waitFor(() => expect(runner.tasks.map((t) => t.epic)).toEqual([2, 1])); // the restore was kept for this cycle, not dropped
});

test('an epic a reload restores while another launch of its first stage is preparing its workspace does not get a second author', async () => {
  const db = open();
  seedEpic(db, 2, { repo: 'AshuLab/b', status: 'repo_removed', removedFrom: 'running', removedReason: 'x', stage: null, labelPending: true });
  github.ready = { 'AshuLab/a': ready(1) };
  let ends!: () => void;
  runner.behavior = (task) => (task.epic === 1 ? { write: result(task, { outcome: 'needs_human', reason: 'stop' }), when: new Promise<void>((resolve) => (ends = resolve)) } : { exit: 'hang' });
  const engine = await start(1, [repos[0]!]);
  await clock.advance(5 * MIN);
  await vi.waitFor(() => expect(runner.tasks).toHaveLength(1));

  let release!: () => void;
  const listed = new Promise<void>((resolve) => (release = resolve));
  const list = github.listOpenEpics.bind(github);
  github.listOpenEpics = async (repo, label) => (await listed, list(repo, label));
  let openWorkspace!: () => void;
  const workspaceGate = new Promise<void>((resolve) => (openWorkspace = resolve));
  let prepared = 0;
  workspaces.prepareAuthor = async (repo, epic) => (epic === 2 && (prepared++, await workspaceGate), `/work/${repo}/${epic}/author`);
  reload(engine, { repos }); // epic 2 is back, running with no stage; the check that restores it waits for the listing
  ends(); // epic 1 ends: its slot is freed and the labels pass launches epic 2
  await vi.waitFor(() => expect(prepared).toBe(1));

  release(); // now the restore finds epic 2 with its stage claimed and no execution yet
  await settle();
  await settle();
  openWorkspace();
  await vi.waitFor(() => expect(runner.tasks.filter((t) => t.epic === 2)).toHaveLength(1));
  await settle();
  expect(prepared).toBe(1);
  expect(runner.tasks.filter((t) => t.epic === 2)).toHaveLength(1);
});

test('a reload whose parking of the removed repos fails still answers: its settings are in force', async () => {
  const engine = await start(0);
  let reads = 0;
  const flaky = { agents, get name() { if (reads++ === 0) throw new Error('database is locked'); return 'AshuLab/a'; } } as unknown as EffectiveRepoConfig;
  expect(() => reload(engine, { repos: [flaky], maxConcurrentEpics: 3 })).not.toThrow();
  expect(settings.maxConcurrentEpics).toBe(3);
  await settle();
});

// --- the poll recovers a running epic that lost its agent (ADR 0046) ---

const recovered = (db: Db) => db.select().from(epicEvents).all().filter((e) => e.type === 'recovered');

test('the poll recovers nothing for an epic whose retry is in flight, and starts no second agent', async () => {
  github.ready = { 'AshuLab/a': ready(1) };
  let opens!: () => void;
  const gate = new Promise<void>((resolve) => (opens = resolve));
  runner.behavior = (task) => (runner.tasks.length === 1 ? { exit: 'failed' } : { exit: 'hang' });
  const find = github.findPullRequest.bind(github);
  github.findPullRequest = async (...args) => (await gate, find(...args)); // the retry reads GitHub before it launches
  const engine = await start(1);
  await clock.advance(5 * MIN);
  await vi.waitFor(() => expect(executionsOf(engine.db).map((e) => e.status)).toEqual(['failed']));

  await clock.advance(5 * MIN);
  expect(recovered(engine.db)).toEqual([]);
  opens();
  await settle();
  expect(runner.tasks).toHaveLength(2);
});

test('an epic a reload parked and restored while the poll recovered another is left to its restore, not recovered twice', async () => {
  const engine = await start(2);
  seedEpic(engine.db, 1);
  seedEpic(engine.db, 2, { repo: 'AshuLab/b', config: repos[1] });
  let opens!: () => void;
  const gate = new Promise<void>((resolve) => (opens = resolve));
  workspaces.prepareAuthor = async (repo, epic) => (epic === 1 ? (await gate, `/work/${repo}/${epic}/author`) : `/work/${repo}/${epic}/author`);
  void clock.advance(5 * MIN); // the poll recovers epic 1 and waits for its workspace
  await vi.waitFor(() => expect(github.calls).toBeGreaterThan(0));
  await settle();

  reload(engine, { repos: [repos[0]!] }); // epic 2's repo leaves...
  reload(engine, { repos }); // ...and comes back, while the poll still has to reach epic 2
  opens();
  await vi.waitFor(() => expect(runner.tasks.filter((t) => t.epic === 2)).toHaveLength(1));
  await settle();
  expect(runner.tasks.filter((t) => t.epic === 2)).toHaveLength(1); // the restore's, once
  expect(recovered(engine.db).map((e) => e.epicId)).toEqual([1]);
});

test('the count of recoveries is saved with the epic: after three in a row, also across an engine restart, the next poll stops it in engine_error', async () => {
  const first = await start(1);
  seedEpic(first.db, 1, { stage: 'review', round: 1, prNumber: 50, prHeadSha: SHA, recoveries: 3 });
  seedExecution(first.db, 'e0', 1, { stage: 'ship', status: 'interrupted' }); // of a stage the epic left: nothing a recovery moves, so it stays stuck
  first.stop();
  dbs.pop()!.$client.close();

  const second = await start(1); // the same database: the count survives the restart
  expect(rows(second.db)[0]).toMatchObject({ status: 'running', recoveries: 3 });
  await clock.advance(5 * MIN);
  expect(rows(second.db)[0]).toMatchObject({ status: 'needs_human', needsHumanKind: 'engine_error', needsHumanReason: 'the poll recovered this epic 3 times in a row and it is still stuck at review' });
  expect(recovered(second.db)).toEqual([]);
});

test('the poll launches a stage a resume left claimed with no execution, once, though an execution of the previous attempt finished', async () => {
  const engine = await start(1);
  seedEpic(engine.db, 1, { stage: 'ship', startedAt: 10 * MIN }); // resumed: the launch claimed the stage and was cut (engine stopping, epic parked) before its execution
  seedExecution(engine.db, 'old', 1, { stage: 'ship', status: 'finished', startedAt: 5 * MIN });
  engine.db.insert(callerResults).values({ executionId: 'old', outcome: 'needs_human', result: JSON.stringify({ summary: 's', reason: 'x' }) }).run();
  runner.behavior = () => ({ exit: 'hang' });

  await clock.advance(5 * MIN);
  await clock.advance(5 * MIN);
  expect(runner.tasks.map((t) => t.stage)).toEqual(['ship']);
  expect(recovered(engine.db).map((e) => e.data)).toEqual([{ stage: 'ship', attempt: 1 }]);
});

test('an epic whose last execution timed out while it was parked is stopped for a person by the poll', async () => {
  const engine = await start(1);
  seedEpic(engine.db, 1, { stage: 'review', round: 1, prNumber: 50, prHeadSha: SHA });
  seedExecution(engine.db, 'e0', 1, { stage: 'review', status: 'timed_out', failureKind: 'timeout', failureDetail: 'exceeded 2 h' });

  await clock.advance(5 * MIN);
  expect(rows(engine.db)[0]).toMatchObject({ status: 'needs_human', needsHumanKind: 'timeout', needsHumanReason: 'the review execution exceeded the time limit of 2 h (limits.maxExecutionHours) · session and worktree are kept: raise the limit or set it to "unlimited", then resume the epic' });
  expect(rows(engine.db)[0]).toMatchObject({ needsHumanCode: 'epic.stop.timeout', needsHumanParams: { stage: 'review', limit: '2 h' } });
  expect(runner.tasks).toEqual([]);
});

test('the poll does nothing for an interrupted execution of a stage the epic has moved on from', async () => {
  const engine = await start(1);
  seedEpic(engine.db, 1, { stage: 'review', round: 1, prNumber: 50, prHeadSha: SHA });
  seedExecution(engine.db, 'e0', 1, { stage: 'ship', status: 'interrupted' });
  runner.behavior = () => ({ exit: 'hang' });

  await clock.advance(5 * MIN);
  expect(runner.tasks).toEqual([]);
  expect(rows(engine.db)[0]).toMatchObject({ status: 'running', stage: 'review' });
});

test('the poll recovers nothing for an epic that stopped being running while it waited for the one before', async () => {
  const engine = await start(2);
  seedEpic(engine.db, 1);
  seedEpic(engine.db, 2);
  let opens!: () => void;
  const gate = new Promise<void>((resolve) => (opens = resolve));
  workspaces.prepareAuthor = async (repo, epic) => (epic === 1 ? (await gate, `/work/${repo}/${epic}/author`) : `/work/${repo}/${epic}/author`);
  runner.behavior = () => ({ exit: 'hang' });
  void clock.advance(5 * MIN); // the poll recovers epic 1 and waits for its workspace
  await vi.waitFor(() => expect(github.calls).toBeGreaterThan(0));
  await settle();

  engine.db.update(epics).set({ status: 'needs_human', needsHumanKind: 'agent_needs_human', needsHumanReason: 'x' }).where(eq(epics.issue, 2)).run();
  opens();
  await settle();
  expect(runner.tasks.map((t) => t.epic)).toEqual([1]);
  expect(recovered(engine.db).map((e) => e.epicId)).toEqual([1]);
});

test('an unexpected error in a recovery stops that epic in engine_error and the poll goes on with the others', async () => {
  const config = failoverRepos({ author: [{ provider: 'spare' }] });
  const engine = await start(2, config);
  seedEpic(engine.db, 1, { config: config[0] });
  seedExecution(engine.db, 'e1', 1, { status: 'failed', option: 'claude', failureKind: 'usage_limit', failureDetail: 'resets' });
  seedEpic(engine.db, 2, { config: config[0] });
  seedExecution(engine.db, 'e2', 2, { status: 'interrupted' });
  github.findPullRequest = async (_repo, issue) => {
    if (issue === 1) throw new TypeError('boom');
    return null;
  };
  runner.behavior = () => ({ exit: 'hang' });

  await clock.advance(5 * MIN);
  expect(rows(engine.db).map((e) => [e.status, e.needsHumanKind, e.needsHumanReason])).toEqual([['needs_human', 'engine_error', 'boom'], ['running', null, null]]);
  expect(runner.tasks.map((t) => t.epic)).toEqual([2]);
});

// --- dismissEpic: a closed epic leaves the finished lists, and nothing else of it changes ---

const dismissal = (engine: Awaited<ReturnType<typeof start>>, issue: number, repo = 'AshuLab/a') => {
  try {
    engine.dismissEpic(repo, issue);
    return null;
  } catch (e) {
    expect(e).toBeInstanceOf(DismissRefused);
    return [(e as DismissRefused).code, (e as DismissRefused).reason];
  }
};

test('dismissEpic marks a merged or a cancelled epic as dismissed now, asking again keeps it so, and nothing else of the epic changes', async () => {
  const engine = await start(1);
  seedEpic(engine.db, 1, { status: 'merged', finishedAt: 1_000, prNumber: 7 });
  seedEpic(engine.db, 2, { status: 'cancelled', finishedAt: 2_000, cancelReason: 'closed' });
  const before = rows(engine.db);
  expect(before.map((e) => e.dismissedAt)).toEqual([null, null]);
  await clock.advance(5_000);
  const at = clock.now();
  expect(dismissal(engine, 1)).toBeNull();
  expect(dismissal(engine, 2)).toBeNull();
  expect(dismissal(engine, 1)).toBeNull();
  expect(rows(engine.db)).toEqual(before.map((e) => ({ ...e, dismissedAt: at })));
  expect(eventTypes(engine.db)).toEqual([]);
});

test('dismissEpic refuses an epic the engine does not know and one that is not closed, and touches nothing', async () => {
  const engine = await start(1);
  seedEpic(engine.db, 1, { status: 'running' });
  seedEpic(engine.db, 2, { status: 'needs_human', needsHumanKind: 'agent_needs_human', needsHumanReason: 'x' });
  seedEpic(engine.db, 3, { status: 'ready_for_test', finishedAt: 1_000 });
  seedEpic(engine.db, 4, { status: 'queued', stage: null });
  expect(dismissal(engine, 9)).toEqual(['epic.unknown', 'unknown epic']);
  expect(dismissal(engine, 1, 'AshuLab/other')).toEqual(['epic.unknown', 'unknown epic']);
  for (const issue of [1, 2, 3, 4]) expect(dismissal(engine, issue)).toEqual(['dismiss.notClosed', 'not closed']);
  expect(rows(engine.db).map((e) => e.dismissedAt)).toEqual([null, null, null, null]);
});

// --- recoverEpic: the same recovery, asked for one epic (ADR 0044) ---

test('recoverEpic continues a running epic that lost its agent from its real state, leaves a recovered event that says a command asked, and answers once it was continued', async () => {
  const config = failoverRepos({ author: [{ provider: 'spare' }] });
  const engine = await start(1, config);
  seedEpic(engine.db, 1, { config: config[0] });
  seedExecution(engine.db, 'e0', 1, { status: 'failed', option: 'claude', failureKind: 'usage_limit', failureDetail: 'resets 12:40pm' });
  pull(50);
  runner.behavior = () => ({ exit: 'hang' });

  await engine.recoverEpic('AshuLab/a', 1);
  expect(runner.tasks.map((t) => [t.stage, t.option])).toEqual([['ship', 'spare']]); // already started when it answers
  expect(rows(engine.db)[0]).toMatchObject({ status: 'running', authorOption: 'spare', recoveries: 0 }); // the poll's budget is not spent by a person
  expect(recovered(engine.db).map((e) => e.data)).toEqual([{ stage: 'ship', by: 'command' }]);
  await clock.advance(5 * MIN); // the poll finds an agent alive: no second one
  expect(runner.tasks).toHaveLength(1);
});

test('recoverEpic refuses an epic the engine does not know, and one that is not running, and touches nothing', async () => {
  const engine = await start(1);
  seedEpic(engine.db, 1, { status: 'needs_human', needsHumanKind: 'agent_needs_human', needsHumanReason: 'x' });
  seedExecution(engine.db, 'e0', 1, { status: 'interrupted' });
  expect(await refusal(engine.recoverEpic('AshuLab/a', 9))).toBe('unknown epic');
  expect(await refusal(engine.recoverEpic('AshuLab/other', 1))).toBe('unknown epic');
  expect(await refusal(engine.recoverEpic('AshuLab/a', 1))).toBe('not running');
  expect(runner.tasks).toEqual([]);
  expect(recovered(engine.db)).toEqual([]);
  expect(rows(engine.db)[0]).toMatchObject({ status: 'needs_human' });
});

test('recoverEpic refuses an epic whose execution is alive, and starts no second agent', async () => {
  github.ready = { 'AshuLab/a': ready(1) };
  runner.behavior = () => ({ exit: 'hang' });
  const engine = await start(1);
  await clock.advance(5 * MIN);
  expect(runner.tasks).toHaveLength(1);
  expect(await refusal(engine.recoverEpic('AshuLab/a', 1))).toBe('agent alive');
  expect(runner.tasks).toHaveLength(1);
  expect(recovered(engine.db)).toEqual([]);
});

test('recoverEpic refuses an epic that has no stage yet, and a second one while the first is in flight', async () => {
  const engine = await start(1);
  seedEpic(engine.db, 1, { stage: null });
  expect(await refusal(engine.recoverEpic('AshuLab/a', 1))).toBe('not started');

  seedEpic(engine.db, 2);
  seedExecution(engine.db, 'e0', 2, { status: 'interrupted' });
  let opens!: () => void;
  const gate = new Promise<void>((resolve) => (opens = resolve));
  const find = github.findPullRequest.bind(github);
  github.findPullRequest = async (...args) => (await gate, find(...args));
  runner.behavior = () => ({ exit: 'hang' });
  const first = engine.recoverEpic('AshuLab/a', 2);
  await flush();
  expect(await refusal(engine.recoverEpic('AshuLab/a', 2))).toBe('agent alive');
  opens();
  await first;
  expect(runner.tasks).toHaveLength(1);
});

test('an unexpected error while recovering one epic stops it in engine_error, as the poll does, and the request fails', async () => {
  const config = failoverRepos({ author: [{ provider: 'spare' }] });
  const engine = await start(1, config);
  seedEpic(engine.db, 1, { config: config[0] });
  seedExecution(engine.db, 'e0', 1, { status: 'failed', option: 'claude', failureKind: 'usage_limit', failureDetail: 'resets' });
  github.findPullRequest = async () => {
    throw new TypeError('boom');
  };
  await expect(engine.recoverEpic('AshuLab/a', 1)).rejects.toThrow('boom');
  expect(rows(engine.db)[0]).toMatchObject({ status: 'needs_human', needsHumanKind: 'engine_error', needsHumanReason: 'boom' });
});

// --- An issue that is gone, and a repo that does not answer ---

const goneReason = 'the epic issue no longer exists';

test('an epic whose issue answers 404 while its repo answers is cancelled at the start, the engine starts and the other epics of the repo go on', async () => {
  const db = open();
  seedEpic(db, 1, { labelPending: true });
  seedEpic(db, 2);
  github.missingIssues.add('AshuLab/a#1');
  runner.behavior = () => ({ exit: 'hang' });
  const engine = await start(2);
  await vi.waitFor(() => expect(runner.tasks.map((t) => t.epic)).toEqual([2])); // epic 2 was launched, epic 1 got no agent

  expect(rows(engine.db).map((e) => [e.issue, e.status, e.cancelReason, e.labelPending])).toEqual([[1, 'cancelled', goneReason, false], [2, 'running', null, false]]);
  expect(rows(engine.db)[0]?.cancelKind).toBe('issue_gone');
  expect(eventTypes(engine.db)).toContain('epic_cancelled');
  await clock.advance(5 * MIN);
  expect(engine.lastCheck('AshuLab/a')).toEqual({ at: 5 * MIN, ok: true, error: null }); // the repo is not refused
});

test('the poll cancels an epic whose issue turned 404, 410 too, in any state it waits in, and goes on with the others of its repo', async () => {
  const db = open();
  seedEpic(db, 1, { status: 'needs_human', needsHumanKind: 'agent_needs_human', needsHumanReason: 'x' });
  seedEpic(db, 2, { status: 'ready_for_test' });
  seedEpic(db, 3, { status: 'needs_human', needsHumanKind: 'agent_needs_human', needsHumanReason: 'x' });
  github.ready = { 'AshuLab/a': ready(4) };
  runner.behavior = () => ({ exit: 'hang' });
  const engine = await start(1);
  github.missingIssues.add('AshuLab/a#1');
  github.missingIssues.add('AshuLab/a#2');
  await clock.advance(5 * MIN);

  expect(rows(engine.db).map((e) => [e.issue, e.status, e.cancelReason])).toEqual([[1, 'cancelled', goneReason], [2, 'cancelled', goneReason], [3, 'needs_human', null], [4, 'running', null]]);
  expect(rows(engine.db).map((e) => e.cancelKind)).toEqual(['issue_gone', 'issue_gone', null, null]);
  expect(engine.lastCheck('AshuLab/a')).toEqual({ at: 5 * MIN, ok: true, error: null });
});

test('a queued epic whose issue is 404 when its slot comes is cancelled and does not block the queue of its repo', async () => {
  github.ready = { 'AshuLab/a': ready(1, 2) };
  github.missingIssues.add('AshuLab/a#1');
  runner.behavior = () => ({ exit: 'hang' });
  const engine = await start(1);
  await clock.advance(5 * MIN);

  expect(rows(engine.db).map((e) => [e.issue, e.status, e.cancelReason])).toEqual([[1, 'cancelled', goneReason], [2, 'running', null]]);
  expect(engine.lastCheck('AshuLab/a')).toMatchObject({ ok: true });
});

test('a repo that answers 404 is its own refusal at the start and at the poll: no epic of it is cancelled, the others are untouched, and it is tried again', async () => {
  const db = open();
  seedEpic(db, 1, { repo: 'AshuLab/b', config: repos[1], labelPending: true });
  seedEpic(db, 2, { repo: 'AshuLab/b', config: repos[1], status: 'needs_human', needsHumanKind: 'agent_needs_human', needsHumanReason: 'x' });
  seedEpic(db, 3);
  github.ready = { 'AshuLab/a': ready(4) };
  github.missingRepos.add('AshuLab/b');
  runner.behavior = () => ({ exit: 'hang' });
  const engine = await start(3);
  await clock.advance(5 * MIN);

  expect(rows(engine.db).map((e) => [e.repo.slice(-1), e.issue, e.status])).toEqual([['b', 1, 'running'], ['b', 2, 'needs_human'], ['a', 3, 'running'], ['a', 4, 'running']]);
  expect(rows(engine.db).every((e) => e.cancelReason === null)).toBe(true);
  expect(engine.lastCheck('AshuLab/b')).toEqual({ at: 5 * MIN, ok: false, error: 'GitHub answered HTTP 404: Not Found' });
  expect(engine.lastCheck('AshuLab/a')).toEqual({ at: 5 * MIN, ok: true, error: null });

  await clock.advance(5 * MIN);
  expect(engine.lastCheck('AshuLab/b')).toMatchObject({ at: 10 * MIN, ok: false }); // tried again at the next check

  github.missingRepos.clear();
  await clock.advance(5 * MIN);
  expect(engine.lastCheck('AshuLab/b')).toEqual({ at: 15 * MIN, ok: true, error: null });
  expect(byStatus(engine.db, 'cancelled')).toEqual([]);
});

test('a missing issue in a repo that does not answer is the repo\'s refusal at the poll too: the epic stays', async () => {
  const db = open();
  seedEpic(db, 1, { status: 'needs_human', needsHumanKind: 'agent_needs_human', needsHumanReason: 'x' });
  const engine = await start(0);
  github.missingRepos.add('AshuLab/a'); // GitHub answers 404 for the repo and so for its issues
  await clock.advance(5 * MIN);
  expect(byStatus(engine.db, 'cancelled')).toEqual([]);
  expect(engine.lastCheck('AshuLab/a')).toMatchObject({ ok: false });
});

// --- resume from a stage: review or fix keeps the round, the pull request, the worktree, the blockers and the session ---

// An epic stopped in needs_human at `stage` on round 2 with its pull request, worktree, one author session and the reviewer's blockers; `ready` can be put on it.
function stoppedAt(db: Db, stage: 'review' | 'fix', extra: Partial<typeof epics.$inferInsert> = {}) {
  seedEpic(db, 1, { status: 'needs_human', stage, round: 2, prNumber: 50, prHeadSha: SHA, workspace: '/w/epic', needsHumanKind: 'review_limit', needsHumanReason: 'review limit', observationsPassAt: 7, ...extra });
  seedExecution(db, 's1', 1, { status: 'finished', stage: 'ship', option: 'o' }); // the option the epic's author has
  seedExecution(db, 'r1', 1, { status: 'finished', stage: 'review', round: 1 });
  db.insert(callerResults).values({ executionId: 'r1', outcome: 'changes_requested', result: JSON.stringify({ summary: 's', blockers: [{ title: 'fix it' }] }) }).run();
  github.ready = { 'AshuLab/a': ready(1) };
  pull(50);
  runner.behavior = () => ({ exit: 'hang' });
}
const resumeFrom = async (engine: Awaited<ReturnType<typeof start>>, from?: 'ship' | 'review' | 'fix', extraRounds?: number) => {
  const resumed = engine.resumeEpic('AshuLab/a', 1, { from, extraRounds });
  await flush();
  await clock.advance(1000);
  await resumed;
};

test('an epic resumed at a stage whose claim was cut before its execution starts that stage again and never ship', async () => {
  const first = await start(1);
  seedEpic(first.db, 1, { stage: 'fix', round: 2, prNumber: 50, prHeadSha: SHA, workspace: '/w/epic', startedAt: 1000 });
  seedExecution(first.db, 's1', 1, { status: 'finished', stage: 'ship', startedAt: 0 }); // an earlier attempt's
  pull(50);
  runner.behavior = () => ({ exit: 'hang' });
  first.stop();
  const second = await start(1);
  await clock.advance(5 * MIN);
  expect(runner.tasks.map((t) => t.stage)).toEqual(['fix']);
  expect(rows(second.db)[0]).toMatchObject({ status: 'running', stage: 'fix', round: 2 });
});

test.each([
  ['the pull request is merged', { state: 'merged' as const }, 'pull request not open'],
])('resuming at a stage is refused when %s, and nothing changes', async (_name, change, reason) => {
  const engine = await start(1);
  stoppedAt(engine.db, 'review');
  pull(50, change);
  const before = github.issue('AshuLab/a', 1).labels.slice();
  expect(await refusal(engine.resumeEpic('AshuLab/a', 1, { from: 'review' }))).toBe(reason);
  expect(await refusal(engine.resumeEpic('AshuLab/a', 1, { from: 'fix' }))).toBe(reason);
  expect(labelsOf(1)).toEqual(before);
  expect(rows(engine.db)[0]).toMatchObject({ status: 'needs_human', resumeStage: null, round: 2 });
  expect(runner.tasks).toEqual([]);
});

const MOVED = 'b'.repeat(40);

test('resuming at review after the head moved adopts the new head: it is stored, the review starts on it and the event says from which to which', async () => {
  const engine = await start(1);
  stoppedAt(engine.db, 'review');
  pull(50, { headSha: MOVED });
  await resumeFrom(engine, 'review');

  expect(runner.tasks.map((t) => t.stage)).toEqual(['review']);
  expect(runner.tasks[0]).toMatchObject({ context: { round: 2, pr: { number: 50, headSha: MOVED } } });
  expect(rows(engine.db)[0]).toMatchObject({ status: 'running', stage: 'review', round: 2, prNumber: 50, prHeadSha: MOVED, resumeStage: null });
  expect(eventsOf(engine.db).filter((e) => e.type === 'resumed').map((e) => e.data)).toEqual([{ from: 'review', by: 'command', headAdopted: { from: SHA, to: MOVED } }]);
});

test('resuming at review keeps the stored head when GitHub fails to put the label', async () => {
  const engine = await start(1);
  stoppedAt(engine.db, 'review');
  pull(50, { headSha: MOVED });
  github.setLabelsUnavailable = new GitHubUnavailable('network', 'down');
  expect(await refusal(engine.resumeEpic('AshuLab/a', 1, { from: 'review' }))).toBe('github unavailable');
  expect(rows(engine.db)[0]).toMatchObject({ status: 'needs_human', prHeadSha: SHA, resumeStage: null });
});

test('resuming at a stage is refused for an epic with no pull request or whose pull request GitHub does not know, and when GitHub is down', async () => {
  const engine = await start(1);
  stoppedAt(engine.db, 'review', { prNumber: null, prHeadSha: null });
  expect(await refusal(engine.resumeEpic('AshuLab/a', 1, { from: 'review' }))).toBe('no pull request');
  engine.db.update(epics).set({ prNumber: 99, prHeadSha: SHA }).run();
  expect(await refusal(engine.resumeEpic('AshuLab/a', 1, { from: 'review' }))).toBe('pull request not open');
  engine.db.update(epics).set({ prNumber: 50 }).run();
  github.unavailable = new GitHubUnavailable('network', 'down');
  expect(await refusal(engine.resumeEpic('AshuLab/a', 1, { from: 'review' }))).toBe('github unavailable');
  expect(rows(engine.db)[0]).toMatchObject({ status: 'needs_human', resumeStage: null });
});

// --- extra rounds: a resume of a review_limit stop grants rounds counted from the current one ---

test.each([
  ['extraRounds names the number', 2, 4],
])('resuming a review_limit stop at round 2 keeps the grant in roundLimit: %s', async (_name, extraRounds, limit) => {
  const engine = await start(0, repos, 4, 3, 5);
  stoppedAt(engine.db, 'review');
  await resumeFrom(engine, 'review', extraRounds);
  expect(rows(engine.db)[0]).toMatchObject({ status: 'queued', round: 2, roundLimit: limit, resumeStage: 'review' });
});

test('a resumed review_limit stop runs the rounds it was granted and stops again with review_limit, its snapshot showing its own cap', async () => {
  const engine = await start(1, repos, 4, 3, 2);
  seedEpic(engine.db, 1, { status: 'needs_human', stage: 'fix', round: 2, prNumber: 50, prHeadSha: SHA, workspace: '/w/epic', needsHumanKind: 'review_limit', needsHumanReason: 'review limit' }); // round 2 of maxReviews 2
  github.ready = { 'AshuLab/a': ready(1) };
  pull(50);
  let go!: () => void;
  const gate = new Promise<void>((resolve) => (go = resolve)); // the resume answers once the epic started: its first stage waits for that
  runner.behavior = (task) =>
    task.stage === 'review' ? { write: result(task, { outcome: 'changes_requested', pr: { number: 50, headSha: SHA }, blockers: [{ title: `round ${task.context.round}` }] }) }
    : { write: result(task, { outcome: 'completed', pr: { number: 50, headSha: SHA }, verification: { ci: 'absent', evidence: 'ok' } }), when: gate };
  await resumeFrom(engine, 'fix');
  go();
  await engine.idle();
  expect(runner.tasks.map((t) => [t.stage, t.context.round])).toEqual([['fix', 2], ['review', 3], ['fix', 3], ['review', 4]]);
  expect(rows(engine.db)[0]).toMatchObject({ status: 'needs_human', needsHumanKind: 'review_limit', round: 4, roundLimit: 4 });
  expect(rows(engine.db)[0]!.needsHumanReason).toBe('review limit: review 4 of 4 still has requested changes');
  expect(rows(engine.db)[0]).toMatchObject({ needsHumanCode: 'epic.stop.reviewLimit', needsHumanParams: { round: 4, cap: 4 } });
  expect(buildSnapshot(engine.db, { now: clock.now(), maxConcurrentEpics: 1, maxReviews: 2, finishedWindowDays: 15, startedAt: 0, repos: 1, nextCheckAt: null, problem: null, paused: false, slices: engine.slices, version: 'x', pollIntervalMs: 1, labels: defaultLabels }).epics[0]).toMatchObject({ round: 4, maxReviews: 4 });
});

test('the cap of an epic is its roundLimit when set, whatever maxReviews is', async () => {
  github.ready = { 'AshuLab/a': ready(1) };
  pull(50);
  let ends!: () => void;
  runner.behavior = (task) =>
    task.stage === 'ship' ? { write: completed(task) }
    : task.stage === 'fix' ? { exit: 'stopped' }
    : { write: result(task, { outcome: 'changes_requested', pr: { number: 50, headSha: SHA }, blockers: [{ title: 'x' }] }), when: new Promise<void>((resolve) => (ends = resolve)) };
  const engine = await start(1, repos, 4, 3, 1); // maxReviews 1: round 1 is the limit for an epic with no grant
  await clock.advance(5 * MIN);
  await vi.waitFor(() => expect(runner.tasks.map((t) => t.stage)).toEqual(['ship', 'review']));
  engine.db.update(epics).set({ roundLimit: 2 }).run();
  ends();
  await engine.idle();
  expect(rows(engine.db)[0]).toMatchObject({ status: 'running', stage: 'fix', round: 1 });
});

test('a resume that grants nothing leaves the cap as it was, and one from ship takes the grant away with the rounds', async () => {
  const engine = await start(0);
  stoppedAt(engine.db, 'review', { needsHumanKind: 'agent_needs_human', roundLimit: 9 });
  await resumeFrom(engine, 'review');
  expect(rows(engine.db)[0]).toMatchObject({ status: 'queued', roundLimit: 9 });
  engine.db.update(epics).set({ status: 'needs_human', resumeStage: null }).run();
  await resumeFrom(engine, 'ship');
  expect(rows(engine.db)[0]).toMatchObject({ status: 'queued', round: null, roundLimit: null });
});

test('extraRounds without a stage to keep is refused and nothing changes', async () => {
  const engine = await start(1);
  stoppedAt(engine.db, 'review');
  for (const from of [undefined, 'ship' as const]) expect(await refusal(engine.resumeEpic('AshuLab/a', 1, { from, extraRounds: 3 }))).toBe('extra rounds need a stage');
  expect(rows(engine.db)[0]).toMatchObject({ status: 'needs_human', roundLimit: null, resumeStage: null });
  expect(runner.tasks).toEqual([]);
});

// --- findings of the review of this epic ---

// The epic stopped at `fix` after the failover moved the author from `claude` to `spare` and both ran out, with the session of each option stored.
function stoppedAtFixAfterFailover(db: Db) {
  const quota = quotaRepos(true)[0]!;
  seedEpic(db, 1, { status: 'needs_human', stage: 'fix', round: 2, prNumber: 50, prHeadSha: SHA, workspace: '/w/epic', needsHumanKind: 'usage_limit', needsHumanReason: 'out of usage', resumeAt: MIN, config: { ...quota, agents: { ...quota.agents, author: { profile: 'a', option: 'spare', ...spareAccount } } }, authorOption: 'spare' });
  seedExecution(db, 's1', 1, { status: 'finished', stage: 'ship', option: 'claude', harness: 'claude', model: 'opus' });
  seedExecution(db, 'r1', 1, { status: 'finished', stage: 'review', round: 1 });
  db.insert(callerResults).values({ executionId: 'r1', outcome: 'changes_requested', result: JSON.stringify({ summary: 'why', blockers: [{ title: 'fix it' }] }) }).run();
  seedExecution(db, 'x1', 1, { status: 'failed', stage: 'fix', option: 'claude', harness: 'claude', model: 'opus', configDir: '/cfg/claude', failureKind: 'usage_limit' });
  seedExecution(db, 'x2', 1, { status: 'failed', stage: 'fix', option: 'spare', harness: 'codex', model: 'gpt', configDir: '/cfg/spare', failureKind: 'usage_limit' });
  pull(50);
  runner.behavior = () => ({ exit: 'hang' });
}
async function restartedWithAutoResume(config: EffectiveRepoConfig[]) {
  dbs.pop()!.$client.close();
  return start(1, config, 4, 3, 5, true);
}

test('a wake-up at fix on the option that came back after a failover starts a rebuilt session, never the session another option wrote', async () => {
  stoppedAtFixAfterFailover(open());
  fakeQuota.snapshots['/cfg/claude'] = back();
  fakeQuota.snapshots['/cfg/spare'] = full('codex', 9 * HOUR);
  await restartedWithAutoResume(quotaRepos(true));
  await clock.advance(5 * MIN);

  expect(runner.tasks).toHaveLength(1);
  expect(runner.tasks[0]).toMatchObject({ stage: 'fix', option: 'claude', context: { round: 2, pr: { number: 50, headSha: SHA }, previousSummaries: ['why'] } });
  expect(runner.tasks[0]!.resumeSession).toBeUndefined();
});

test('a wake-up refused because its pull request changed stops waiting: resumeAt is cleared so no later poll picks it again, and the panel does not promise a resume', async () => {
  const db = open();
  seedEpic(db, 1, { status: 'needs_human', stage: 'review', round: 2, prNumber: 50, prHeadSha: SHA, workspace: '/w/epic', needsHumanKind: 'usage_limit', needsHumanReason: `the review execution ran out of usage on option claude · carrier restart AshuLab/a#1 --reviewer <option> · resumes by itself at 1970-01-01T00:01:00.000Z · out`, needsHumanCode: 'epic.stop.usageLimit', needsHumanParams: { cause: 'quota', runs: 1, stage: 'review', option: 'claude', role: 'reviewer', repo: 'AshuLab/a', issue: 1, wake: 'scheduled', when: '1970-01-01T00:01:00.000Z', hours: 24, times: 3, detail: 'out', ranOut: '' }, resumeAt: MIN, config: quotaRepos()[0] });
  seedExecution(db, 'x1', 1, { status: 'failed', stage: 'review', option: 'claude', harness: 'claude', model: 'opus', configDir: '/cfg/claude', failureKind: 'usage_limit' });
  pull(50, { headSha: 'b'.repeat(40) });
  fakeQuota.snapshots['/cfg/claude'] = back();
  const engine = await restartedWithAutoResume(quotaRepos());
  await clock.advance(5 * MIN); // the wake-up looks once, and refuses
  const reasonThen = rows(engine.db)[0]!.needsHumanReason;
  await clock.advance(30 * MIN); // nothing is due any more: the epic is not picked again by the wake-up
  expect(rows(engine.db)[0]!.needsHumanReason).toBe(reasonThen);
  expect(fakeQuota.asked).toEqual([]);
  expect(rows(engine.db)[0]).toMatchObject({ status: 'needs_human', resumeAt: null, autoResumes: 0 });
  expect(rows(engine.db)[0]!.needsHumanReason).toBe('the review execution ran out of usage on option claude · carrier restart AshuLab/a#1 --reviewer <option> · it will not resume by itself: pull request head changed · out');
  // the code follows the words, and its params keep what the words were made of, with the refusal's reason added
  expect(rows(engine.db)[0]).toMatchObject({ needsHumanCode: 'epic.stop.usageLimitWakeRefused', needsHumanParams: { cause: 'quota', runs: 1, stage: 'review', option: 'claude', role: 'reviewer', repo: 'AshuLab/a', issue: 1, detail: 'out', ranOut: '', why: 'pull request head changed' } });
  expect(buildSnapshot(engine.db, { now: clock.now(), maxConcurrentEpics: 1, maxReviews: 5, finishedWindowDays: 15, startedAt: 0, repos: 1, nextCheckAt: null, problem: null, paused: false, slices: engine.slices, version: 'x', pollIntervalMs: 1, labels: defaultLabels }).epics[0]!.resumeAt).toBeUndefined();
});

test('a wake-up refused for an epic stopped before the codes clears resumeAt and keeps its words, with no code', async () => {
  const db = open();
  seedEpic(db, 1, { status: 'needs_human', stage: 'review', round: 2, prNumber: 50, prHeadSha: SHA, workspace: '/w/epic', needsHumanKind: 'usage_limit', needsHumanReason: 'the review execution ran out of usage on option claude · resumes by itself at 1970-01-01T00:01:00.000Z · out', resumeAt: MIN, config: quotaRepos()[0] });
  seedExecution(db, 'x1', 1, { status: 'failed', stage: 'review', option: 'claude', harness: 'claude', model: 'opus', configDir: '/cfg/claude', failureKind: 'usage_limit' });
  pull(50, { headSha: 'b'.repeat(40) });
  fakeQuota.snapshots['/cfg/claude'] = back();
  const engine = await restartedWithAutoResume(quotaRepos());
  await clock.advance(5 * MIN);
  expect(rows(engine.db)[0]).toMatchObject({ status: 'needs_human', resumeAt: null, needsHumanCode: null, needsHumanParams: null, needsHumanReason: 'the review execution ran out of usage on option claude · resumes by itself at 1970-01-01T00:01:00.000Z · out' });
});

test('the poll does not count a recovery for an epic in a repo GitHub refused this cycle, and goes on with it once the repo answers', async () => {
  github.missingRepos.add('AshuLab/a');
  const db = open();
  seedEpic(db, 1);
  seedExecution(db, 'e0', 1, { status: 'failed', failureKind: 'unknown', error: 'the agent process ended with an error (unknown)' });
  runner.behavior = () => ({ exit: 'hang' });
  const engine = await start(1);
  for (let i = 0; i < 4; i++) await clock.advance(5 * MIN);

  expect(rows(engine.db)[0]).toMatchObject({ status: 'running', recoveries: 0 });
  expect(recovered(engine.db)).toEqual([]);
  github.missingRepos.clear();
  await clock.advance(5 * MIN);
  expect(runner.tasks.map((t) => t.stage)).toEqual(['ship']); // the retry the refused repo held back
  expect(rows(engine.db)[0]).toMatchObject({ status: 'running' });
});

test('the poll leaves no recovered event for an epic its recovery parked', async () => {
  const engine = await start(1);
  seedEpic(engine.db, 1, { stage: 'review', round: 1, prNumber: 50, prHeadSha: SHA });
  seedExecution(engine.db, 'e0', 1, { stage: 'review', status: 'timed_out' });
  await clock.advance(5 * MIN);

  expect(rows(engine.db)[0]).toMatchObject({ status: 'needs_human', needsHumanKind: 'timeout', recoveries: 0 });
  expect(recovered(engine.db)).toEqual([]);
});

test('recoverEpic refuses an epic with nothing a recovery continues, and records no recovered event', async () => {
  const engine = await start(1);
  seedEpic(engine.db, 1);
  seedExecution(engine.db, 'e0', 1, { status: 'failed', failureKind: 'unknown' }); // a retry owns it, not a recovery
  seedEpic(engine.db, 2, { stage: 'review', round: 1, prNumber: 50, prHeadSha: SHA });
  seedExecution(engine.db, 'e1', 2, { stage: 'ship', status: 'interrupted' }); // of a stage the epic has left
  expect(await refusal(engine.recoverEpic('AshuLab/a', 1))).toBe('nothing to recover');
  expect(await refusal(engine.recoverEpic('AshuLab/a', 2))).toBe('nothing to recover');
  expect(runner.tasks).toEqual([]);
  expect(recovered(engine.db)).toEqual([]);
  expect(rows(engine.db).map((e) => e.status)).toEqual(['running', 'running']);
});

test('recoverEpic asked while the start recovers is refused: the start launches that epic, and a second agent would act on its workspace', async () => {
  const db = open();
  seedEpic(db, 1);
  seedExecution(db, 'e0', 1, { status: 'running' }); // the previous process's agent, gone
  let opens!: () => void;
  const gate = new Promise<void>((resolve) => (opens = resolve));
  workspaces.prepareAuthor = async (repo, epic) => (await gate, `/work/${repo}/${epic}/author`);
  runner.behavior = () => ({ exit: 'hang' });
  settings = { pollIntervalMs: 5 * MIN, labels: defaultLabels, maxConcurrentEpics: 1, maxExecutionHours: 4, maxExecutionRetries: 3, maxReviews: 5, maxLeadRounds: 3, autoResume: false, autoResumeMaxHours: 12 };
  watched = repos;
  const engine = createEngine({ db, github, clock, hostId: 'host', repos: () => watched, settings: () => settings, profileDeclared: () => true, runner, workspaces, quota: fakeQuota.read, places: enginePlacesOf(dir), pendingDir: join(dir, 'pending'), skills: new FakeSkills() });
  const started = engine.start();
  await settle(); // the start marked the execution interrupted and is preparing the workspace of the launch
  expect(await refusal(engine.recoverEpic('AshuLab/a', 1))).toBe('engine unavailable');
  opens();
  await started;
  await settle();

  expect(runner.tasks).toHaveLength(1);
  expect(recovered(db)).toEqual([]);
  // once the start has recovered, a request is answered as any other
  expect(await refusal(engine.recoverEpic('AshuLab/a', 1))).toBe('agent alive');
  engine.stop();
});

test('extraRounds is refused when the epic did not stop on the review limit, and nothing changes', async () => {
  const engine = await start(1);
  stoppedAt(engine.db, 'review', { needsHumanKind: 'agent_needs_human' });
  for (const from of ['review', 'fix'] as const) expect(await refusal(engine.resumeEpic('AshuLab/a', 1, { from, extraRounds: 3 }))).toBe('extra rounds need a review limit');
  expect(rows(engine.db)[0]).toMatchObject({ status: 'needs_human', roundLimit: null, resumeStage: null });
  expect(runner.tasks).toEqual([]);
});

// --- labels written right ---

const withReady = (...labels: string[]) => ['solve:epic', defaultLabels.ready, ...labels];

test('a failed removal of ready while the epic ran cannot restart the stopped epic at the next poll, and the removal is retried', async () => {
  const engine = await start(1);
  seedEpic(engine.db, 1, { status: 'needs_human', needsHumanKind: 'agent_needs_human', needsHumanReason: 'asked', labelPending: true, stage: null });
  github.ready = { 'AshuLab/a': ready(1) };
  github.issues = { 'AshuLab/a#1': { state: 'open', labels: withReady() } }; // the removal while it ran failed: ready is still there
  const set = github.setLabels.bind(github);
  let failures = 1;
  github.setLabels = async (repo, issue, change) => {
    if (failures-- > 0) throw new GitHubUnavailable('network', 'down'); // the first removal fails again
    return set(repo, issue, change);
  };

  await clock.advance(5 * MIN);
  expect(rows(engine.db)[0]).toMatchObject({ status: 'needs_human', labelPending: true });
  expect(labelsOf(1)).toContain(defaultLabels.ready);

  await clock.advance(5 * MIN);
  expect(rows(engine.db)[0]).toMatchObject({ status: 'needs_human', labelPending: false });
  expect(labelsOf(1)).toEqual(['solve:epic', 'carrier:status:needs-human']);
  expect(runner.tasks).toEqual([]);

  await clock.advance(5 * MIN);
  expect(rows(engine.db)[0]).toMatchObject({ status: 'needs_human' });
  expect(runner.tasks).toEqual([]);
});

test('with every stage and reason label configured a status change removes only the owned labels the issue has', async () => {
  const stages = { ship: 'carrier:building', review: 'carrier:reviewing', fix: 'carrier:fixing' };
  const reasons = { agent_needs_human: 'carrier:asked', timeout: 'carrier:slow', retries_exhausted: 'carrier:retries', review_limit: 'carrier:limit' };
  github.ready = { 'AshuLab/a': ready(1) };
  pull(50);
  runner.behavior = (task) => (task.stage === 'ship' ? { sessionId: 's', write: completed(task) } : { exit: 'stopped' });
  const engine = await start(1);
  settings.labels = { ...defaultLabels, stages, reasons };
  const set = github.setLabels.bind(github);
  const removals: { label: string; present: boolean }[] = [];
  github.setLabels = async (repo, issue, change) => {
    const present = github.issue(repo, issue).labels;
    for (const label of change.remove) removals.push({ label, present: present.includes(label) });
    return set(repo, issue, change);
  };
  await clock.advance(5 * MIN);
  await engine.idle();
  expect(removals.length).toBeGreaterThan(0);
  expect(removals.filter((r) => !r.present)).toEqual([]); // no removal for a label the issue lacks
  expect(removals.length).toBeLessThan(Object.keys(stages).length + Object.keys(reasons).length + 4); // and not one for each label that could be there
});

test('no label is written for a repo that left the config, whatever the status of the epic', async () => {
  const db = open();
  for (const [issue, status] of [[1, 'running'], [2, 'ready_for_test'], [3, 'merged'], [4, 'cancelled'], [5, 'needs_human']] as const) {
    seedEpic(db, issue, { status, labelPending: true, ...(status === 'needs_human' && { needsHumanKind: 'agent_needs_human' as const }) });
  }
  runner.alive.add('e1');
  seedExecution(db, 'e1', 1);
  const touched = githubRepoCalls();
  await start(1, [repos[1]!]);
  await clock.advance(5 * MIN);
  expect(touched.filter((call) => call.endsWith('AshuLab/a') && /setLabels|createLabel|listLabels/.test(call))).toEqual([]);
  expect(rows(db).every((e) => e.labelPending)).toBe(true);
});

// --- the slots of a review: what is of the epic reads as of the slot (ADR 0048) ---

// An epic with the mandatory reviewer and one extra: the extra reviewers are kept by the saved configuration, which the config of the slice that reads them fills.
const extraReviewer = { key: 'seguridad-api', name: 'Seguridad API', type: 'security', profile: 'c', option: 'o', harness: 'codex' as const, model: 'm' };
const twoReviewers = (over: Partial<EffectiveRepoConfig> = {}): EffectiveRepoConfig => ({ ...repos[0]!, agents: { ...agents, extraReviewers: [extraReviewer] } as EffectiveRepoConfig['agents'], ...over });
const inReview = (db: Db, extra: Partial<typeof epics.$inferInsert> = {}, config = twoReviewers()) => {
  seedEpic(db, 1, { stage: 'review', round: 1, prNumber: 50, prHeadSha: SHA, config, ...extra });
  pull(50);
};
const reviewRow = (db: Db, executionId: string, reviewer: 'reviewer' | 'seguridad-api', extra: Partial<typeof executions.$inferInsert> = {}) =>
  seedExecution(db, executionId, 1, { stage: 'review', reviewer, round: 1, headSha: SHA, ...extra });
const apiFailure = { status: 'failed' as const, error: 'boom', failureKind: 'api_error' as const };
const retriedSlots = () => runner.tasks.map((t) => t.reviewer);

test('two slots whose failures are seeded retry each on its own wait, the epic shows the earliest due time, and a restart of the engine finds each', async () => {
  const db = open();
  inReview(db, { retryAt: 5 * MIN + 20_000 });
  reviewRow(db, 'r1', 'reviewer', { ...apiFailure, startedAt: 5 * MIN - 10_000, finishedAt: 5 * MIN - 10_000 }); // due 20 s after the first poll
  reviewRow(db, 'r2', 'seguridad-api', { ...apiFailure, startedAt: 5 * MIN - 5_000, finishedAt: 5 * MIN }); // due 30 s after it
  runner.behavior = () => ({ exit: 'hang' });
  const engine = await start(1); // the engine starts on a database that has the failures: nothing in memory knows them
  await clock.advance(5 * MIN);
  expect(runner.tasks).toHaveLength(0);

  await clock.advance(20_000 - 1);
  await flush();
  expect(runner.tasks).toHaveLength(0);
  await clock.advance(1);
  await vi.waitFor(() => expect(retriedSlots()).toEqual(['reviewer']));
  expect(rows(engine.db)[0]).toMatchObject({ retryAt: 5 * MIN + 30_000 }); // what is left waiting is the other slot's

  await clock.advance(10_000);
  await vi.waitFor(() => expect(retriedSlots()).toEqual(['reviewer', 'seguridad-api']));
  expect(rows(engine.db)[0]).toMatchObject({ status: 'running', retryAt: null });
  expect(runner.tasks.map((t) => t.resumeSession)).toEqual(['s-r1', 's-r2']);
  expect(executionsOf(engine.db).map((e) => [e.executionId === 'r1' || e.executionId === 'r2' ? e.executionId : 'retry', e.reviewer])).toEqual([['r1', 'reviewer'], ['r2', 'seguridad-api'], ['retry', 'reviewer'], ['retry', 'seguridad-api']]);
});

test('the failover of a slot reads the options that ran out in its own executions: another slot running out on an option does not take it from this one', async () => {
  const claude = { harness: 'claude' as const, model: 'opus' };
  const codex = { harness: 'codex' as const, model: 'gpt' };
  const config = twoReviewers({
    providers: { claude, codex } as any,
    failover: { roles: { reviewer: [{ provider: 'claude' }] } },
    agents: { author: { profile: 'a', option: 'claude', ...claude }, reviewer: { profile: 'b', option: 'codex', ...codex }, extraReviewers: [{ ...extraReviewer, option: 'claude', ...claude }] } as EffectiveRepoConfig['agents'],
  });
  const db = open();
  inReview(db, {}, config);
  reviewRow(db, 'r2', 'seguridad-api', { status: 'failed', failureKind: 'usage_limit', option: 'claude', model: 'opus', startedAt: 1 }); // the extra reviewer ran out on claude
  reviewRow(db, 'r1', 'reviewer', { status: 'failed', failureKind: 'usage_limit', option: 'codex', model: 'gpt', startedAt: 2 });
  runner.behavior = () => ({ exit: 'hang' });
  await start(1);

  // Read by the epic, claude had run out and no step would be left; read by the slot, claude is the next step of the mandatory reviewer.
  await vi.waitFor(() => expect(runner.tasks).toHaveLength(1));
  expect(runner.tasks[0]).toMatchObject({ stage: 'review', reviewer: 'reviewer', option: 'claude' });
});

test('the quota probe and the wake-up read the slot: the options another slot ran out of are not asked, and the epic wakes on the option that came back', async () => {
  const lazy = { harness: 'codex' as const, model: 'gpt', configDir: '/cfg/spare' };
  const eager = { harness: 'claude' as const, model: 'opus', configDir: '/cfg/claude' };
  const config = twoReviewers({
    providers: { claude: eager, spare: lazy } as any,
    agents: { author: { profile: 'a', option: 'claude', ...eager }, reviewer: { profile: 'b', option: 'spare', ...lazy }, extraReviewers: [{ ...extraReviewer, option: 'claude', ...eager }] } as EffectiveRepoConfig['agents'],
  });
  const db = open();
  inReview(db, { status: 'needs_human', needsHumanKind: 'usage_limit', needsHumanReason: 'ran out', resumeAt: MIN, config });
  reviewRow(db, 'r1', 'reviewer', { status: 'failed', failureKind: 'usage_limit', option: 'spare', model: 'gpt', configDir: '/cfg/spare', harness: 'codex', startedAt: 1 });
  reviewRow(db, 'r2', 'seguridad-api', { status: 'failed', failureKind: 'usage_limit', option: 'claude', model: 'opus', configDir: '/cfg/claude', harness: 'claude', startedAt: 2 }); // the epic's newest
  fakeQuota.snapshots['/cfg/spare'] = back('codex');
  fakeQuota.snapshots['/cfg/claude'] = full('claude', 9 * HOUR);
  runner.behavior = () => ({ exit: 'hang' });
  await start(1, [config], 4, 3, 5, true);
  await clock.advance(5 * MIN);

  expect(fakeQuota.asked).toEqual([{ provider: 'codex', configDir: '/cfg/spare' }]);
  expect(eventsOf(db).filter((e) => e.type === 'auto_resumed').map((e) => e.data)).toMatchObject([{ stage: 'review', option: 'spare' }]);
  await vi.waitFor(() => expect(runner.tasks.find((task) => task.reviewer === 'reviewer')).toMatchObject({ stage: 'review', option: 'spare' })); // the extra reviewer is kept, it runs again as well
});

test('a restart recovers each review slot from its own last execution: the slot whose agent was lost runs again, the one with a result is left alone', async () => {
  const db = open();
  inReview(db);
  reviewRow(db, 'r1', 'reviewer', { status: 'finished', startedAt: 1 });
  db.insert(callerResults).values({ executionId: 'r1', outcome: 'completed', result: JSON.stringify({ summary: 's' }) }).run();
  reviewRow(db, 'r2', 'seguridad-api', { status: 'running', startedAt: 2 }); // its agent died with the engine
  runner.behavior = () => ({ exit: 'hang' });
  const engine = await start(1);

  expect(runner.tasks.map((t) => [t.reviewer, t.resumeSession])).toEqual([['seguridad-api', 's-r2']]);
  expect(statusOf(engine.db, 'r2')).toBe('interrupted');
  expect(statusOf(engine.db, 'r1')).toBe('finished');
  expect(executionsOf(engine.db).map((e) => e.reviewer)).toEqual(['reviewer', 'seguridad-api', 'seguridad-api']);
});

test('a slot that already settled with no verdict on the round\'s head is not recovered again: the poll counts no recovery for it', async () => {
  const db = open();
  inReview(db);
  reviewRow(db, 'r1', 'reviewer', { status: 'finished', startedAt: 1 });
  db.insert(callerResults).values({ executionId: 'r1', outcome: 'completed', result: JSON.stringify({ summary: 's' }) }).run();
  reviewRow(db, 'r2', 'seguridad-api', { status: 'failed', error: null, failureKind: 'usage_limit', failureDetail: 'resets 12:40pm', startedAt: 2, finishedAt: 2 });
  db.insert(epicEvents).values({ epicId: 1, at: 3, type: 'reviewer_no_verdict', data: { round: 1, headSha: SHA, none: { slot: 'seguridad-api', kind: 'usage_limit', why: 'out of quota' } } }).run();
  runner.behavior = () => ({ exit: 'hang' });
  const engine = await start(1);
  const before = executionsOf(engine.db).length;
  await clock.advance(5 * MIN);
  await clock.advance(5 * MIN);
  await clock.advance(5 * MIN);
  await clock.advance(5 * MIN);

  expect(rows(engine.db)[0]).toMatchObject({ status: 'running', stage: 'review', recoveries: 0 });
  expect(executionsOf(engine.db)).toHaveLength(before);
  expect(noVerdictOf(engine.db).map((n) => n.slot)).toEqual(['seguridad-api']);
});

test('a slot whose last execution failed in an earlier round is not recovered from that row: the slot is launched for the round the epic is at', async () => {
  const db = open();
  inReview(db, { round: 2 });
  reviewRow(db, 'r1', 'reviewer', { status: 'finished', round: 2, startedAt: 3 });
  db.insert(callerResults).values({ executionId: 'r1', outcome: 'completed', result: JSON.stringify({ summary: 's' }) }).run();
  reviewRow(db, 'r2', 'seguridad-api', { status: 'failed', error: null, failureKind: 'usage_limit', failureDetail: 'resets 12:40pm', round: 1, startedAt: 2, finishedAt: 2 });
  db.insert(epicEvents).values({ epicId: 1, at: 2, type: 'reviewer_no_verdict', data: { round: 1, headSha: SHA, none: { slot: 'seguridad-api', kind: 'usage_limit', why: 'out of quota' } } }).run();
  runner.behavior = () => ({ exit: 'hang' });
  const engine = await start(1);

  expect(runner.tasks.filter((t) => t.stage === 'review').map((t) => t.reviewer)).toEqual(['seguridad-api']); // launched for round 2, not stopped again on round 1's failure
  expect(eventsOf(engine.db).filter((e) => e.type === 'reviewer_no_verdict').map((e) => (e.data as { round: number }).round)).toEqual([1]); // nothing recorded under round 2
  expect(rows(engine.db)[0]).toMatchObject({ status: 'running', stage: 'review', round: 2 });
});

test('a restart recovers both slots when both lost their agent, each in its own session', async () => {
  const db = open();
  inReview(db);
  reviewRow(db, 'r1', 'reviewer', { status: 'running', startedAt: 1 });
  reviewRow(db, 'r2', 'seguridad-api', { status: 'running', startedAt: 2 });
  runner.behavior = () => ({ exit: 'hang' });
  await start(1);

  expect(runner.tasks.map((t) => [t.reviewer, t.resumeSession])).toEqual([['reviewer', 's-r1'], ['seguridad-api', 's-r2']]);
});

test('with no other slot failing, an execution that ends well resets them, as it does for one reviewer', async () => {
  const db = open();
  inReview(db, { recoveries: 2, autoResumes: 1, lastError: 'boom' });
  reviewRow(db, 'r1', 'reviewer', { status: 'running', startedAt: 2 });
  runner.behavior = (task) => ({ write: completed(task) });
  const engine = await start(1);
  await engine.idle();

  expect(rows(engine.db)[0]).toMatchObject({ status: 'ready_for_test', recoveries: 0, autoResumes: 0, lastError: null });
});

// --- a review round of several reviewers: every slot on the same head, decided by their verdicts (ADR 0048) ---

const ok = { outcome: 'completed', verification: { ci: 'passed', evidence: 'ok' } };
const asks = (title: string, id?: string) => ({ outcome: 'changes_requested', blockers: [{ ...(id && { id }), title }] });
// A review answers on the head it was given with the verdict `by` has for its slot; a slot without one hangs.
const verdictBy = (by: Record<string, object | (() => object)>, when?: Promise<unknown>) => (task: AgentTask): Behavior => {
  const verdict = by[task.reviewer!];
  return verdict ? { when, write: result(task, { ...(typeof verdict === 'function' ? verdict() : verdict), pr: { number: 50, headSha: task.context.pr!.headSha } }) } : { exit: 'stopped' };
};
const reviewsOf = () => runner.tasks.filter((t) => t.stage === 'review').map((t) => [t.context.round, t.reviewer, t.context.pr!.headSha]);
const lateOpen = () => {
  let open!: () => void;
  const when = new Promise<void>((resolve) => (open = resolve));
  return { when, open };
};
// ship -> a round of every slot of `config` answered by `review` -> a fix answered by `fix`.
// `late` holds the reviewers' answers until every slot of the first round is launched, then lets them end together.
async function roundOf(review: (task: AgentTask) => Behavior, { fix = (() => ({ exit: 'stopped' })) as (task: AgentTask) => Behavior, maxReviews = 5, config = twoReviewers(), late = undefined as ReturnType<typeof lateOpen> | undefined } = {}) {
  github.ready = { 'AshuLab/a': ready(1) };
  pull(50);
  runner.behavior = (task) => (task.stage === 'ship' ? { sessionId: 's-ship', write: completed(task) } : task.stage === 'review' ? review(task) : fix(task));
  const engine = await start(1, [config], 4, 3, maxReviews);
  await clock.advance(5 * MIN);
  if (late) {
    await vi.waitFor(() => expect(runner.tasks.filter((t) => t.stage === 'review')).toHaveLength(roundSlotsOf(config)));
    late.open();
  }
  await engine.idle();
  return engine;
}
const roundSlotsOf = (config: EffectiveRepoConfig) => 1 + (config.agents.extraReviewers?.length ?? 0);
const fourReviewers = () => twoReviewers({ agents: { ...agents, extraReviewers: [extraReviewer, { ...extraReviewer, key: 'usabilidad', name: 'Usabilidad', type: 'ux', profile: 'd' }, { ...extraReviewer, key: 'rendimiento', name: 'Rendimiento', type: 'performance', profile: 'e' }] } as EffectiveRepoConfig['agents'] });

// The order of the epic's saved configuration, which the keys do not sort to: `usabilidad` is first and `seguridad-api` second.
const byConfigOrder = () => twoReviewers({ agents: { ...agents, extraReviewers: [{ ...extraReviewer, key: 'usabilidad', name: 'Usabilidad', type: 'ux', profile: 'd' }, extraReviewer] } as EffectiveRepoConfig['agents'] });

test('a round of three reviewers runs and settles them in the order of the saved configuration whatever their keys sort to, each in a folder named with its key, and an extra reviewer is called by its name', async () => {
  const engine = await roundOf(verdictBy({ reviewer: ok, usabilidad: ok, 'seguridad-api': ok }), { config: byConfigOrder() });

  const reviews = runner.tasks.filter((t) => t.stage === 'review');
  expect(reviews.map((t) => [t.reviewer, t.reviewerName, t.profile, t.workspace])).toEqual([
    ['reviewer', undefined, 'b', '/work/AshuLab/a/1/reviewer-50'],
    ['usabilidad', 'Usabilidad', 'd', '/work/AshuLab/a/1/usabilidad-50'],
    ['seguridad-api', 'Seguridad API', 'c', '/work/AshuLab/a/1/seguridad-api-50'],
  ]);
  expect(buildPrompt(reviews[1]!).split('\n')[0]).toContain('You are the reviewer Usabilidad of the final integration PR');
  expect(executionsOf(engine.db).filter((e) => e.stage === 'review').map((e) => e.reviewer)).toEqual(['reviewer', 'usabilidad', 'seguridad-api']); // read back as stored
  expect(rows(engine.db)[0]).toMatchObject({ status: 'ready_for_test', round: 1, reviewedSha: SHA });
});

test('the failure of an extra reviewer is retried by its key and leaves the other extra reviewer and the mandatory one as they were', async () => {
  const engine = await roundOf(bySlot({ reviewer: gives(ok), usabilidad: gives(ok), 'seguridad-api': crashes }), { config: byConfigOrder() });
  await outlast(engine);

  const slotsOfRuns = executionsOf(engine.db).filter((e) => e.stage === 'review').map((e) => e.reviewer);
  expect(slotsOfRuns.filter((slot) => slot === 'reviewer')).toHaveLength(1);
  expect(slotsOfRuns.filter((slot) => slot === 'usabilidad')).toHaveLength(1);
  expect(slotsOfRuns.filter((slot) => slot === 'seguridad-api').length).toBeGreaterThan(1); // retried, and only it
  expect(noVerdictOf(engine.db)).toMatchObject([{ slot: 'seguridad-api', kind: 'retries_exhausted' }]);
  expect(rows(engine.db)[0]).toMatchObject({ status: 'ready_for_test', reviewedSha: SHA });
});

test('two reviewers that ask for changes with the same id both reach the author, each under its reviewer', async () => {
  await roundOf(verdictBy({ reviewer: asks('first', 'B1'), 'seguridad-api': asks('second', 'B1') }));

  const fix = runner.tasks.find((t) => t.stage === 'fix')!;
  expect(fix.context.blockers).toEqual([{ id: 'B1', title: 'first', reviewer: 'reviewer' }, { id: 'B1', title: 'second', reviewer: 'seguridad-api' }]);
});

test('when every verdict completed with observations the author gets those of all in the one pass, each with its reviewer, and the head that does not change is the agreed head', async () => {
  const engine = await roundOf(
    verdictBy({ reviewer: { ...ok, observations: [{ id: 'o1', title: 'rename' }] }, 'seguridad-api': { ...ok, observations: [{ id: 'o1', title: 'typo' }] } }),
    { fix: (task) => ({ write: result(task, { outcome: 'completed', pr: { number: 50, headSha: SHA }, verification: { ci: 'absent', evidence: 'author' } }) }) },
  );

  const pass = runner.tasks.find((t) => t.stage === 'fix')!;
  expect(pass.context.observations).toEqual([{ id: 'o1', title: 'rename', reviewer: 'reviewer' }, { id: 'o1', title: 'typo', reviewer: 'seguridad-api' }]);
  expect(pass.context.blockers).toBeUndefined();
  expect(rows(engine.db)[0]).toMatchObject({ status: 'ready_for_test', reviewedSha: SHA, verification: ok.verification, observationsPassAt: 5 * MIN, unansweredObservations: null });
});

test('observations of two reviewers left at the last round the cap allows are counted together, with no pass', async () => {
  const engine = await roundOf(verdictBy({ reviewer: { ...ok, observations: [{ title: 'one' }] }, 'seguridad-api': { ...ok, observations: [{ title: 'two' }] } }), { maxReviews: 1 });
  expect(runner.tasks.map((t) => t.stage)).toEqual(['ship', 'review', 'review']);
  expect(rows(engine.db)[0]).toMatchObject({ status: 'ready_for_test', unansweredObservations: 2, unansweredReason: 'last_round', observationsPassAt: null });
});

test('a retry that waited for GitHub while another slot repeated the round on a new head does not run the old head again beside the new round', async () => {
  github.ready = { 'AshuLab/a': ready(1) };
  pull(50);
  const late = lateOpen();
  const gate = lateOpen();
  const find = github.findPullRequest.bind(github);
  github.findPullRequest = async (...args) => (await gate.when, find(...args)); // the retry of seguridad-api reads GitHub before it launches
  runner.behavior = (task) => {
    if (task.stage === 'ship') return { write: completed(task) };
    if (task.context.pr!.headSha !== SHA) return { exit: 'stopped' };
    return task.reviewer === 'reviewer' ? verdictBy({ reviewer: ok }, late.when)(task) : { exit: 'failed' };
  };
  const engine = await start(1, [twoReviewers()]);
  await clock.advance(5 * MIN);
  await vi.waitFor(() => expect(executionsOf(engine.db).filter((e) => e.reviewer === 'seguridad-api').map((e) => e.status)).toEqual(['failed']));

  pull(50, { headSha: HEAD2 }); // the head moves while seguridad-api waits for GitHub
  late.open();
  await vi.waitFor(() => expect(reviewsOf()).toHaveLength(4));
  gate.open();
  await engine.idle();

  expect(reviewsOf()).toEqual([[1, 'reviewer', SHA], [1, 'seguridad-api', SHA], [1, 'reviewer', HEAD2], [1, 'seguridad-api', HEAD2]]);
  expect(executionsOf(engine.db).filter((e) => e.reviewer === 'seguridad-api').map((e) => [e.headSha, e.status])).toEqual([[SHA, 'failed'], [HEAD2, 'interrupted']]); // the old head's failure is not retried: the repeat made the slot again
});

test('four reviewers that find the same moved head are one repeat, and two repeats in a row count rounds: the third moved head stops the epic in pr_invalid', async () => {
  const heads = [HEAD2, HEAD3, HEAD4];
  const settled = lateOpen();
  const engine = await roundOf((task) => {
    // each reviewer of a round pushes to the next head the first time its round is seen, so all four judge a head that is gone
    const head = task.context.pr!.headSha;
    if (head === SHA || head === HEAD2 || head === HEAD3) {
      const next = heads[[SHA, HEAD2, HEAD3].indexOf(head)]!;
      pull(50, { headSha: next });
      return verdictBy(Object.fromEntries(['reviewer', 'seguridad-api', 'usabilidad', 'rendimiento'].map((slot) => [slot, ok])), settled.when)(task);
    }
    return { exit: 'hang' };
  }, { config: fourReviewers(), late: settled });

  const repeats = eventsOf(engine.db).filter((e) => e.type === 'review_repeated').map((e) => e.data);
  expect(repeats).toMatchObject([{ from: SHA, to: HEAD2, repeats: 1 }, { from: HEAD2, to: HEAD3, repeats: 2 }]); // four reviewers each, three rounds: two repeats and a stop
  expect(rows(engine.db)[0]).toMatchObject({ status: 'needs_human', needsHumanKind: 'pr_invalid', round: 1, headRepeats: 2, reviewedSha: null });
  expect(rows(engine.db)[0]!.needsHumanReason).toContain('changed during the review 3 times in a row');
});

test('the count of repeats goes back to zero only when a round is decided on its own head, not when one of its reviewers completes', async () => {
  let pushed = false;
  const engine = await roundOf((task) => {
    if (task.context.pr!.headSha === SHA && task.reviewer === 'reviewer' && !pushed) {
      pushed = true;
      pull(50, { headSha: HEAD2 });
    }
    return verdictBy({ reviewer: ok, 'seguridad-api': ok })(task);
  });
  expect(rows(engine.db)[0]).toMatchObject({ status: 'ready_for_test', reviewedSha: HEAD2, headRepeats: 0 });
  expect(eventsOf(engine.db).filter((e) => e.type === 'review_repeated')).toHaveLength(1);
});

test('a restart of the engine in the middle of a round finds from the rows which slots have a result, which lost their agent and which were never launched', async () => {
  const db = open();
  inReview(db, {}, twoReviewers({ agents: { ...agents, extraReviewers: [extraReviewer, { ...extraReviewer, key: 'usabilidad', name: 'Usabilidad', type: 'ux', profile: 'd' }, { ...extraReviewer, key: 'rendimiento', name: 'Rendimiento', type: 'performance', profile: 'e' }] } as EffectiveRepoConfig['agents'] }));
  reviewRow(db, 'r1', 'reviewer', { status: 'finished', startedAt: 1 }); // has its verdict
  db.insert(callerResults).values({ executionId: 'r1', outcome: 'completed', result: JSON.stringify({ outcome: 'completed', summary: 's', pr: { number: 50, headSha: SHA }, verification: ok.verification }) }).run();
  seedExecution(db, 'r2', 1, { stage: 'review', reviewer: 'seguridad-api', round: 1, headSha: SHA, status: 'running', startedAt: 2 }); // lost its agent with the engine
  // usabilidad and rendimiento were never launched
  runner.behavior = () => ({ exit: 'hang' });
  const engine = await start(1);
  await vi.waitFor(() => expect(runner.tasks).toHaveLength(3));

  expect(runner.tasks.map((t) => [t.reviewer, t.resumeSession])).toEqual([['seguridad-api', 's-r2'], ['usabilidad', undefined], ['rendimiento', undefined]]);
  expect(runner.tasks.map((t) => t.context.pr!.headSha)).toEqual([SHA, SHA, SHA]);
  expect(executionsOf(engine.db).filter((e) => e.stage === 'review').map((e) => [e.reviewer, e.status])).toEqual([['reviewer', 'finished'], ['seguridad-api', 'interrupted'], ['seguridad-api', 'running'], ['usabilidad', 'running'], ['rendimiento', 'running']]);
});

// --- a reviewer with no verdict does not stop a round of several; with none the epic stops in reviewers_failed (ADR 0048) ---

const gives = (verdict: object) => (task: AgentTask): Behavior => ({ write: result(task, { ...verdict, pr: { number: 50, headSha: task.context.pr!.headSha } }) });
const cannotConclude = (task: AgentTask): Behavior => gives({ outcome: 'needs_human', reason: 'cannot verify' })(task);
const ranOut = (task: AgentTask): Behavior => ({ sessionId: `s-${task.reviewer}`, exit: 'failed', failure: outOfCredits });
const crashes = (): Behavior => ({ exit: 'failed' });
// Each slot answers as `by` says; a slot not named hangs.
const bySlot = (by: Record<string, (task: AgentTask) => Behavior>) => (task: AgentTask): Behavior => by[task.reviewer!]?.(task) ?? { exit: 'hang' };
const mine = { review: { name: 'mine', named: true }, publish: null };
const withExtras = (extras: object[]) => twoReviewers({ agents: { ...agents, extraReviewers: extras } as EffectiveRepoConfig['agents'] });
const absentSkill = () => { skills.answers = { mine: 'absent' }; };
// The retries of a technical failure are out once the waits between them have passed.
const outlast = async (engine: { idle(): Promise<void> }) => {
  for (let i = 0; i < 3; i++) await clock.advance(10 * MIN);
  await engine.idle();
};
const noVerdictOf = (db: Db) => eventsOf(db).filter((e) => e.type === 'reviewer_no_verdict').map((e) => (e.data as { none: { slot: string; kind: string; why: string } }).none);

// The four ways a reviewer settles with no verdict: what it does, the stop an epic with one reviewer has for it, and what the extra reviewer needs to have it.
const noVerdictCases = [
  { name: 'it fails technically and its retries are out', kind: 'retries_exhausted', behavior: crashes, setUp: () => {}, slow: true, extra: {} },
] as const;

test.each(noVerdictCases)('with several reviewers, $name: the round goes on without it and the other reviewer\'s verdict decides', async ({ behavior, setUp, slow, extra }) => {
  setUp();
  const engine = await roundOf(bySlot({ reviewer: gives(ok), 'seguridad-api': behavior }), { config: withExtras([{ ...extraReviewer, ...extra }]) });
  if (slow) await outlast(engine);

  expect(rows(engine.db)[0]).toMatchObject({ status: 'ready_for_test', needsHumanKind: null, round: 1, reviewedSha: SHA, verification: ok.verification, lastError: null });
  expect(noVerdictOf(engine.db).map((n) => n.slot)).toEqual(['seguridad-api']);
  expect(labelsOf(1)).toEqual(['carrier:status:ready-for-test']);
});

test.each([
  ['a lead\'s review of that head that a moved pull request set aside', { stage: 'lead', reviewer: 'lead', startedAt: 2_000 }],
  ['a review of that head in an earlier attempt of the epic', { stage: 'review', reviewer: 'reviewer', startedAt: -1 }],
] as const)('%s is not a head the round set aside: the round on it settles', async (_name, run) => {
  const db = open();
  inReview(db, { startedAt: 0 });
  seedExecution(db, 'old', 1, { ...run, round: 1, headSha: SHA, status: 'finished' });
  db.insert(callerResults).values({ executionId: 'old', outcome: 'superseded', result: JSON.stringify({ summary: 's' }) }).run();
  runner.behavior = bySlot({ reviewer: gives(ok), 'seguridad-api': cannotConclude });
  const engine = await start(1);
  await clock.advance(5 * MIN);
  await engine.idle();

  expect(rows(engine.db)[0]).toMatchObject({ status: 'ready_for_test', round: 1, reviewedSha: SHA });
  expect(noVerdictOf(engine.db).map((n) => n.slot)).toEqual(['seguridad-api']);
});

test('a named skill that is absent for the mandatory reviewer stops the epic with skill_missing before any reviewer of the round is launched', async () => {
  skills.answers = { mine: 'absent' };
  const engine = await roundOf(() => ({ exit: 'hang' }), { config: twoReviewers({ skills: resolveSkills(solveSkills, { review: { review: 'mine' } }) }) });

  expect(rows(engine.db)[0]).toMatchObject({ status: 'needs_human', needsHumanKind: 'skill_missing' });
  expect(rows(engine.db)[0]!.needsHumanReason).toContain('the skill mine (skills.review.review) is not installed for the reviewer');
  expect(runner.tasks.map((t) => t.stage)).toEqual(['ship']); // no run was spent on any slot
  expect(executionsOf(engine.db).filter((e) => e.stage === 'review')).toEqual([]);
  expect(noVerdictOf(engine.db)).toEqual([]);
});

test('a slot that settled without an execution is stored: a restart of the engine reaches the same decision, spends no run on it and does not look for the skill again', async () => {
  absentSkill();
  github.ready = { 'AshuLab/a': ready(1) };
  pull(50);
  runner.behavior = (task) => (task.stage === 'ship' ? { write: completed(task) } : { exit: 'hang' });
  const first = await start(1, [withExtras([{ ...extraReviewer, skills: mine }])]);
  await clock.advance(5 * MIN);
  await vi.waitFor(() => expect(noVerdictOf(first.db)).toHaveLength(1));
  expect(rows(first.db)[0]).toMatchObject({ status: 'running', stage: 'review' }); // the mandatory reviewer's verdict is still to come
  expect(noVerdictOf(first.db)[0]).toMatchObject({ slot: 'seguridad-api', kind: 'skill_missing' });
  expect(noVerdictOf(first.db)[0]!.why).toContain('the skill mine (skills.review.review)');
  first.stop();
  dbs.pop()!.$client.close();

  skills.asked = [];
  runner.tasks = [];
  runner.behavior = bySlot({ reviewer: gives(ok) });
  const second = await start(1, [withExtras([{ ...extraReviewer, skills: mine }])]);
  await second.idle();

  expect(runner.tasks.map((t) => t.reviewer)).toEqual(['reviewer']); // the slot with no verdict is not launched, nor looked at
  expect(skills.asked.filter((a) => a.name === 'mine')).toEqual([]);
  expect(executionsOf(second.db).filter((e) => e.reviewer === 'seguridad-api')).toEqual([]);
  expect(noVerdictOf(second.db)).toHaveLength(1); // stored once
  expect(rows(second.db)[0]).toMatchObject({ status: 'ready_for_test', reviewedSha: SHA });
});

test('one verdict out of four is enough, whichever way the other three gave none', async () => {
  absentSkill();
  const config = withExtras([extraReviewer, { ...extraReviewer, key: 'usabilidad', name: 'Usabilidad', type: 'ux', profile: 'd' }, { ...extraReviewer, key: 'rendimiento', name: 'Rendimiento', type: 'performance', profile: 'e', skills: mine }]);
  const engine = await roundOf(bySlot({ reviewer: gives(ok), 'seguridad-api': cannotConclude, 'usabilidad': ranOut }), { config });

  expect(noVerdictOf(engine.db).map((n) => [n.slot, n.kind])).toEqual(expect.arrayContaining([['seguridad-api', 'agent_needs_human'], ['usabilidad', 'usage_limit'], ['rendimiento', 'skill_missing']]));
  expect(noVerdictOf(engine.db)).toHaveLength(3);
  expect(rows(engine.db)[0]).toMatchObject({ status: 'ready_for_test', reviewedSha: SHA });
});

test('with no verdict at all the epic stops in needs-human with reviewers_failed, its reason naming each reviewer and why, and it does not wake by itself', async () => {
  absentSkill();
  fakeQuota.snapshots['/cfg/claude'] = full('claude', 5 * MIN + HOUR);
  github.ready = { 'AshuLab/a': ready(1) };
  pull(50);
  runner.behavior = (task) => (task.stage === 'ship' ? { write: completed(task) } : bySlot({ reviewer: cannotConclude, 'usabilidad': ranOut })(task)); // seguridad-api has no run: its skill is absent
  const engine = await start(1, [withExtras([{ ...extraReviewer, skills: mine }, { ...extraReviewer, key: 'usabilidad', name: 'Usabilidad', type: 'ux', profile: 'd' }])]);
  settings = { ...settings, autoResume: true };
  await clock.advance(5 * MIN);
  await engine.idle();

  const row = rows(engine.db)[0]!;
  expect(row).toMatchObject({ status: 'needs_human', needsHumanKind: 'reviewers_failed', resumeAt: null });
  expect(row.needsHumanReason).toContain('no reviewer gave a verdict in review 1');
  expect(row).toMatchObject({ needsHumanCode: 'epic.stop.reviewersFailed', needsHumanParams: { round: 1 } });
  expect(row.needsHumanParams!.detail).toContain('reviewer: cannot verify · ');
  expect(row.needsHumanReason).toContain('reviewer: cannot verify');
  expect(row.needsHumanReason).toContain('seguridad-api: the skill mine (skills.review.review) is not installed for the seguridad-api');
  expect(row.needsHumanReason).toContain('usabilidad: ran out of usage on option o');
  expect(labelsOf(1)).toEqual(['carrier:status:needs-human']);
  expect(fakeQuota.asked).toEqual([]);
  await clock.advance(24 * HOUR);
  expect(rows(engine.db)[0]).toMatchObject({ status: 'needs_human', needsHumanKind: 'reviewers_failed', autoResumes: 0 });
  expect(eventTypes(engine.db)).not.toContain('auto_resume_scheduled');
});

// --- a decided round of several is recorded as an event of the epic: how many gave a verdict of how many were configured, and why each other gave none ---

const roundsDecidedOf = (db: Db) => eventsOf(db).filter((e) => e.type === 'round_decided').map((e) => e.data);

test('each round of an epic records its own, and a round with no verdict at all records none given out of the configured', async () => {
  const engine = await roundOf(
    (task) => (task.context.round === 1 ? bySlot({ reviewer: gives(asks('x')), 'seguridad-api': cannotConclude })(task) : cannotConclude(task)),
    { fix: (task) => (pull(50, { headSha: HEAD2 }), fixDone(task, HEAD2)) },
  );

  expect(roundsDecidedOf(engine.db).map((d) => [(d as { round: number }).round, (d as { decision: string }).decision, (d as { given: number }).given, (d as { of: number }).of])).toEqual([[1, 'changes_requested', 1, 2], [2, 'failed', 0, 2]]);
  expect(rows(engine.db)[0]).toMatchObject({ status: 'needs_human', needsHumanKind: 'reviewers_failed' });
});

test('a round repeated on a moved head is not decided: only the round decided on the new head is recorded', async () => {
  const late = lateOpen();
  let moved = false;
  const engine = await roundOf((task) => {
    if (task.context.pr!.headSha === SHA && task.reviewer === 'reviewer') {
      if (!moved) pull(50, { headSha: HEAD2 });
      moved = true;
      return verdictBy({ reviewer: ok }, late.when)(task);
    }
    return task.context.pr!.headSha === SHA ? { exit: 'hang' } : verdictBy({ reviewer: ok, 'seguridad-api': ok })(task);
  }, { late });

  expect(roundsDecidedOf(engine.db)).toEqual([{ round: 1, headSha: HEAD2, decision: 'completed', given: 2, of: 2, none: [] }]);
});

// --- a reviewer whose blockers are still open and who gives no verdict is not agreement (ADR 0048) ---

const toHead2 = (task: AgentTask) => (pull(50, { headSha: HEAD2 }), fixDone(task, HEAD2));
// Round 1 is `first`, any later round `later`: each a map of the verdict of its slot.
const inRounds = (first: Record<string, (task: AgentTask) => Behavior>, later: Record<string, (task: AgentTask) => Behavior>) => (task: AgentTask) => bySlot(task.context.round === 1 ? first : later)(task);

test('a reviewer that asked for changes and gives no verdict in a later round keeps its blockers open: with every verdict that came completed the epic stops in reviewers_failed naming it, and no fix runs', async () => {
  const engine = await roundOf(inRounds({ reviewer: gives(ok), 'seguridad-api': gives(asks('use the helper', 'B1')) }, { reviewer: gives(ok), 'seguridad-api': cannotConclude }), { fix: toHead2 });

  expect(runner.tasks.map((t) => t.stage)).toEqual(['ship', 'review', 'review', 'fix', 'review', 'review']);
  const row = rows(engine.db)[0]!;
  expect(row).toMatchObject({ status: 'needs_human', needsHumanKind: 'reviewers_failed', round: 2 });
  expect(row.needsHumanReason).toContain('seguridad-api asked for changes before, its blockers are still open, and it gave no verdict (cannot verify)');
  expect(row).toMatchObject({ needsHumanCode: 'epic.stop.reviewersNotAgreed', needsHumanParams: { round: 2, detail: 'seguridad-api: cannot verify' } });
  expect(row.needsHumanReason).not.toContain('reviewer:');
  expect(labelsOf(1)).toEqual(['carrier:status:needs-human']);
});

test('the reviewer with open blockers that goes silent also stops the round when the others\' verdicts carry observations, which are not passed to the author', async () => {
  const engine = await roundOf(inRounds({ reviewer: gives(ok), 'seguridad-api': gives(asks('use the helper', 'B1')) }, { reviewer: gives({ ...ok, observations: [{ title: 'rename' }] }), 'seguridad-api': cannotConclude }), { fix: toHead2 });

  expect(runner.tasks.filter((t) => t.stage === 'fix')).toHaveLength(1);
  expect(rows(engine.db)[0]).toMatchObject({ status: 'needs_human', needsHumanKind: 'reviewers_failed' });
});

// Two reviewers on two accounts: the mandatory one on `spare`, the extra one on `claude`.
const claudeEagerAccount = { harness: 'claude' as const, model: 'opus', configDir: '/cfg/claude' };
const spareLazyAccount = { harness: 'codex' as const, model: 'gpt', configDir: '/cfg/spare' };
const onTwoAccounts = (over: Partial<EffectiveRepoConfig> = {}, extra: object = {}) => twoReviewers({
  providers: { claude: claudeEagerAccount, spare: spareLazyAccount } as any,
  agents: { author: { profile: 'a', option: 'claude', ...claudeEagerAccount }, reviewer: { profile: 'b', option: 'spare', ...spareLazyAccount }, extraReviewers: [{ ...extraReviewer, option: 'claude', ...claudeEagerAccount, ...extra }] } as EffectiveRepoConfig['agents'],
  ...over,
});

test('with no verdict and every failure a quota one the epic stops with usage_limit, not reviewers_failed, wakes when the last window comes back, and auto-resume resumes it', async () => {
  fakeQuota.snapshots['/cfg/spare'] = full('codex', 5 * MIN + 2 * HOUR);
  fakeQuota.snapshots['/cfg/claude'] = full('claude', 5 * MIN + 3 * HOUR);
  github.ready = { 'AshuLab/a': ready(1) };
  pull(50);
  runner.behavior = (task) => (task.stage === 'ship' ? { write: completed(task) } : ranOut(task));
  const engine = await start(1, [onTwoAccounts()]);
  settings = { ...settings, autoResume: true };
  await clock.advance(5 * MIN);
  await vi.waitFor(() => expect(rows(engine.db)[0]).toMatchObject({ status: 'needs_human' }));

  const WAKE_LAST = 5 * MIN + 3 * HOUR; // the window of the last of them to come back
  expect(rows(engine.db)[0]).toMatchObject({ needsHumanKind: 'usage_limit', resumeAt: WAKE_LAST });
  expect(rows(engine.db)[0]!.needsHumanReason).toContain('no reviewer gave a verdict, every one ran out of usage');
  expect(rows(engine.db)[0]).toMatchObject({ needsHumanCode: 'epic.stop.usageLimit', needsHumanParams: { cause: 'quota', runs: 2, stage: 'review' } });
  expect(rows(engine.db)[0]!.needsHumanReason).toContain('--reviewer <option>');
  expect(rows(engine.db)[0]!.needsHumanReason).toContain('--extra-reviewer-option "seguridad-api=<option>"');
  expect(rows(engine.db)[0]!.needsHumanReason).not.toContain('--seguridad-api');
  expect(rows(engine.db)[0]).toMatchObject({ needsHumanParams: { role: 'reviewer', flag: '--reviewer <option>', roles: 'reviewer,seguridad-api', outOptions: expect.stringMatching(/^(spare,claude|claude,spare)$/) } });
  expect(fakeQuota.asked.map((t) => t.configDir).sort()).toEqual(['/cfg/claude', '/cfg/spare']);
  expect(eventsOf(engine.db).filter((e) => e.type === 'auto_resume_scheduled').map((e) => e.data)).toEqual([{ resumeAt: WAKE_LAST }]);

  // Both windows are back at the poll after the last one: the epic reviews again, every slot.
  fakeQuota.snapshots['/cfg/spare'] = back('codex');
  fakeQuota.snapshots['/cfg/claude'] = back();
  runner.behavior = () => ({ exit: 'hang' });
  await clock.advance(3 * HOUR);
  await vi.waitFor(() => expect(rows(engine.db)[0]).toMatchObject({ status: 'running', stage: 'review', autoResumes: 1, resumeAt: null }));
  expect(eventTypes(engine.db)).toContain('auto_resumed');
});

test('a quota failure with another failure is no quota stop: the epic stops with reviewers_failed', async () => {
  github.ready = { 'AshuLab/a': ready(1) };
  pull(50);
  runner.behavior = (task) => (task.stage === 'ship' ? { write: completed(task) } : bySlot({ reviewer: ranOut, 'seguridad-api': cannotConclude })(task));
  const engine = await start(1, [onTwoAccounts()]);
  await clock.advance(5 * MIN);
  await engine.idle();

  expect(rows(engine.db)[0]).toMatchObject({ status: 'needs_human', needsHumanKind: 'reviewers_failed' });
});

test('each extra reviewer keeps its own failover and retry state: a usage limit moves only that slot, on its own steps or the reviewer role\'s, and what one slot spends does not count against the other', async () => {
  const codex = { harness: 'codex' as const, model: 'gpt', configDir: '/cfg/codex' };
  const spare = { harness: 'agy' as const, model: 'flash' };
  const config = twoReviewers({
    providers: { claude: claudeEagerAccount, codex, spare } as any,
    failover: { roles: { reviewer: [{ provider: 'claude' }] } },
    agents: { author: { profile: 'a', option: 'claude', ...claudeEagerAccount }, reviewer: { profile: 'b', option: 'codex', ...codex }, extraReviewers: [{ ...extraReviewer, option: 'claude', ...claudeEagerAccount, failover: [{ provider: 'spare' }] }] } as EffectiveRepoConfig['agents'],
  });
  let extraRuns = 0;
  github.ready = { 'AshuLab/a': ready(1) };
  pull(50);
  runner.behavior = (task) => {
    if (task.stage === 'ship') return { write: completed(task) };
    if (task.reviewer === 'reviewer') return task.option === 'codex' ? ranOut(task) : { exit: 'hang' }; // runs out at once, moves on to claude
    if (task.option === 'claude') return ++extraRuns === 1 ? crashes() : ranOut(task); // crashes, is retried on its own, then runs out and moves to its own step
    return { exit: 'hang' };
  };
  const engine = await start(1, [config]);
  await clock.advance(5 * MIN);
  await vi.waitFor(() => expect(runner.tasks.filter((t) => t.reviewer === 'seguridad-api').map((t) => t.option)).toEqual(['claude', 'claude', 'spare']));
  expect(eventsOf(engine.db).filter((e) => e.type === 'option_switched').map((e) => e.data)).toMatchObject([{ role: 'reviewer', from: 'codex', to: 'claude' }, { role: 'seguridad-api', from: 'claude', to: 'spare' }]);
  expect(runner.tasks.filter((t) => t.reviewer === 'reviewer').map((t) => t.option)).toEqual(['codex', 'claude']); // never delayed or moved by the other's
  expect(rows(engine.db)[0]).toMatchObject({ status: 'running', stage: 'review' });
});

// --- the lead reviewer: it reviews once after the reviewers agree, on the head they agreed on, and completes the epic ---

const leadAgent = { profile: 'e', option: 'o', harness: 'claude' as const, model: 'm' };
const leadSkills = { review: { name: 'my-lead', named: true }, publish: null };
const withLead = (config: EffectiveRepoConfig = repos[0]!, lead: Partial<typeof leadAgent> & { sharedIdentity?: true } = leadAgent): EffectiveRepoConfig => ({
  ...config,
  skills: { ...resolveSkills(solveSkills), lead: leadSkills },
  agents: { ...config.agents, leadReviewer: { ...leadAgent, ...lead } } as EffectiveRepoConfig['agents'],
});
const leadTasks = () => runner.tasks.filter((t) => t.stage === 'lead');
// The lead answers on the head it was given with `verdict`.
const leadSays = (verdict: object) => (task: AgentTask): Behavior => ({ write: result(task, { ...verdict, pr: { number: 50, headSha: task.context.pr!.headSha } }) });
// ship -> the reviewers answer with `review` -> (a fix with `fix`) -> the lead answers with `lead`.
async function leadFlow(review: (task: AgentTask) => Behavior, lead: (task: AgentTask) => Behavior, { config = withLead(twoReviewers()), fix = (() => ({ exit: 'stopped' })) as (task: AgentTask) => Behavior, labels = undefined as EngineSettings['labels'] | undefined } = {}) {
  github.ready = { 'AshuLab/a': ready(1) };
  pull(50);
  runner.behavior = (task) => (task.stage === 'ship' ? { write: completed(task) } : task.stage === 'review' ? review(task) : task.stage === 'lead' ? lead(task) : fix(task));
  const engine = await start(1, [config]);
  if (labels) settings.labels = labels;
  await clock.advance(5 * MIN);
  await engine.idle();
  return engine;
}
const bothAgree = verdictBy({ reviewer: { ...ok, summary: 'tickets covered' }, 'seguridad-api': { ...ok, summary: 'migration reversible' } });
const hang = () => ({ exit: 'stopped' as const }); // the run ends interrupted: the epic stays where it is

test('an epic with one reviewer and a lead goes to the lead too, and its checkout is the lead\'s own, not the reviewer\'s', async () => {
  const engine = await leadFlow(verdictBy({ reviewer: ok }), hang, { config: withLead() });

  expect(rows(engine.db)[0]).toMatchObject({ stage: 'lead', leadRound: 1, reviewedSha: SHA });
  expect(leadTasks().map((t) => t.workspace)).toEqual(['/work/AshuLab/a/1/lead-50']);
  expect(runner.tasks.find((t) => t.stage === 'review')!.workspace).toBe('/work/AshuLab/a/1/reviewer-50');
});

test('the observations pass that ends with the head the reviewers agreed on sends the epic to the lead, on that head', async () => {
  const engine = await leadFlow(
    verdictBy({ reviewer: { ...ok, observations: [{ title: 'rename it' }] }, 'seguridad-api': ok }),
    hang,
    { fix: (task) => fixDone(task, SHA) },
  );

  expect(runner.tasks.map((t) => t.stage)).toEqual(['ship', 'review', 'review', 'fix', 'lead']);
  expect(rows(engine.db)[0]).toMatchObject({ status: 'running', stage: 'lead', leadRound: 1, reviewedSha: SHA, observationsPassAt: 5 * MIN });
  expect(leadTasks()[0]!.context.pr!.headSha).toBe(SHA);
});

test('the lead runs the skill resolved for it, with the shared-identity flag of its own profile, and is given the summaries of the reviewers that agreed', async () => {
  await leadFlow(bothAgree, hang, { config: withLead(twoReviewers(), { sharedIdentity: true }) });

  const [lead] = leadTasks();
  expect(lead!.skills!.lead).toEqual(leadSkills);
  expect(lead!.sharedIdentity).toBe(true); // the lead's profile is the author's, whatever the epic's own flag says
  expect(lead!.context.reviewerSummaries).toEqual([{ reviewer: 'reviewer', summary: 'tickets covered' }, { reviewer: 'seguridad-api', summary: 'migration reversible' }]);
  expect(lead!.context.previousSummaries).toEqual([]);
  const prompt = buildPrompt(lead!);
  expect(prompt).toContain('You are the lead reviewer');
  expect(prompt).toContain('Invoke /my-lead');
  expect(prompt).toContain('- seguridad-api: migration reversible');
});

test.each([
  ['a lead that did not submit one', { approval: { submitted: false } }, false],
])('%s does not block the flow: the epic is ready for test all the same', async (_name, extra, submitted) => {
  const engine = await leadFlow(bothAgree, leadSays({ ...ok, ...extra }));

  expect(rows(engine.db)[0]).toMatchObject({ status: 'ready_for_test', approvedSha: SHA });
  expect(eventsOf(engine.db).filter((e) => e.type === 'lead_completed').map((e) => (e.data.approval as { submitted: boolean } | undefined)?.submitted)).toEqual([submitted]);
});

test('an approval on a result that is not a completed lead result is an invalid result, retried like any other, and records nothing', async () => {
  let runs = 0;
  const engine = await leadFlow(bothAgree, (task) => (++runs === 1 ? { write: result(task, { ...ok, stage: 'review', approval: { submitted: true }, pr: { number: 50, headSha: SHA } }) } : leadSays({ ...ok, approval: { submitted: true } })(task)));

  expect(executionsOf(engine.db).filter((e) => e.stage === 'lead').map((e) => [e.status, e.failureKind])).toEqual([['invalid_result', 'invalid_result'], ['finished', null]]);
  expect(rows(engine.db)[0]).toMatchObject({ status: 'ready_for_test', approvedSha: SHA });
  expect(eventsOf(engine.db).filter((e) => e.type === 'lead_completed')).toHaveLength(1);
});

test('a head that moves while the lead reviews sets its verdict aside and launches the lead again on the new head, not counted: the head the reviewers agreed on stays', async () => {
  const pushes = [HEAD2];
  const engine = await leadFlow(bothAgree, (task) => {
    const next = pushes.shift();
    if (next) pull(50, { headSha: next });
    return leadSays(ok)(task);
  });

  expect(leadTasks().map((t) => [t.context.round, t.context.pr!.headSha, t.workspace])).toEqual([[1, SHA, '/work/AshuLab/a/1/lead-50'], [1, HEAD2, '/work/AshuLab/a/1/lead-50']]);
  expect(runner.tasks.filter((t) => t.stage === 'review')).toHaveLength(2); // the reviewers do not run again
  expect(rows(engine.db)[0]).toMatchObject({ status: 'ready_for_test', round: 1, leadRound: 1, prHeadSha: HEAD2, reviewedSha: SHA, approvedSha: HEAD2, headRepeats: 0 });
  expect(eventsOf(engine.db).filter((e) => e.type === 'review_repeated').map((e) => e.data)).toMatchObject([{ stage: 'lead', round: 1, from: SHA, to: HEAD2, repeats: 1 }]);
  expect(engine.db.select().from(callerResults).all().filter((r) => r.outcome === 'superseded')).toHaveLength(1);
  expect(eventsOf(engine.db).filter((e) => e.type === 'lead_completed').map((e) => e.data.headSha)).toEqual([HEAD2]); // the verdict set aside records no approval
});

test('a third head that moves in a row while the lead reviews stops the epic in pr_invalid, with the two repeats counted by the lead\'s reviews and nothing approved', async () => {
  const pushes = [HEAD2, HEAD3, HEAD4];
  const engine = await leadFlow(bothAgree, (task) => {
    const next = pushes.shift();
    if (next) pull(50, { headSha: next });
    return leadSays(ok)(task);
  });

  expect(leadTasks()).toHaveLength(3);
  expect(rows(engine.db)[0]).toMatchObject({ status: 'needs_human', needsHumanKind: 'pr_invalid', headRepeats: 2, reviewedSha: SHA, approvedSha: null });
  expect(rows(engine.db)[0]!.needsHumanReason).toContain('changed during the review 3 times in a row');
  expect(eventsOf(engine.db).filter((e) => e.type === 'lead_completed')).toEqual([]);
});

test('the lead\'s stage label is applied while the epic is in the stage lead, replaces the review\'s, and goes with the stage; the label is created like the others', async () => {
  const labels = { ...defaultLabels, stages: { review: 'carrier:reviewing', lead: 'carrier:stage:lead-reviewing' } };
  const engine = await leadFlow(bothAgree, hang, { labels });

  expect(rows(engine.db)[0]).toMatchObject({ status: 'running', stage: 'lead', labelPending: false });
  expect([...labelsOf(1)].sort()).toEqual(['carrier:stage:lead-reviewing', 'carrier:status:running']);
  expect(github.repoLabels['AshuLab/a']).toContain('carrier:stage:lead-reviewing');
});

// --- the lead asks for changes: the author fixes with the lead's blockers and only the lead reviews again, up to limits.maxLeadRounds ---

const leadAsks = (title: string, extra: object = {}) => leadSays({ outcome: 'changes_requested', blockers: [{ id: 'L1', title }], ...extra });
// The author's fix commits: the pull request has `head` and the fix says so.
const fixTo = (head: string) => (task: AgentTask): Behavior => {
  pull(50, { headSha: head });
  return { write: completed(task, { number: 50, headSha: head }) };
};
// The lead asks `asks` times, then completes; each fix commits the next head of `heads`.
const leadAfter = (asks: number, heads = [HEAD2, HEAD3, HEAD4]) => {
  let given = 0;
  return {
    lead: (task: AgentTask) => (++given <= asks ? leadAsks(`blocker ${given}`)(task) : leadSays(ok)(task)),
    fix: (task: AgentTask) => fixTo(heads.shift()!)(task),
  };
};

test('a lowered maxLeadRounds stops the epic at the next decision', async () => {
  const lower = leadAfter(5);
  const engine = await leadFlow(bothAgree, (task) => {
    if (leadTasks().length === 2) settings.maxLeadRounds = 2;
    return lower.lead(task);
  }, { fix: lower.fix });
  expect(leadTasks()).toHaveLength(2);
  expect(rows(engine.db)[0]).toMatchObject({ status: 'needs_human', needsHumanKind: 'lead_limit', leadRound: 2 });
  expect(rows(engine.db)[0]!.needsHumanReason).toContain('2 reviews');
  expect(rows(engine.db)[0]).toMatchObject({ needsHumanCode: 'epic.stop.leadLimit', needsHumanParams: { limit: 2 } });
});

test('the lead\'s observations are kept with its result and are not sent to the author, and are not counted as left unanswered', async () => {
  const observations = [{ id: 'O1', title: 'a name could be clearer' }];
  const { fix } = leadAfter(1);
  let given = 0;
  const engine = await leadFlow(bothAgree, (task) => (++given === 1 ? leadAsks('blocker 1')(task) : leadSays({ ...ok, observations })(task)), { fix });

  const fixTask = runner.tasks.find((t) => t.stage === 'fix')!;
  expect(fixTask.context.blockers).toEqual([{ id: 'L1', title: 'blocker 1' }]);
  expect(fixTask.context.observations).toBeUndefined();
  expect(buildPrompt(fixTask)).not.toContain('a name could be clearer');
  const stored = engine.db.select().from(callerResults).all().filter((r) => leadTasks().some((t) => t.executionId === r.executionId));
  expect(stored.map((r) => (JSON.parse(r.result) as { observations: unknown }).observations)).toEqual([undefined, observations]);
  expect(rows(engine.db)[0]).toMatchObject({ status: 'ready_for_test', unansweredObservations: null, unansweredReason: null });
  expect(eventsOf(engine.db).filter((e) => e.type === 'lead_completed').map((e) => e.data.observations)).toEqual([observations]); // shown with the event the lead's completion leaves
});

test('the reviewers\' own observations pass is still the observations pass: a lead after it that asks for changes gets only its blockers, never the reviewers\' observations', async () => {
  const observations = [{ id: 'O1', title: 'from a reviewer' }];
  let given = 0;
  const heads = [HEAD2, HEAD3];
  const engine = await leadFlow(
    verdictBy({ reviewer: { ...ok, observations }, 'seguridad-api': ok }),
    (task) => (++given === 1 ? leadAsks('blocker 1')(task) : leadSays(ok)(task)),
    { fix: (task) => fixTo(heads.shift()!)(task) },
  );

  const fixes = runner.tasks.filter((t) => t.stage === 'fix');
  expect(fixes.map((t) => [t.context.observations?.map((o) => o.title), t.context.blockers?.map((b) => b.title)])).toEqual([[['from a reviewer'], undefined], [undefined, ['blocker 1']]]);
  expect(rows(engine.db)[0]).toMatchObject({ status: 'ready_for_test', leadRound: 2 });
});

// A resume after the lead stopped the epic in lead_limit: the exchange starts over.
const lead3 = () => {
  const { fix } = leadAfter(0);
  return leadFlow(bothAgree, (task) => leadAsks(`blocker ${leadTasks().length}`)(task), { fix });
};
// The person puts `ready` back and resumes from `from`; what ran before is forgotten.
const resumeLead = async (engine: Awaited<ReturnType<typeof start>>, from: 'review' | 'fix') => {
  runner.tasks.length = 0;
  await clock.advance(MIN); // the person comes back later: the new attempt starts after the executions of the old one
  github.ready = { 'AshuLab/a': ready(1) };
  await resumeFrom(engine, from);
};

test('a resume at fix of an epic that stopped in lead_limit clears the lead round and the approved head, gives the fix the lead\'s latest blockers, and the fix goes back to the reviewers\' round, not to the lead', async () => {
  const engine = await lead3();
  expect(rows(engine.db)[0]).toMatchObject({ needsHumanKind: 'lead_limit', leadRound: 3 });
  const fixes: AgentTask[] = [];
  runner.behavior = (task) => (task.stage === 'fix' ? (fixes.push(task), fixTo(HEAD4)(task)) : { exit: 'stopped' });
  await resumeLead(engine, 'fix');
  await engine.idle();

  expect(fixes).toHaveLength(1);
  expect(fixes[0]!.context.blockers).toEqual([{ id: 'L1', title: 'blocker 3' }]);
  expect(fixes[0]!.context.observations).toBeUndefined();
  expect(runner.tasks.map((t) => t.stage)).toEqual(['fix', 'review', 'review']);
  expect(rows(engine.db)[0]).toMatchObject({ status: 'running', stage: 'review', round: 2, leadRound: null, approvedSha: null });
});

test('after such a resume the lead gets its maxLeadRounds again once the reviewers agree', async () => {
  const engine = await lead3();
  const late = lateOpen(); // the reviewers answer once the resume is done
  runner.behavior = (task) => (task.stage === 'fix' ? fixTo(HEAD4)(task) : task.stage === 'review' ? verdictBy({ reviewer: ok, 'seguridad-api': ok }, late.when)(task) : leadAsks(`again ${leadTasks().length}`)(task));
  await resumeLead(engine, 'fix');
  late.open();
  await engine.idle();

  expect(runner.tasks.map((t) => t.stage)).toEqual(['fix', 'review', 'review', 'lead', 'fix', 'lead', 'fix', 'lead']);
  expect(rows(engine.db)[0]).toMatchObject({ status: 'needs_human', needsHumanKind: 'lead_limit', leadRound: 3 });
});

test('a restart that finds the epic in the stage lead with no lead execution launches the lead, never ship', async () => {
  const db = open();
  seedEpic(db, 1, { stage: 'lead', round: 1, prNumber: 50, prHeadSha: SHA, reviewedSha: SHA, leadRound: 1, config: withLead(twoReviewers()) });
  pull(50);
  runner.behavior = () => ({ exit: 'hang' });
  await start(1);

  expect(runner.tasks.map((t) => [t.stage, t.reviewer])).toEqual([['lead', 'lead']]);
  expect(rows(db)[0]).toMatchObject({ stage: 'lead' });
});

test('a restart that finds the lead running when the engine died resumes its session in its own slot', async () => {
  const db = open();
  seedEpic(db, 1, { stage: 'lead', round: 1, prNumber: 50, prHeadSha: SHA, reviewedSha: SHA, leadRound: 1, config: withLead(twoReviewers()) });
  seedExecution(db, 'l1', 1, { stage: 'lead', reviewer: 'lead', round: 1, headSha: SHA, status: 'running', startedAt: 1 });
  pull(50);
  runner.behavior = () => ({ exit: 'hang' });
  await start(1);

  expect(runner.tasks.map((t) => [t.stage, t.reviewer, t.resumeSession])).toEqual([['lead', 'lead', 's-l1']]);
  expect(statusOf(db, 'l1')).toBe('interrupted');
});

// --- the lead's failures: it names the lead when it stops the epic, quota has its own failover and wake-up, and its skills are checked at every launch ---

// The lead on `claude` (the fake quota knows its account) with `spare` to move to; the roles of the failover are the test's.
const leadOnClaude = (roles?: { reviewer?: { provider: string }[]; leadReviewer?: { provider: string }[] }): EffectiveRepoConfig => ({
  ...withLead(twoReviewers(), { option: 'claude', ...claudeAccount, profile: 'e' }),
  providers: { claude: claudeAccount, spare: spareAccount } as any,
  ...(roles && { failover: { roles } }),
});
const runsOut = (...options: string[]) => (task: AgentTask) => outOf(...options)(task, { exit: 'stopped' });

test('a lead that cannot conclude stops the epic with agent_needs_human, its reason names the lead and keeps what it said', async () => {
  const engine = await leadFlow(bothAgree, (task) => ({ write: result(task, { outcome: 'needs_human', reason: 'the migration cannot be verified' }) }));

  expect(rows(engine.db)[0]).toMatchObject({ status: 'needs_human', needsHumanKind: 'agent_needs_human' });
  expect(rows(engine.db)[0]!.needsHumanReason).toBe('the lead reviewer cannot conclude: the migration cannot be verified');
  expect(rows(engine.db)[0]).toMatchObject({ needsHumanCode: 'epic.stop.leadCannotConclude', needsHumanParams: { reason: 'the migration cannot be verified' } });
});

test('a usage limit of the lead moves it through failover.roles.leadReviewer, and with no step left the epic stops with usage_limit naming the lead and the way to restart it', async () => {
  const engine = await leadFlow(bothAgree, runsOut('claude', 'spare'), { config: leadOnClaude({ leadReviewer: [{ provider: 'spare' }] }) });

  expect(leadTasks().map((t) => t.option)).toEqual(['claude', 'spare']);
  expect(rows(engine.db)[0]).toMatchObject({ status: 'needs_human', needsHumanKind: 'usage_limit', stage: 'lead', leadRound: 1 });
  const reason = rows(engine.db)[0]!.needsHumanReason!;
  expect(reason).toContain('the lead execution ran out of usage on option spare');
  expect(reason).toContain('--lead <option>');
  expect(reason).toContain('no step left in failover');
  expect(eventsOf(engine.db).filter((e) => e.type === 'option_switched').map((e) => e.data)).toMatchObject([{ role: 'lead', from: 'claude', to: 'spare', stage: 'lead' }]);
});

test('with no steps of its own the lead takes failover.roles.reviewer', async () => {
  const engine = await leadFlow(bothAgree, (task) => outOf('claude')(task, leadSays(ok)(task)), { config: leadOnClaude({ reviewer: [{ provider: 'spare' }] }) });

  expect(leadTasks().map((t) => t.option)).toEqual(['claude', 'spare']);
  expect(rows(engine.db)[0]).toMatchObject({ status: 'ready_for_test' });
});

// The lead runs out on `claude`; the fake quota says its window is back at WAKE.
async function leadStoppedForQuota(config = leadOnClaude()) {
  fakeQuota.snapshots['/cfg/claude'] = full('claude', WAKE);
  github.ready = { 'AshuLab/a': ready(1) };
  pull(50);
  runner.behavior = (task) => (task.stage === 'ship' ? { write: completed(task) } : task.stage === 'review' ? bothAgree(task) : runsOut('claude')(task));
  const engine = await start(1, [config]);
  settings = { ...settings, autoResume: true };
  await clock.advance(5 * MIN);
  await vi.waitFor(() => expect(rows(engine.db)[0]).toMatchObject({ status: 'needs_human', needsHumanKind: 'usage_limit' }));
  runner.behavior = (task) => (task.stage === 'lead' ? leadSays(ok)(task) : { exit: 'stopped' });
  return engine;
}

test('a quota stop of the lead schedules the wake-up from the lead\'s own account, and the epic wakes up at the stage lead with its lead round kept and no review round repeated', async () => {
  const engine = await leadStoppedForQuota();
  expect(rows(engine.db)[0]).toMatchObject({ stage: 'lead', leadRound: 1, resumeAt: WAKE, reviewedSha: SHA });
  expect(fakeQuota.asked).toEqual([{ provider: 'claude', configDir: '/cfg/claude' }]);
  const before = runner.tasks.length;

  fakeQuota.snapshots['/cfg/claude'] = back();
  await clock.advance(WAKE - clock.now() + 5 * MIN);
  await engine.idle();

  expect(runner.tasks.slice(before).map((t) => [t.stage, t.reviewer, t.option, t.context.round])).toEqual([['lead', 'lead', 'claude', 1]]);
  expect(eventsOf(engine.db).filter((e) => e.type === 'auto_resumed').map((e) => e.data)).toMatchObject([{ stage: 'lead', option: 'claude', resumeAt: WAKE, count: 1 }]);
  expect(rows(engine.db)[0]).toMatchObject({ status: 'ready_for_test', round: 1, leadRound: 1, resumeStage: null, resumeAt: null, approvedSha: SHA });
});

test('an author fix of the lead\'s exchange that ran out of usage wakes up in the stage fix with the lead round kept, and when it ends the lead reviews again with one more round, not the reviewers', async () => {
  fakeQuota.snapshots['/cfg/claude'] = full('claude', WAKE);
  github.ready = { 'AshuLab/a': ready(1) };
  pull(50);
  const base = leadOnClaude();
  const config = { ...base, agents: { ...base.agents, author: { profile: 'a', option: 'claude', ...claudeAccount } } } as EffectiveRepoConfig;
  runner.behavior = (task) => (task.stage === 'ship' ? { write: completed(task) } : task.stage === 'review' ? bothAgree(task) : task.stage === 'lead' ? leadAsks('blocker')(task) : runsOut('claude')(task));
  const engine = await start(1, [config]);
  settings = { ...settings, autoResume: true };
  await clock.advance(5 * MIN);
  await vi.waitFor(() => expect(rows(engine.db)[0]).toMatchObject({ status: 'needs_human', needsHumanKind: 'usage_limit', stage: 'fix', leadRound: 1 }));
  const before = runner.tasks.length;
  runner.behavior = (task) => (task.stage === 'lead' ? leadSays(ok)(task) : fixTo(HEAD2)(task));

  fakeQuota.snapshots['/cfg/claude'] = back();
  await clock.advance(WAKE - clock.now() + 5 * MIN);
  await engine.idle();

  expect(runner.tasks.slice(before).map((t) => t.stage)).toEqual(['fix', 'lead']);
  expect(rows(engine.db)[0]).toMatchObject({ status: 'ready_for_test', round: 1, leadRound: 2, approvedSha: HEAD2 });
});

test('the wake-up of the lead waits while its window is at 100% and does not touch the reviewers\' account', async () => {
  const engine = await leadStoppedForQuota();
  const before = runner.tasks.length;
  fakeQuota.snapshots['/cfg/claude'] = full('claude', 9 * HOUR);
  await clock.advance(WAKE - clock.now() + 5 * MIN);

  expect(runner.tasks).toHaveLength(before);
  expect(rows(engine.db)[0]).toMatchObject({ status: 'needs_human', stage: 'lead', resumeAt: 9 * HOUR, autoResumes: 0 });
});

test('a wake-up of the lead stops with skill_missing when its named skill is absent now, and starts no run', async () => {
  const engine = await leadStoppedForQuota();
  const before = runner.tasks.length;
  skills.answers['my-lead'] = 'absent';
  fakeQuota.snapshots['/cfg/claude'] = back();
  await clock.advance(WAKE - clock.now() + 5 * MIN);
  await engine.idle();

  expect(runner.tasks).toHaveLength(before);
  expect(rows(engine.db)[0]).toMatchObject({ status: 'needs_human', needsHumanKind: 'skill_missing' });
});

test('a restart that changes the lead\'s option checks the skills for that option\'s harness', async () => {
  const named = { ...everyRole()[0]!, skills: { ...resolveSkills(solveSkills), lead: leadSkills } };
  const engine = await start(1, [named]);
  stoppedAt(engine.db, 'review', { config: named, authorOption: 'codex', reviewerOption: 'codex' });
  runner.behavior = (task) => (task.stage === 'review' ? verdictBy({ reviewer: ok, 'seguridad-api': ok, 'usabilidad': ok })(task) : { exit: 'stopped' });
  skills.has = async (harness) => (harness === 'claude' ? 'absent' : 'present'); // the lead moves to claude, where its skill is not found
  void engine.resumeEpic('AshuLab/a', 1, { from: 'review', lead: 'claude' }).catch(() => {}); // it stops at the lead, so the resume never sees the epic stay running
  await flush();
  await clock.advance(5 * MIN);
  await engine.idle();

  expect(runner.tasks.filter((t) => t.stage === 'lead')).toEqual([]);
  expect(rows(engine.db)[0]).toMatchObject({ status: 'needs_human', needsHumanKind: 'skill_missing' });
});

// --- triage: an issue a person labelled, whose route is the labels the agent leaves on it (ADR 0113) ---

const labelled = (...labels: string[]) => { github.issues['AshuLab/a#1'] = { state: 'open', labels }; };
const routes = { human: 'solve:triage:needs-human', full: 'solve:triage:needs-shaping' };
/** The triage leaves these labels on the issue and reports `outcome`; the stages after it hang. */
const triageLeaves = (labels: string[], outcome: object = { outcome: 'completed' }) => (task: AgentTask): Behavior => {
  if (task.stage !== 'triage') return { exit: 'hang' };
  labelsOf(task.epic).push(...labels);
  return { write: result(task, outcome) };
};
const stagesRun = () => runner.tasks.map((task) => task.stage);

test('an issue with only the trigger label runs triage beside the epic\'s worktree, and the ready it leaves takes the same row to ship as an epic', async () => {
  labelled('bug', 'carrier:triage');
  runner.behavior = triageLeaves(['solve:triage:contained', 'solve:ready']);
  const engine = await start(1);
  await clock.advance(5 * MIN);
  await vi.waitFor(() => expect(stagesRun()).toEqual(['triage', 'ship']));

  const [triage, ship] = runner.tasks as [AgentTask, AgentTask];
  expect(triage.context).not.toHaveProperty('triaged');
  expect(ship.context.triaged).toBe(true);
  expect(triage).toMatchObject({ epic: 1, profile: 'a', workspace: '/work/AshuLab/a/1/triage' });
  expect(ship.workspace).toBe('/work/AshuLab/a/1/author');
  expect(workspaces.triages).toEqual([{ repo: 'AshuLab/a', epic: 1, keep: false }]);
  expect(rows(engine.db)).toHaveLength(1);
  expect(rows(engine.db)[0]).toMatchObject({ status: 'running', stage: 'ship', resumeStage: null, labelPending: false });
  expect(labelsOf(1).toSorted()).toEqual(['bug', 'carrier:status:running', 'solve:epic', 'solve:triage:contained']);
});

/** `single` of every row the snapshot has of the issue, whichever list it is in. */
const singles = (db: Db) => {
  const { queue, epics, done, finished } = buildSnapshot(db, { now: clock.now(), maxConcurrentEpics: 1, maxReviews: 5, finishedWindowDays: 15, startedAt: 0, repos: 1, nextCheckAt: null, problem: null, paused: false, slices: () => null, version: 'x', pollIntervalMs: 1, labels: defaultLabels });
  return [...queue, ...epics, ...done, ...finished!].map((row) => row.single ?? false);
};

test('an issue triage judged contained is single from the queue to finished, with the trigger label long gone', async () => {
  labelled('carrier:triage');
  const engine = await start(0);
  await clock.advance(5 * MIN);
  expect(singles(engine.db)).toEqual([true]); // queued
  runner.behavior = triageLeaves(['solve:ready']);
  settings.maxConcurrentEpics = 1;
  await clock.advance(5 * MIN);
  await vi.waitFor(() => expect(stagesRun()).toEqual(['triage', 'ship']));
  expect(labelsOf(1)).not.toContain('carrier:triage');
  expect(singles(engine.db)).toEqual([true]); // building
  for (const row of [{ stage: 'review' }, { status: 'needs_human' }, { status: 'ready_for_test', finishedAt: clock.now() }, { status: 'queued', stage: null, finishedAt: null }, { status: 'merged', finishedAt: clock.now() }] as const) {
    engine.db.update(epics).set(row).run();
    expect(singles(engine.db)).toEqual([true]);
  }
});

test('an issue triage judged to need shaping is not single, while it is refined and after', async () => {
  labelled('carrier:triage');
  runner.behavior = triageLeaves([routes.full]);
  const engine = await start(1);
  await clock.advance(5 * MIN);
  await vi.waitFor(() => expect(stagesRun()).toEqual(['triage', 'refine']));
  expect(singles(engine.db)).toEqual([false]);
  engine.db.update(epics).set({ stage: 'ship' }).run();
  expect(singles(engine.db)).toEqual([false]);
});

test('an issue triage left to a person is still single, and one marked ready by hand never was', async () => {
  labelled('carrier:triage');
  runner.behavior = triageLeaves([routes.human]);
  const engine = await start(1);
  await clock.advance(5 * MIN);
  await vi.waitFor(() => expect(rows(engine.db)[0]).toMatchObject({ status: 'needs_human' }));
  expect(singles(engine.db)).toEqual([true]);
  engine.db.delete(executions).run();
  engine.db.update(epics).set({ status: 'running', stage: 'ship' }).run();
  expect(singles(engine.db)).toEqual([false]);
});

test('an issue with both the trigger label and ready goes straight to ship', async () => {
  labelled('solve:epic', 'carrier:triage', 'solve:ready');
  const engine = await start(1);
  await clock.advance(5 * MIN);
  await vi.waitFor(() => expect(stagesRun()).toEqual(['ship']));
  expect(runner.tasks[0]!.context).not.toHaveProperty('triaged');
  expect(labelsOf(1).toSorted()).toEqual(['carrier:status:running', 'solve:epic']);
  expect(rows(engine.db)).toHaveLength(1);
});

test('an issue marked ready while it waits for its triage goes to ship when its turn comes', async () => {
  labelled('carrier:triage');
  const engine = await start(0);
  await clock.advance(5 * MIN);
  expect(rows(engine.db)[0]).toMatchObject({ status: 'queued', resumeStage: 'triage' });
  labelsOf(1).push('solve:ready');
  settings.maxConcurrentEpics = 1;
  await clock.advance(5 * MIN);
  await vi.waitFor(() => expect(stagesRun()).toEqual(['ship']));
});

test('an issue that lost the trigger label before its turn is cancelled, and comes back to triage with the label', async () => {
  labelled('carrier:triage');
  const engine = await start(0);
  await clock.advance(5 * MIN);
  labelled();
  settings.maxConcurrentEpics = 1;
  await clock.advance(5 * MIN);
  expect(rows(engine.db)[0]).toMatchObject({ status: 'cancelled', cancelKind: 'ready_removed', cancelReason: 'triage label removed' });

  labelled('carrier:triage');
  await clock.advance(5 * MIN);
  await vi.waitFor(() => expect(stagesRun()).toEqual(['triage']));
});

const human = { needsHumanKind: 'triage_human', needsHumanCode: 'epic.stop.triageHuman', needsHumanParams: { label: 'carrier:triage' } };
const asked = { outcome: 'needs_human', reason: 'the issue is empty' };
test.each([
  ['needs-human', [routes.human], { outcome: 'completed' }, human],
  ['needs-human beside every other route: the safest wins', ['solve:ready', routes.full, routes.human], { outcome: 'completed' }, human],
  ['no route, and the agent says why', [], asked, { needsHumanKind: 'agent_needs_human', needsHumanReason: 'the issue is empty' }],
  ['no route, and the agent says it is done', [], { outcome: 'completed' }, { needsHumanKind: 'agent_needs_human', needsHumanCode: 'epic.stop.noRoute', needsHumanParams: { stage: 'triage' } }],
])('triage left %s: the issue stops for a person and never ships', async (_, left, outcome, stop) => {
  labelled('carrier:triage');
  runner.behavior = triageLeaves(left, outcome);
  const engine = await start(1);
  await clock.advance(5 * MIN);
  await engine.idle();
  expect(rows(engine.db)[0]).toMatchObject({ status: 'needs_human', stage: 'triage', ...stop });
  expect(labelsOf(1)).toContain('carrier:status:needs-human');
  expect(labelsOf(1)).not.toContain('solve:ready');
  expect(labelsOf(1)).not.toContain('carrier:triage');
  await clock.advance(5 * MIN);
  expect(stagesRun()).toEqual(['triage']);
});

test('ready on the issue goes to ship over needs-shaping, even when the agent reports that it needs a person', async () => {
  labelled('carrier:triage');
  runner.behavior = triageLeaves([routes.full, 'solve:ready'], asked);
  await start(1);
  await clock.advance(5 * MIN);
  await vi.waitFor(() => expect(stagesRun()).toEqual(['triage', 'ship']));
});

test('a triage with an unusable result is tried again in the worktree it had', async () => {
  labelled('carrier:triage');
  runner.behavior = (task) => (task.resumeSession ? { exit: 'hang' } : { sessionId: 's-1', write: '{nope' });
  const engine = await start(1);
  await clock.advance(5 * MIN);
  await vi.waitFor(() => expect(stagesRun()).toEqual(['triage', 'triage']));
  expect(workspaces.triages.map(({ keep }) => keep)).toEqual([false, true]);
  expect(executionsOf(engine.db).map(({ status }) => status)).toEqual(['invalid_result', 'running']);
});

test('what an earlier triage left is gone before the agent starts', async () => {
  labelled('carrier:triage', routes.human, routes.full);
  let seen: string[] = [];
  runner.behavior = () => ((seen = [...labelsOf(1)]), { exit: 'hang' });
  await start(1);
  await clock.advance(5 * MIN);
  await vi.waitFor(() => expect(runner.tasks).toHaveLength(1));
  expect(seen).toEqual(['carrier:status:running']);
});

test('a ready the agent set while triage runs survives a pending label write and a restart of the engine; one on an epic that ships does not', async () => {
  labelled('carrier:triage');
  const engine = await start(1);
  await clock.advance(5 * MIN);
  await vi.waitFor(() => expect(runner.tasks).toHaveLength(1));
  labelsOf(1).push('solve:ready');
  engine.db.update(epics).set({ labelPending: true }).run();
  await clock.advance(5 * MIN);
  expect(rows(engine.db)[0]).toMatchObject({ stage: 'triage', labelPending: false });
  expect(labelsOf(1)).toContain('solve:ready');

  engine.stop();
  runner.behavior = triageLeaves([]);
  const again = await start(1);
  await vi.waitFor(() => expect(stagesRun().at(-1)).toBe('ship'));
  expect(labelsOf(1)).not.toContain('solve:ready');

  labelsOf(1).push('solve:ready');
  again.db.update(epics).set({ labelPending: true }).run();
  await clock.advance(5 * MIN);
  expect(labelsOf(1)).not.toContain('solve:ready');
});

test.each([
  ['before the label was written', { stage: null, resumeStage: 'triage', labelPending: true }, 'triage'],
  ['after the stage was claimed', { stage: 'triage' }, 'triage'],
  ['between the route and refine', { stage: null, resumeStage: 'refine', labelPending: true }, 'refine'],
  ['after refine was claimed', { stage: 'refine' }, 'refine'],
  ['between the route and ship', { stage: null, labelPending: true }, 'ship'],
  ['after ship was claimed, before its run', { stage: 'ship' }, 'ship'],
] as const)('an engine cut %s goes on from there', async (_, extra, stage) => {
  labelled('solve:epic', 'solve:ready');
  const db = open();
  seedEpic(db, 1, extra);
  if (stage !== 'triage') {
    seedExecution(db, 'e0', 1, { stage: 'triage', status: 'finished' });
    db.insert(callerResults).values({ executionId: 'e0', outcome: 'completed', result: '{}' }).run();
  }
  await start(1);
  await clock.advance(5 * MIN);
  await vi.waitFor(() => expect(stagesRun()).toEqual([stage]));
});

test('an issue stopped by triage and closed on GitHub is cancelled at the next check', async () => {
  labelled('carrier:triage');
  runner.behavior = triageLeaves([routes.human]);
  const engine = await start(1);
  await clock.advance(5 * MIN);
  await engine.idle();
  github.issue('AshuLab/a', 1).state = 'closed';
  await clock.advance(5 * MIN);
  expect(rows(engine.db)[0]).toMatchObject({ status: 'cancelled', cancelKind: 'issue_closed' });
});

test.each([['ready', ['solve:ready']], ['refine', [routes.full]]])('an issue closed while its triage runs is cancelled, whatever the route it leaves: %s', async (_route, labels) => {
  labelled('carrier:triage');
  const leaves = triageLeaves(labels);
  runner.behavior = (task) => {
    github.issue('AshuLab/a', 1).state = 'closed';
    return leaves(task);
  };
  const engine = await start(1);
  await clock.advance(5 * MIN);
  await engine.idle();
  expect(runner.tasks.map((t) => t.stage)).toEqual(['triage']);
  expect(rows(engine.db)[0]).toMatchObject({ status: 'cancelled', cancelKind: 'issue_closed' });
});

test('a triage skill the account does not have stops the issue before any run, although it is Solve\'s default', async () => {
  labelled('carrier:triage');
  skills.answers = { triage: 'absent' };
  const engine = await start(1);
  await clock.advance(5 * MIN);
  await engine.idle();
  expect(rows(engine.db)[0]).toMatchObject({ status: 'needs_human', needsHumanKind: 'skill_missing' });
  expect(rows(engine.db)[0]!.needsHumanReason).toContain('triage');
  expect(executionsOf(engine.db)).toEqual([]);
});

// --- refine: what triage routed to needs-shaping, taken to an epic in one run ---

/** Triage routes to needs-shaping; refine then leaves these labels and reports `outcome`; ship hangs. */
const refineLeaves = (labels: string[], outcome: object = { outcome: 'completed' }) => (task: AgentTask): Behavior => {
  if (task.stage === 'triage') return { sessionId: 's-triage', ...triageLeaves([routes.full])(task) };
  if (task.stage !== 'refine') return { exit: 'hang' };
  labelsOf(task.epic).push(...labels);
  return { write: result(task, outcome) };
};

test('a needs-shaping route is refined on the same row, in a worktree and a session of its own, and the ready it leaves goes to ship', async () => {
  labelled('carrier:triage');
  runner.behavior = refineLeaves(['solve:epic', 'solve:ready']);
  const engine = await start(1);
  await clock.advance(5 * MIN);
  await vi.waitFor(() => expect(stagesRun()).toEqual(['triage', 'refine', 'ship']));
  expect(runner.tasks.map(({ resumeSession }) => resumeSession)).toEqual([undefined, undefined, undefined]);
  expect(workspaces.triages.map(({ keep }) => keep)).toEqual([false, false]);
  expect(rows(engine.db)).toHaveLength(1);
  expect(rows(engine.db)[0]).toMatchObject({ status: 'running', stage: 'ship', resumeStage: null });
});

test.each([
  ['and the agent says why', [], asked, { needsHumanReason: 'the issue is empty' }],
  ['and the agent says it is done', [], { outcome: 'completed' }, { needsHumanCode: 'epic.stop.noRoute', needsHumanParams: { stage: 'refine' } }],
  ['with another route on the issue', [routes.human], asked, { needsHumanReason: 'the issue is empty' }],
])('a refine that leaves no ready stops for a person, %s', async (_, left, outcome, stop) => {
  labelled('carrier:triage');
  runner.behavior = refineLeaves(left, outcome);
  const engine = await start(1);
  await clock.advance(5 * MIN);
  await engine.idle();
  expect(rows(engine.db)[0]).toMatchObject({ status: 'needs_human', stage: 'refine', needsHumanKind: 'agent_needs_human', ...stop });
  expect(stagesRun()).toEqual(['triage', 'refine']);
});

test('a ready set while refine runs survives a pending label write and a restart, which goes on in the worktree it had', async () => {
  labelled('carrier:triage');
  runner.behavior = (task) => (task.stage === 'triage' ? triageLeaves([routes.full])(task) : { sessionId: 's-refine', exit: 'hang' });
  const engine = await start(1);
  await clock.advance(5 * MIN);
  await vi.waitFor(() => expect(stagesRun()).toEqual(['triage', 'refine']));
  labelsOf(1).push('solve:ready');
  engine.db.update(epics).set({ labelPending: true }).run();
  await clock.advance(5 * MIN);
  expect(labelsOf(1)).toContain('solve:ready');

  engine.stop();
  runner.behavior = refineLeaves([]);
  await start(1);
  await vi.waitFor(() => expect(stagesRun()).toEqual(['triage', 'refine', 'refine', 'ship']));
  expect(runner.tasks[2]).toMatchObject({ resumeSession: 's-refine', context: { verifyStateFirst: true } });
  expect(workspaces.triages.map(({ keep }) => keep)).toEqual([false, false, true]);
});

test.each([['sharpen', 'refine.sharpen'], ['to-spec', 'refine.spec'], ['to-tickets', 'refine.tickets']])('refine stops before any run of its own when the account lacks %s', async (skill, key) => {
  labelled('carrier:triage');
  skills.answers = { [skill]: 'absent' };
  runner.behavior = refineLeaves(['solve:ready']);
  const engine = await start(1);
  await clock.advance(5 * MIN);
  await engine.idle();
  expect(rows(engine.db)[0]).toMatchObject({ status: 'needs_human', stage: 'refine', needsHumanKind: 'skill_missing' });
  expect(rows(engine.db)[0]!.needsHumanReason).toContain(`${skill} (skills.${key})`);
  expect(stagesRun()).toEqual(['triage']);
});

// --- a stop in triage or refine goes on from its stage ---

/** An engine whose issue stopped in `stage`, with that stage's behavior set to hang for what follows. */
async function stoppedIn(stage: 'triage' | 'refine', kind: 'triage_human' | 'agent_needs_human' = 'agent_needs_human') {
  labelled('carrier:triage');
  runner.behavior = stage === 'refine' ? refineLeaves([], asked) : triageLeaves(kind === 'triage_human' ? [routes.human] : [], asked);
  const engine = await start(1);
  await clock.advance(5 * MIN);
  await engine.idle();
  expect(rows(engine.db)[0]).toMatchObject({ status: 'needs_human', stage, needsHumanKind: kind });
  runner.behavior = () => ({ exit: 'hang' });
  runner.tasks = [];
  workspaces.triages.length = 0;
  await clock.advance(1000); // a person answers later than the instant it stopped
  return engine;
}
const goesOnFrom = async (stage: string) => {
  await vi.waitFor(() => expect(stagesRun()).toEqual([stage]));
  expect(runner.tasks[0]!.resumeSession).toBeUndefined();
  expect(runner.tasks[0]!.context.verifyStateFirst).toBe(true);
  expect(workspaces.triages).toEqual([{ repo: 'AshuLab/a', epic: 1, keep: false }]);
};

test.each([['triage', 'triage_human'], ['triage', 'agent_needs_human'], ['refine', 'agent_needs_human']] as const)('the trigger label put back on a stop in %s (%s) goes on from it, in a new worktree and session, even beside ready', async (stage, kind) => {
  await stoppedIn(stage, kind);
  labelsOf(1).push('carrier:triage', 'solve:ready');
  await clock.advance(5 * MIN);
  await goesOnFrom(stage);
});

test.each(['triage', 'refine'] as const)('a plain resume of a stop in %s puts the trigger label, not ready, and goes on from it', async (stage) => {
  const engine = await stoppedIn(stage);
  const added: string[] = [];
  const set = github.setLabels.bind(github);
  github.setLabels = async (repo, issue, change) => (added.push(...change.add), set(repo, issue, change));
  const resumed = engine.resumeEpic('AshuLab/a', 1);
  await flush();
  await clock.advance(1000);
  await resumed;
  await goesOnFrom(stage);
  expect(added).toContain('carrier:triage');
  expect(added).not.toContain('solve:ready');
  expect(engine.db.select().from(epicEvents).all().find(({ type }) => type === 'resumed')).toMatchObject({ data: { from: stage } });
});

test('a resume that names a stage is refused while the issue has not reached ship, and one GitHub refuses changes nothing', async () => {
  const engine = await stoppedIn('refine');
  const before = rows(engine.db)[0];
  for (const from of ['ship', 'review', 'fix'] as const) expect(await refusal(engine.resumeEpic('AshuLab/a', 1, { from }))).toBe('not shipped yet');
  github.setLabelsUnavailable = new GitHubUnavailable('network', 'down');
  expect(await refusal(engine.resumeEpic('AshuLab/a', 1))).toBe('github unavailable');
  expect(rows(engine.db)[0]).toEqual(before);
  expect(labelsOf(1)).not.toContain('carrier:triage');
});

test('ready alone leaves a triage_human stopped, and sends any other stop before ship to ship', async () => {
  const engine = await stoppedIn('triage', 'triage_human');
  labelsOf(1).push('solve:epic', 'solve:ready');
  github.openEpics = { 'AshuLab/a': [{ issue: 1, slices: null }] };
  await clock.advance(5 * MIN);
  expect(rows(engine.db)[0]).toMatchObject({ status: 'needs_human', needsHumanKind: 'triage_human' });
  expect(stagesRun()).toEqual([]);

  engine.db.update(epics).set({ needsHumanKind: 'agent_needs_human' }).run();
  await clock.advance(5 * MIN);
  await vi.waitFor(() => expect(stagesRun()).toEqual(['ship']));
});

test('the stage an issue goes on from survives a restart of the engine while it waits in the queue', async () => {
  const engine = await stoppedIn('refine');
  settings.maxConcurrentEpics = 0;
  labelsOf(1).push('carrier:triage');
  await clock.advance(5 * MIN);
  expect(rows(engine.db)[0]).toMatchObject({ status: 'queued', resumeStage: 'refine' });
  engine.stop();
  await start(1);
  await clock.advance(5 * MIN);
  await goesOnFrom('refine');
});

test.each(['triage', 'refine'] as const)('a stop on quota in %s wakes up in it, through the trigger label', async (stage) => {
  const db = open();
  seedEpic(db, 1, { status: 'needs_human', stage, needsHumanKind: 'usage_limit', resumeAt: MIN, config: quotaRepos()[0] });
  seedExecution(db, 'x1', 1, { status: 'failed', stage, option: 'claude', harness: 'claude', model: 'opus', configDir: '/cfg/claude', failureKind: 'usage_limit' });
  labelled();
  fakeQuota.snapshots['/cfg/claude'] = back();
  const added: string[] = [];
  const set = github.setLabels.bind(github);
  github.setLabels = async (repo, issue, change) => (added.push(...change.add), set(repo, issue, change));
  await start(1, quotaRepos(), 4, 3, 5, true);
  await clock.advance(5 * MIN);
  await goesOnFrom(stage);
  expect(added).toContain('carrier:triage');
  expect(added).not.toContain('solve:ready');
});

test('the review of a triaged epic is told so', async () => {
  labelled('carrier:triage');
  pull(50);
  runner.behavior = (task) => (task.stage === 'triage' ? triageLeaves(['solve:ready'])(task) : task.stage === 'ship' ? { write: completed(task) } : { exit: 'hang' });
  await start(1);
  await clock.advance(5 * MIN);
  await vi.waitFor(() => expect(stagesRun()).toEqual(['triage', 'ship', 'review']));
  expect(runner.tasks[2]!.context.triaged).toBe(true);
});

test.each(['triage', 'refine'] as const)('a ready the agent left before its %s timed out is taken off with the stop, so nothing ships by itself', async (stage) => {
  github.ready = { 'AshuLab/a': ready(2) };
  labelled('carrier:triage');
  github.issue('AshuLab/a', 2);
  let free = () => {};
  const held = new Promise<void>((resolve) => (free = resolve));
  runner.behavior = (task) => {
    if (task.epic === 2) return { write: result(task, { outcome: 'needs_human', reason: 'why' }), when: held };
    if (task.stage !== stage) return triageLeaves([routes.full])(task);
    labelsOf(1).push('solve:epic', 'solve:ready');
    return { exit: 'timed_out' };
  };
  const db = open();
  db.insert(epics).values({ repo: 'AshuLab/a', issue: 2, queuedAt: 0 }).run(); // it takes the only slot first
  const engine = await start(1);
  await clock.advance(5 * MIN);
  await vi.waitFor(() => expect(runner.tasks).toHaveLength(1));
  free(); // the slot is freed between two polls
  await vi.waitFor(() => expect(rows(engine.db).find(({ issue }) => issue === 1)).toMatchObject({ status: 'needs_human', stage, needsHumanKind: 'timeout', labelPending: false }));
  expect(labelsOf(1)).not.toContain('solve:ready');
  github.openEpics = { 'AshuLab/a': [{ issue: 1, slices: null }] };
  await clock.advance(5 * MIN);
  expect(runner.tasks.filter(({ epic, stage: ran }) => epic === 1 && ran === 'ship')).toEqual([]);
});

test.each([['when it is queued', true], ['while it waits', false]])('an issue marked ready beside the trigger label %s becomes an epic, so a stop of its ship can be resumed', async (_, atOnce) => {
  labelled('carrier:triage', ...(atOnce ? ['solve:ready'] : []));
  const engine = await start(0);
  await clock.advance(5 * MIN);
  if (!atOnce) labelled('solve:ready');
  runner.behavior = (task) => ({ write: result(task, { outcome: 'needs_human', reason: 'why' }) });
  settings.maxConcurrentEpics = 1;
  github.setLabelsUnavailable = new GitHubUnavailable('network', 'down');
  await clock.advance(5 * MIN);
  expect(rows(engine.db)[0]).toMatchObject({ status: 'queued' }); // the label that makes it an epic could not be put: it waits
  github.setLabelsUnavailable = null;
  await clock.advance(5 * MIN);
  await engine.idle();
  expect(stagesRun()).toEqual(['ship']);
  expect(rows(engine.db)[0]).toMatchObject({ status: 'needs_human', stage: 'ship' });
  expect(labelsOf(1)).toContain('solve:epic');
});

// --- a resume that carries an answer (ADR 0116) ---

type Stage = 'ship' | 'review' | 'fix' | 'lead';
// An epic stopped at `stage` by an agent that asked, in the session `s-asked` on the option the role has.
function askedAt(db: Db, stage: Stage, { option = 'o', epic = {} as Partial<typeof epics.$inferInsert> } = {}) {
  seedEpic(db, 1, { status: 'needs_human', stage, needsHumanKind: 'agent_needs_human', needsHumanReason: 'which one?', ...(stage !== 'ship' && { round: 2, prNumber: 50, prHeadSha: SHA, workspace: '/w/epic' }), ...(stage === 'lead' && { leadRound: 2 }), ...epic });
  seedExecution(db, 'asked', 1, { status: 'finished', stage, option, ...(stage === 'review' && { reviewer: 'reviewer' }), ...(stage === 'lead' && { reviewer: 'lead' }) });
  db.insert(callerResults).values({ executionId: 'asked', outcome: 'needs_human', result: JSON.stringify({ summary: 's' }) }).run();
  github.ready = { 'AshuLab/a': ready(1) };
  if (stage !== 'ship') pull(50);
}
const answerResume = async (engine: Awaited<ReturnType<typeof start>>, answer: Answer, from?: 'ship' | 'review' | 'fix') => {
  const resumed = engine.resumeEpic('AshuLab/a', 1, { answer, from });
  await flush();
  await clock.advance(1000);
  await resumed;
};
const storedAnswers = (db: Db) => db.select().from(answers).all();
const said = { text: 'use the second one', option: 'Second' };

test.each(['ship', 'review', 'fix', 'lead'] as const)('an answer resumes %s in the session that asked, keeping round and pull request, with the answer in its context', async (stage) => {
  const engine = await start(1, stage === 'lead' ? [withLead()] : repos);
  askedAt(engine.db, stage);
  await answerResume(engine, said);
  expect(runner.tasks).toHaveLength(1);
  expect(runner.tasks[0]).toMatchObject({ stage, resumeSession: 's-asked', context: { answer: { ...said, files: [] } } });
  expect(runner.tasks[0]!.context.verifyStateFirst).toBeUndefined();
  if (stage !== 'ship') expect(rows(engine.db)[0]).toMatchObject({ round: 2, prNumber: 50, workspace: '/w/epic', leadRound: stage === 'lead' ? 2 : null });
  expect(storedAnswers(engine.db)).toMatchObject([{ stage, round: stage === 'ship' ? null : 2, ...said, files: [], executionId: 'asked', doneAt: null }]);
  expect(engine.db.select().from(epicEvents).all().find(({ type }) => type === 'resumed')).toMatchObject({ data: { from: stage } });
});

test.each(['ship', 'review', 'fix'] as const)('an answer to %s on another option is a new session that verifies the state first', async (stage) => {
  const engine = await start(1);
  askedAt(engine.db, stage, { option: 'other' });
  await answerResume(engine, said);
  expect(runner.tasks[0]!.resumeSession).toBeUndefined();
  expect(runner.tasks[0]!.context).toMatchObject({ verifyStateFirst: true, answer: said });
});

test.each([['session_unavailable', undefined], ['failed', 's-run']] as const)('the run that follows a %s one keeps the answer', async (exit, session) => {
  const engine = await start(1);
  askedAt(engine.db, 'review');
  runner.behavior = () => (runner.tasks.length === 1 ? { exit, sessionId: 's-run' } : { exit: 'hang' });
  await answerResume(engine, said);
  await vi.waitFor(() => expect(runner.tasks).toHaveLength(2));
  expect(runner.tasks[1]!.resumeSession).toBe(session);
  expect(runner.tasks[1]!.context).toMatchObject({ verifyStateFirst: true, answer: said });
});

test('an answer is given once: the runs after the one that ended with it do not get it', async () => {
  const engine = await start(1);
  askedAt(engine.db, 'fix');
  runner.behavior = (task) => (task.stage === 'fix' ? { write: completed(task) } : { exit: 'hang' });
  await answerResume(engine, said);
  await vi.waitFor(() => expect(runner.tasks.map((t) => t.stage)).toEqual(['fix', 'review']));
  expect(runner.tasks[1]!.context.answer).toBeUndefined();
  expect(storedAnswers(engine.db)[0]!.doneAt).not.toBeNull();
});

test('a run that asks again closes its answer, and a second answer is kept beside the first', async () => {
  const engine = await start(1);
  askedAt(engine.db, 'review');
  runner.behavior = (task) => ({ sessionId: 's-again', write: result(task, { outcome: 'needs_human', reason: 'and now?' }) });
  const first = engine.resumeEpic('AshuLab/a', 1, { answer: said });
  first.catch(() => {});
  await flush();
  await clock.advance(1000);
  await engine.idle();
  await clock.advance(60_000);
  await first.catch(() => {});
  expect(rows(engine.db)[0]).toMatchObject({ status: 'needs_human', stage: 'review' });
  expect(storedAnswers(engine.db)[0]!.doneAt).not.toBeNull();
  runner.behavior = () => ({ exit: 'hang' });
  runner.tasks = [];
  await answerResume(engine, { text: 'this' });
  expect(runner.tasks[0]).toMatchObject({ resumeSession: 's-again', context: { answer: { text: 'this', files: [] } } });
  expect(storedAnswers(engine.db).map((a) => a.text)).toEqual([said.text, 'this']);
});

test('with several reviewers only the slot that asked continues its session', async () => {
  const engine = await start(1, everyRole(false));
  askedAt(engine.db, 'review', { epic: { config: everyRole(false)[0] } });
  engine.db.update(executions).set({ reviewer: 'usabilidad', option: 'codex' }).run();
  await answerResume(engine, said);
  await vi.waitFor(() => expect(runner.tasks).toHaveLength(3));
  expect(Object.fromEntries(runner.tasks.map((t) => [t.reviewer, t.resumeSession]))).toEqual({ reviewer: undefined, 'seguridad-api': undefined, usabilidad: 's-asked' });
  expect(runner.tasks.map((t) => t.context.answer?.text)).toEqual([said.text, said.text, said.text]);
});

test('with several reviewers the answer stays until the round is decided: a slot relaunched after the one that asked ended still gets it', async () => {
  const engine = await start(1, everyRole(false));
  askedAt(engine.db, 'review', { epic: { config: everyRole(false)[0] } });
  let failed = false;
  runner.behavior = (task) => {
    if (task.reviewer === 'reviewer') return { write: result(task, { ...ok, pr: { number: 50, headSha: task.context.pr!.headSha } }) };
    if (task.reviewer !== 'usabilidad' || failed) return { exit: 'hang' };
    failed = true;
    return { exit: 'session_unavailable' };
  };
  await answerResume(engine, said);
  await vi.waitFor(() => expect(runner.tasks).toHaveLength(4));
  expect(runner.tasks[3]).toMatchObject({ reviewer: 'usabilidad', context: { answer: said } });
  expect(storedAnswers(engine.db)[0]!.doneAt).toBeNull();
});

// The run that got the answer at `stage` timed out, and a person resumes with no answer.
async function resumedAfterItsRunDied(stage: Stage, from?: 'ship' | 'review' | 'fix') {
  const engine = await start(1, [withLead()]);
  askedAt(engine.db, stage, { epic: { ...(stage === 'fix' && { leadRound: 2 }) } });
  const run = lateOpen();
  runner.behavior = () => ({ when: run.when, exit: 'timed_out' });
  await answerResume(engine, said);
  github.ready = {}; // Carrier took the label off
  run.open();
  await engine.idle();
  expect(rows(engine.db)[0]).toMatchObject({ status: 'needs_human', needsHumanKind: 'timeout' });
  github.ready = { 'AshuLab/a': ready(1) };
  runner.behavior = () => ({ exit: 'hang' });
  runner.tasks = [];
  const again = engine.resumeEpic('AshuLab/a', 1, { ...(from && { from }) });
  await flush();
  await clock.advance(1000);
  await again;
  await vi.waitFor(() => expect(runner.tasks).toHaveLength(1));
  return engine;
}

test('a resume with no answer hands the one whose run died to its own stage, and resumes the epic as if there was none', async () => {
  const engine = await resumedAfterItsRunDied('fix', 'fix');
  expect(runner.tasks[0]).toMatchObject({ stage: 'fix', context: { answer: said } });
  expect(rows(engine.db)[0]!.leadRound).toBeNull();
});

test('a resume with no answer that goes to another stage drops the one whose run died', async () => {
  const engine = await resumedAfterItsRunDied('fix');
  expect(runner.tasks[0]!.stage).toBe('ship');
  expect(runner.tasks[0]!.context.answer).toBeUndefined();
  expect(storedAnswers(engine.db)[0]!.doneAt).not.toBeNull();
});

test('the trigger label put back on a triage whose run died with the answer hands it again', async () => {
  labelled('carrier:triage');
  runner.behavior = (task) => ({ write: result(task, { outcome: 'needs_human', reason: 'which?' }) });
  const engine = await start(1);
  await clock.advance(5 * MIN);
  await engine.idle();
  const run = lateOpen();
  runner.behavior = () => ({ when: run.when, exit: 'timed_out' });
  await clock.advance(1000);
  await answerResume(engine, said);
  run.open();
  await engine.idle();
  expect(rows(engine.db)[0]).toMatchObject({ status: 'needs_human', needsHumanKind: 'timeout', stage: 'triage' });
  runner.behavior = () => ({ exit: 'hang' });
  runner.tasks = [];
  labelsOf(1).push('carrier:triage');
  await clock.advance(5 * MIN);
  await vi.waitFor(() => expect(runner.tasks).toHaveLength(1));
  expect(runner.tasks[0]).toMatchObject({ stage: 'triage', context: { answer: said } });
});

test.each([
  ['decided by a reviewer that gave no verdict closes the answer', asks('still wrong'), 'review_limit', true],
  ['where no reviewer gave a verdict keeps the answer', undefined, 'reviewers_failed', false],
] as const)('a round %s', async (_name, verdict, kind, closed) => {
  const engine = await start(1, [twoReviewers()], 4, 3, 2);
  askedAt(engine.db, 'review', { epic: { config: twoReviewers() } });
  const round = lateOpen();
  runner.behavior = (task) => ({ when: round.when, write: result(task, task.reviewer === 'reviewer' && verdict ? { ...verdict, pr: { number: 50, headSha: SHA } } : { outcome: 'needs_human', reason: 'cannot' }) });
  await answerResume(engine, said);
  github.ready = {};
  await vi.waitFor(() => expect(runner.tasks).toHaveLength(2));
  round.open();
  await engine.idle();
  expect(rows(engine.db)[0]).toMatchObject({ status: 'needs_human', needsHumanKind: kind });
  expect(storedAnswers(engine.db)[0]!.doneAt !== null).toBe(closed);
});

test('a triage that ends with the answer closes it', async () => {
  labelled('carrier:triage');
  runner.behavior = (task) => ({ write: result(task, { outcome: 'needs_human', reason: 'which?' }) });
  const engine = await start(1);
  await clock.advance(5 * MIN);
  await engine.idle();
  runner.behavior = (task) => (task.stage === 'triage' ? triageLeaves([routes.full])(task) : { exit: 'hang' });
  runner.tasks = [];
  await clock.advance(1000);
  await answerResume(engine, said);
  await vi.waitFor(() => expect(runner.tasks.map((t) => t.stage)).toEqual(['triage', 'refine']));
  expect(runner.tasks[1]!.context.answer).toBeUndefined();
  expect(storedAnswers(engine.db)[0]!.doneAt).not.toBeNull();
});

test('the text of an answer and the names of its files never reach the log, when it is stored, refused or fails to be stored', async () => {
  const spies = (['log', 'info', 'warn', 'error', 'debug'] as const).map((level) => vi.spyOn(console, level).mockImplementation(() => {}));
  const words: string[] = [];
  try {
    const engine = await start(1);
    askedAt(engine.db, 'review');
    const answer = { text: 'the-secret-words', files: [pendingFile('secret-name.png')] };
    const fails = (given: Answer) => engine.resumeEpic('AshuLab/a', 1, { answer: given }).then(() => 'none', (e: Error) => `${e.message} ${String(e.cause)}`);
    engine.db.$client.exec("create trigger refuse before insert on answers begin select raise(abort, 'no'); end");
    words.push(await fails(answer));
    expect(answerFolders()).toEqual([]);
    engine.db.$client.exec('drop trigger refuse');
    words.push(await fails({ files: [join(dir, 'pending', 'id1', 'secret-name-gone')] }));
    await answerResume(engine, answer);
    expect(words).not.toContain('none');
    words.push(...spies.flatMap((spy) => spy.mock.calls.flat().map((x) => (x instanceof Error ? `${x.stack} ${String(x.cause)}` : typeof x === 'string' ? x : JSON.stringify(x)))));
  } finally {
    for (const spy of spies) spy.mockRestore();
  }
  expect(words.join('\n')).not.toMatch(/the-secret-words|secret-name/);
});

test('a spent lead exchange starts over with the answer', async () => {
  const engine = await start(1, [withLead()]);
  askedAt(engine.db, 'lead', { epic: { needsHumanKind: 'lead_limit', leadRound: 3 } });
  await answerResume(engine, said);
  expect(rows(engine.db)[0]).toMatchObject({ stage: 'lead', leadRound: 1 });
});

test.each(['triage', 'refine'] as const)('an answer to a stop in %s clears the routes and continues the session that asked', async (stage) => {
  labelled('carrier:triage');
  const asks = (task: AgentTask): Behavior => ({ sessionId: `s-${task.stage}`, write: result(task, { outcome: 'needs_human', reason: 'which?' }) });
  runner.behavior = stage === 'triage' ? asks : (task): Behavior => (task.stage === 'triage' ? triageLeaves([routes.full])(task) : asks(task));
  const engine = await start(1);
  await clock.advance(5 * MIN);
  await engine.idle();
  expect(rows(engine.db)[0]).toMatchObject({ status: 'needs_human', stage });
  runner.behavior = () => ({ exit: 'hang' });
  runner.tasks = [];
  workspaces.triages.length = 0;
  labelsOf(1).push(routes.human);
  await clock.advance(1000);
  await answerResume(engine, said);
  await vi.waitFor(() => expect(runner.tasks).toHaveLength(1));
  expect(runner.tasks[0]).toMatchObject({ stage, resumeSession: `s-${stage}`, context: { answer: said } });
  expect(workspaces.triages).toMatchObject([{ keep: true }]);
  if (stage === 'triage') expect(labelsOf(1)).not.toContain(routes.human);
});

test('the answer is stored before the label is written, and a restart of the engine keeps it for the run', async () => {
  const first = await start(1);
  askedAt(first.db, 'review');
  const set = github.setLabels.bind(github);
  let storedAtLabel = 0;
  github.setLabels = async (repo, issue, change) => {
    if (change.add.includes('solve:ready')) storedAtLabel = storedAnswers(first.db).length;
    return set(repo, issue, change);
  };
  first.setPaused(true); // the epic is queued and nothing launches before the restart
  const resumed = first.resumeEpic('AshuLab/a', 1, { answer: said });
  await flush();
  await clock.advance(1000);
  await resumed;
  expect(storedAtLabel).toBe(1);
  expect(runner.tasks).toEqual([]);
  first.stop();
  await start(1);
  await clock.advance(5 * MIN);
  expect(runner.tasks[0]).toMatchObject({ stage: 'review', resumeSession: 's-asked', context: { answer: said } });
});

const pendingFile = (name = 'shot.png', content = 'pixels') => {
  const path = join(dir, 'pending', 'id1', name);
  mkdirSync(join(dir, 'pending', 'id1'), { recursive: true });
  writeFileSync(path, content);
  return path;
};
const answerFolders = () => (existsSync(join(enginePlacesOf(dir).state, 'answers')) ? readdirSync(join(enginePlacesOf(dir).state, 'answers')) : []);

test('the files of an answer are copied into the engine state and the task gets the copies', async () => {
  const engine = await start(1);
  askedAt(engine.db, 'review');
  await answerResume(engine, { files: [pendingFile()] });
  const [copy] = runner.tasks[0]!.context.answer!.files;
  expect(copy!.startsWith(join(enginePlacesOf(dir).state, 'answers'))).toBe(true);
  expect(readFileSync(copy!, 'utf8')).toBe('pixels');
  expect(storedAnswers(engine.db)[0]!.files).toEqual([copy]);
});

test.each([
  ['a file outside pending', (): string => (writeFileSync(join(dir, 'secret'), 'x'), join(dir, 'secret')), 'answer file not accepted'],
  ['a symlink in pending that points out', (): string => (writeFileSync(join(dir, 'secret'), 'x'), pendingFile(), symlinkSync(join(dir, 'secret'), join(dir, 'pending', 'link')), join(dir, 'pending', 'link')), 'answer file not accepted'],
  ['a path that climbs out', (): string => (writeFileSync(join(dir, 'secret'), 'x'), pendingFile(), `${join(dir, 'pending')}/../secret`), 'answer file not accepted'],
  ['a folder', (): string => (pendingFile(), join(dir, 'pending', 'id1')), 'answer file not accepted'],
  ['a file that is not there', (): string => join(dir, 'pending', 'id1', 'none'), 'answer file not accepted'],
  ['a relative path', (): string => (pendingFile(), 'pending/id1/shot.png'), 'answer file not accepted'],
  ['a file over 25 MB', (): string => { const path = pendingFile(); truncateSync(path, 25 * 1024 * 1024 + 1); return path; }, 'answer file too large'],
] as const)('%s is refused, and nothing is stored or copied', async (_name, path, reason) => {
  const engine = await start(1);
  askedAt(engine.db, 'review');
  expect(await refusal(engine.resumeEpic('AshuLab/a', 1, { answer: { text: 'x', files: [pendingFile('ok.png'), path()] } }))).toBe(reason);
  expect(storedAnswers(engine.db)).toEqual([]);
  expect(answerFolders()).toEqual([]);
  expect(rows(engine.db)[0]).toMatchObject({ status: 'needs_human', resumeStage: null });
});

test('a label GitHub refuses undoes the answer and its files', async () => {
  const engine = await start(1);
  askedAt(engine.db, 'review');
  github.setLabels = async () => { throw new GitHubUnavailable('network', 'down'); };
  expect(await refusal(engine.resumeEpic('AshuLab/a', 1, { answer: { text: 'x', files: [pendingFile()] } }))).toBe('github unavailable');
  expect(storedAnswers(engine.db)).toEqual([]);
  expect(answerFolders()).toEqual([]);
  expect(rows(engine.db)[0]).toMatchObject({ status: 'needs_human', resumeStage: null });
});

test('an answer to an epic that is not stopped is refused and stores nothing', async () => {
  const engine = await start(1);
  seedEpic(engine.db, 1, { status: 'ready_for_test' });
  expect(await refusal(engine.resumeEpic('AshuLab/a', 1, { answer: said }))).toBe('not stopped');
  expect(storedAnswers(engine.db)).toEqual([]);
});

test('the options an agent offers are kept with the stop and cleared when the epic leaves it', async () => {
  const options = [{ title: 'A' }, { title: 'B', detail: 'the other' }];
  labelled('carrier:triage');
  runner.behavior = triageLeaves([routes.human], { outcome: 'completed', options });
  const engine = await start(1);
  await clock.advance(5 * MIN);
  await engine.idle();
  expect(rows(engine.db)[0]).toMatchObject({ needsHumanKind: 'triage_human', needsHumanOptions: options });
  runner.behavior = () => ({ exit: 'hang' });
  await clock.advance(1000);
  await answerResume(engine, { option: 'B' });
  expect(rows(engine.db)[0]).toMatchObject({ status: 'running', needsHumanOptions: null });
});

test('a failover keeps the answer in the run on the next option', async () => {
  github.ready = { 'AshuLab/a': ready(1) };
  pull(50);
  runner.behavior = () => ({ exit: 'hang' });
  const engine = await startFailover(['codex']);
  await clock.advance(5 * MIN);
  await vi.waitFor(() => expect(runner.tasks).toHaveLength(1));
  engine.stop();
  engine.db.update(epics).set({ status: 'needs_human', needsHumanKind: 'agent_needs_human' }).run();
  engine.db.update(executions).set({ status: 'finished' }).run();
  runner.tasks = [];
  runner.behavior = (task) => outOf('claude')(task, { exit: 'hang' });
  const second = await start(1, failoverRepos({ author: [{ provider: 'codex' }], reviewer: [] }));
  await clock.advance(1000);
  await answerResume(second, said);
  await vi.waitFor(() => expect(runner.tasks).toHaveLength(2));
  expect(runner.tasks[1]).toMatchObject({ option: 'codex', context: { answer: said } });
  expect(runner.tasks[1]!.resumeSession).toBeUndefined();
});

// --- deciding a disagreement (ADR 0116) ---

const disputed = 'rename the column';
const authorSaid = 'the column is public';
// An epic stopped on the review limit, or the lead's: the author's ship, its fix and the review that still asked.
function disputedAt(db: Db, kind: 'review_limit' | 'lead_limit', epic: Partial<typeof epics.$inferInsert> = {}) {
  const stage = kind === 'lead_limit' ? 'lead' as const : 'review' as const;
  seedEpic(db, 1, { status: 'needs_human', stage, needsHumanKind: kind, needsHumanReason: 'limit', round: 2, prNumber: 50, prHeadSha: SHA, workspace: '/w/epic', ...(kind === 'lead_limit' && { leadRound: 3 }), ...epic });
  const asked = JSON.stringify({ outcome: 'changes_requested', summary: 's', blockers: [{ title: disputed }] });
  seedExecution(db, 'ship', 1, { status: 'finished', option: 'o' });
  seedExecution(db, 'fix', 1, { status: 'finished', stage: 'fix', option: 'o', round: 1 });
  db.insert(callerResults).values({ executionId: 'fix', outcome: 'completed', result: JSON.stringify({ outcome: 'completed', summary: authorSaid }) }).run();
  seedExecution(db, 'last', 1, { status: 'finished', stage, reviewer: kind === 'lead_limit' ? 'lead' : 'reviewer', option: 'o', round: 2, headSha: SHA });
  db.insert(callerResults).values({ executionId: 'last', outcome: 'changes_requested', result: asked }).run();
  github.ready = { 'AshuLab/a': ready(1) };
  pull(50);
}
const panelOf = (db: Db) => buildSnapshot(db, { now: clock.now(), maxConcurrentEpics: 1, maxReviews: 5, finishedWindowDays: 15, startedAt: 0, repos: 1, nextCheckAt: null, problem: null, paused: false, slices: () => null, version: 'x', pollIntervalMs: 1, labels: defaultLabels }).epics[0]!;
const decided = (side: 'author' | 'reviewer' | 'more', of: 'reviewer' | 'lead' = 'reviewer') => ({ side, of, blockers: [disputed], files: [] });

test.each([
  ['review_limit', 'reviewer', 'fix'], ['review_limit', 'more', 'fix'], ['review_limit', 'author', 'review'],
  ['lead_limit', 'reviewer', 'fix'], ['lead_limit', 'more', 'fix'], ['lead_limit', 'author', 'review'],
] as const)('a %s decided for %s goes on at %s with maxReviews more, and the run gets the decision', async (kind, side, stage) => {
  const engine = await start(1, kind === 'lead_limit' ? [withLead()] : repos, 4, 3, 2);
  disputedAt(engine.db, kind);
  await answerResume(engine, { side });
  expect(runner.tasks).toHaveLength(1);
  expect(runner.tasks[0]).toMatchObject({ stage, context: { decisions: [decided(side, kind === 'lead_limit' ? 'lead' : 'reviewer')] } });
  expect(runner.tasks[0]!.context.answer).toBeUndefined();
  expect(rows(engine.db)[0]).toMatchObject({ stage, round: 2, prNumber: 50, roundLimit: 4, leadRound: null });
  expect(storedAnswers(engine.db)).toMatchObject([{ side, stage }]);
});

test.each(['author', 'reviewer', 'more'] as const)('a decision for %s is given to the author and to every later review and lead run of the attempt', async (side) => {
  const engine = await start(1, [withLead()]);
  disputedAt(engine.db, 'review_limit', { config: withLead() });
  let asks = side === 'author' ? 1 : 0; // one more round of changes, so the author has a turn either way
  runner.behavior = (task): Behavior => {
    const pr = { number: 50, headSha: SHA };
    if (task.stage === 'fix') return fixDone(task);
    if (task.stage === 'review' && asks-- > 0) return { write: result(task, { outcome: 'changes_requested', pr, blockers: [{ title: 'another' }] }) };
    if (task.stage === 'review') return { write: result(task, { ...ok, pr }) };
    return { exit: 'hang' };
  };
  await answerResume(engine, { side, text: 'keep it' });
  await vi.waitFor(() => expect(runner.tasks.at(-1)!.stage).toBe('lead'));
  expect(runner.tasks.map((t) => t.stage)).toEqual(side === 'author' ? ['review', 'fix', 'review', 'lead'] : ['fix', 'review', 'lead']);
  for (const task of runner.tasks) expect(task.context.decisions).toEqual([{ ...decided(side), text: 'keep it' }]);
});

test('the more reviews the panel offers are the ones a decision grants, also after an earlier grant', async () => {
  const engine = await start(1, repos, 4, 3, 2);
  disputedAt(engine.db, 'review_limit', { roundLimit: 7 });
  expect(panelOf(engine.db)).toMatchObject({ maxReviews: 7, positions: { more: 5 } });
});

test('a restart from ship ends the decision', async () => {
  const engine = await start(1, repos, 4, 3, 2);
  disputedAt(engine.db, 'review_limit');
  await answerResume(engine, { side: 'more' });
  runner.tasks = [];
  runner.behavior = (task): Behavior => (task.stage === 'ship' ? { write: completed(task) } : { exit: 'hang' });
  engine.db.update(executions).set({ status: 'interrupted' }).where(eq(executions.status, 'running')).run();
  engine.db.update(epics).set({ status: 'needs_human', needsHumanKind: 'agent_needs_human' }).run();
  await clock.advance(1000);
  const again = engine.resumeEpic('AshuLab/a', 1, { from: 'ship' });
  await flush();
  await clock.advance(1000);
  await again;
  await vi.waitFor(() => expect(runner.tasks.map((t) => t.stage)).toEqual(['ship', 'review']));
  expect(runner.tasks.map((t) => t.context.decisions)).toEqual([undefined, undefined]);
});

test.each([
  ['a side on a stop that is no disagreement', 'agent_needs_human', { answer: { side: 'more' } }, 'side needs a disagreement'],
  ['a side with a stage', 'review_limit', { answer: { side: 'more' }, from: 'review' }, 'side takes no stage'],
] as const)('%s is refused and stores nothing', async (_name, kind, chosen, reason) => {
  const engine = await start(1);
  disputedAt(engine.db, 'review_limit', { needsHumanKind: kind });
  expect(await refusal(engine.resumeEpic('AshuLab/a', 1, chosen))).toBe(reason);
  expect(storedAnswers(engine.db)).toEqual([]);
  expect(rows(engine.db)[0]).toMatchObject({ status: 'needs_human', resumeStage: null });
});

test('an epic decided once and stopped again on the limit resumes with no side', async () => {
  const engine = await start(1, repos, 4, 3, 2);
  disputedAt(engine.db, 'review_limit');
  engine.db.insert(answers).values({ epicId: 1, at: 0, stage: 'fix', side: 'more', dispute: { of: 'reviewer', blockers: [] }, files: [], doneAt: 0 }).run();
  const resumed = engine.resumeEpic('AshuLab/a', 1, { from: 'review' });
  await flush();
  await clock.advance(1000);
  await resumed;
  expect(runner.tasks[0]).toMatchObject({ stage: 'review', context: { decisions: [{ side: 'more' }] } });
});

test.each([['with no side stored', false], ['with a side stored', true]])('an epic stopped on the review limit %s is drawn by the terminal panel and restarts with no answer, as `carrier restart` asks', async (_name, stored) => {
  const engine = await start(1, repos, 4, 3, 2);
  disputedAt(engine.db, 'review_limit');
  if (stored) engine.db.insert(answers).values({ epicId: 1, at: 0, stage: 'fix', side: 'more', dispute: { of: 'reviewer', blockers: [] }, files: [], doneAt: 0 }).run();
  const written: string[] = [];
  startPanel(() => buildSnapshot(engine.db, { now: clock.now(), maxConcurrentEpics: 1, maxReviews: 5, finishedWindowDays: 15, startedAt: 0, repos: 1, nextCheckAt: null, problem: null, paused: false, slices: () => null, version: 'x', pollIntervalMs: 1, labels: defaultLabels }), { isTTY: false, write: (text) => written.push(text) })();
  expect(written.join('')).toContain('AshuLab/a#1  NEEDS HUMAN');
  const resumed = engine.resumeEpic('AshuLab/a', 1);
  await flush();
  await clock.advance(1000);
  await resumed;
  expect(runner.tasks[0]).toMatchObject({ stage: 'ship' });
  expect(rows(engine.db)[0]).toMatchObject({ status: 'running' });
});

test.each([['review_limit', 'reviewer'], ['lead_limit', 'lead']] as const)('the snapshot of a %s stop says who defends each position', async (kind, slot) => {
  const engine = await start(0);
  disputedAt(engine.db, kind, { config: withLead() });
  expect(panelOf(engine.db).positions).toStrictEqual({ reviewer: { slot, blockers: [disputed] }, author: { summary: authorSaid }, ...(kind === 'review_limit' && { more: 5 }) });
  engine.db.update(epics).set({ needsHumanKind: 'agent_needs_human' }).run();
  expect(panelOf(engine.db).positions).toBeUndefined();
});

test('with several reviewers the position is the first one with blockers, by its name, and the others are named on theirs', async () => {
  const engine = await start(0);
  disputedAt(engine.db, 'review_limit', { config: everyRole(false)[0] });
  engine.db.update(executions).set({ reviewer: 'usabilidad' }).where(eq(executions.executionId, 'last')).run();
  expect(panelOf(engine.db).positions!.reviewer).toEqual({ slot: 'usabilidad', name: 'Usabilidad', blockers: [disputed] });
  seedExecution(engine.db, 'main', 1, { status: 'finished', stage: 'review', reviewer: 'reviewer', round: 2 });
  engine.db.insert(callerResults).values({ executionId: 'main', outcome: 'changes_requested', result: JSON.stringify({ blockers: [{ title: 'ghp_012345678901234567890123456789012345' }] }) }).run();
  const { slot, blockers } = panelOf(engine.db).positions!.reviewer;
  expect(slot).toBe('reviewer');
  expect(blockers).toEqual([expect.not.stringContaining('ghp_0123'), `Usabilidad: ${disputed}`]);
});

// --- one epic waits for its quota (ADR 0049) ---

test('after the author pushed and ran out in fix, a move at fix is refused and the same move at review goes on', async () => {
  const engine = await start(1, quotaRepos());
  seedEpic(engine.db, 1, { status: 'needs_human', needsHumanKind: 'usage_limit', stage: 'fix', round: 2, prNumber: 50, prHeadSha: SHA, workspace: '/w/epic', config: quotaRepos()[0] });
  pull(50, { headSha: 'b'.repeat(40) });
  github.ready = { 'AshuLab/a': ready(1) };
  runner.behavior = () => ({ exit: 'hang' });
  expect(await refusal(engine.resumeEpic('AshuLab/a', 1, { author: 'spare', from: 'fix' }))).toBe('pull request head changed');
  const resumed = engine.resumeEpic('AshuLab/a', 1, { author: 'spare', from: 'review' });
  await flush();
  await clock.advance(1000);
  await resumed;
  expect(rows(engine.db)[0]).toMatchObject({ stage: 'review', prHeadSha: 'b'.repeat(40) });
});

test('with two reviewers out, one choice of account moves both and their round goes on', async () => {
  const codex = { harness: 'codex' as const, model: 'gpt', configDir: '/cfg/third' };
  const config = onTwoAccounts({ providers: { claude: claudeEagerAccount, spare: spareLazyAccount, third: codex } as any });
  github.ready = { 'AshuLab/a': ready(1) };
  pull(50);
  runner.behavior = (task) => (task.stage === 'ship' ? { write: completed(task) } : ranOut(task));
  const engine = await start(1, [config]);
  await clock.advance(5 * MIN);
  await vi.waitFor(() => expect(rows(engine.db)[0]).toMatchObject({ status: 'needs_human', needsHumanKind: 'usage_limit' }));

  runner.tasks = [];
  runner.behavior = () => ({ exit: 'hang' });
  await clock.advance(1000); // a person answers later than the instant it stopped
  const resumed = engine.resumeEpic('AshuLab/a', 1, { reviewer: 'third', extraReviewers: { 'seguridad-api': 'third' }, from: 'review' });
  await flush();
  await clock.advance(1000);
  await resumed;
  await vi.waitFor(() => expect(runner.tasks.map((t) => [t.reviewer, t.option]).sort()).toEqual([['reviewer', 'third'], ['seguridad-api', 'third']]));
});

const waitFor = (engine: Awaited<ReturnType<typeof start>>) => engine.waitForQuota('AshuLab/a', 1);
const autoResumedOf = (db: Db) => eventsOf(db).filter((e) => e.type === 'auto_resumed');

test('with auto-resume off a usage_limit stop carries when the window comes back and schedules nothing', async () => {
  const engine = await stoppedForQuota({ autoResume: false });
  expect(rows(engine.db)[0]).toMatchObject({ quotaBackAt: WAKE, resumeAt: null, needsHumanParams: { wake: 'off', when: '' } });
  expect(panelOf(engine.db)).toMatchObject({ quotaBackAt: WAKE });
  expect(panelOf(engine.db).resumeAt).toBeUndefined();
  expect(rows(engine.db)[0]!.needsHumanReason).not.toContain('resumes by itself');
  expect(eventTypes(engine.db)).toEqual([]);
  await clock.advance(5 * HOUR);
  expect(shipTasks()).toBe(1);
});

test('a time the provider does not give is absent from the snapshot and no wait is offered', async () => {
  fakeQuota.failing = true;
  const engine = await stopOnQuota({ autoResume: false });
  expect(panelOf(engine.db).quotaBackAt).toBeUndefined();
  expect(await refusal(waitFor(engine))).toBe('quota time unknown');
  expect(rows(engine.db)[0]!.resumeAt).toBeNull();
});

test('waiting schedules that epic alone, wakes once, and the next stop does not schedule itself', async () => {
  const engine = await stoppedForQuota({ autoResume: false, autoResumeMaxHours: 1 });
  seedEpic(engine.db, 2, { status: 'needs_human', needsHumanKind: 'usage_limit', quotaBackAt: 0 });
  await waitFor(engine);
  expect(panelOf(engine.db).resumeAt).toBe(WAKE);
  expect(rows(engine.db)[0]).toMatchObject({ needsHumanParams: { wake: 'scheduled', when: new Date(WAKE).toISOString() } });
  expect(rows(engine.db)[0]!.needsHumanReason).toContain(`resumes by itself at ${new Date(WAKE).toISOString()}`);
  expect(eventsOf(engine.db).at(-1)).toMatchObject({ type: 'auto_resume_scheduled', data: { resumeAt: WAKE, by: 'command' } });
  runner.behavior = (task) => outOf('claude')(task, { exit: 'hang' });
  fakeQuota.snapshots['/cfg/claude'] = back();
  await clock.advance(3 * HOUR);
  await vi.waitFor(() => expect(shipTasks()).toBe(2));
  await engine.idle();
  expect(autoResumedOf(engine.db)).toHaveLength(1);
  expect(rows(engine.db)[0]).toMatchObject({ status: 'needs_human', needsHumanKind: 'usage_limit', resumeAt: null, autoResumes: 0 });
  expect(rows(engine.db)[1]).toMatchObject({ status: 'needs_human', resumeAt: null });
});

test('a wait a person asked for is not held by the three automatic resumes in a row, and its reason stops saying it will not resume', async () => {
  const engine = await stoppedForQuota();
  engine.db.update(epics).set({ autoResumes: 3, resumeAt: null }).run();
  const reason = rows(engine.db)[0]!.needsHumanReason!;
  engine.db.update(epics).set({ needsHumanReason: reason.replace(/ · resumes by itself at [^ ]+/, ' · it already resumed by itself 3 times in a row: it will not again'), needsHumanParams: { ...rows(engine.db)[0]!.needsHumanParams, wake: 'spent', when: '' } }).run();
  await waitFor(engine);
  expect(rows(engine.db)[0]!.needsHumanReason).not.toContain('it will not again');
  fakeQuota.snapshots['/cfg/claude'] = back();
  await clock.advance(3 * HOUR);
  expect(shipTasks()).toBe(2);
});

test('a manual pause holds a wait, and a window that is not back at the wake is waited for again', async () => {
  const engine = await stoppedForQuota({ autoResume: false });
  await waitFor(engine);
  engine.setPaused(true);
  await clock.advance(3 * HOUR);
  expect(shipTasks()).toBe(1);
  await engine.setPaused(false);
  expect(rows(engine.db)[0]).toMatchObject({ status: 'needs_human', resumeAt: WAKE });
  fakeQuota.snapshots['/cfg/claude'] = back();
  await clock.advance(5 * MIN);
  expect(shipTasks()).toBe(2);
});

test.each([['an epic it does not know', 9, 'unknown epic'], ['a stop on anything else', 1, 'not stopped on quota']] as const)('waiting on %s is refused', async (_name, issue, reason) => {
  const engine = await start(0);
  seedEpic(engine.db, 1, { status: 'needs_human', needsHumanKind: 'agent_needs_human', quotaBackAt: 1 });
  expect(await refusal(engine.waitForQuota('AshuLab/a', issue))).toBe(reason);
  expect(rows(engine.db)[0]!.resumeAt).toBeNull();
});

test('a wake-up refused for good offers no other wait', async () => {
  const engine = await start(0);
  seedEpic(engine.db, 1, { status: 'needs_human', needsHumanKind: 'usage_limit', stage: 'review', round: 1, prNumber: 50, prHeadSha: SHA, quotaBackAt: 5 * MIN, needsHumanReason: 'ran out' });
  pull(50, { headSha: 'b'.repeat(40) });
  await engine.waitForQuota('AshuLab/a', 1);
  await clock.advance(10 * MIN);
  expect(rows(engine.db)[0]).toMatchObject({ status: 'needs_human', resumeAt: null, quotaBackAt: null });
  expect(await refusal(engine.waitForQuota('AshuLab/a', 1))).toBe('quota time unknown');
});

test('a lead limit decided for the reviewer goes back through the reviewers before the lead', async () => {
  const engine = await start(1, [withLead()], 4, 3, 2);
  disputedAt(engine.db, 'lead_limit');
  runner.behavior = (task) => (task.stage === 'fix' ? fixDone(task) : { exit: 'hang' });
  await answerResume(engine, { side: 'reviewer' });
  await vi.waitFor(() => expect(runner.tasks.map((t) => t.stage)).toEqual(['fix', 'review']));
});

// --- stop when finished ---

// ship of epic 1 running, a second epic queued behind it; `end` lets the ship finish with its pull request.
async function shipping(end: (task: AgentTask) => Behavior = (task) => ({ write: completed(task) })) {
  github.ready = { 'AshuLab/a': ready(1, 2) };
  pull(50);
  const gate = lateOpen();
  runner.behavior = (task) => (task.stage === 'ship' && task.epic === 1 ? { ...end(task), when: gate.when } : { exit: 'hang' });
  const engine = await start(1);
  await clock.advance(5 * MIN);
  await vi.waitFor(() => expect(runner.tasks).toHaveLength(1));
  return { engine, gate };
}
const stagesLaunched = () => runner.tasks.map((t) => t.stage);
const settled = async (engine: { idle: () => Promise<void> }) => { await flush(); await engine.idle(); await flush(); };

test('stop when finished imports what ends, launches nothing more, writes the labels and then stops', async () => {
  const { engine, gate } = await shipping();
  const done = vi.fn();
  expect(engine.stopWhenFinished(done)).toBe(false);
  await clock.advance(5 * MIN);
  expect(done).not.toHaveBeenCalled();
  gate.open();
  await settled(engine);
  expect(stagesLaunched()).toEqual(['ship']);
  expect(rows(engine.db)[0]).toMatchObject({ status: 'running', stage: 'review', prNumber: 50, labelPending: false });
  expect(rows(engine.db)[1]).toMatchObject({ status: 'queued' });
  expect(done).not.toHaveBeenCalled(); // a front-end still reads how it ended
  await clock.advance(10_000);
  expect(done).toHaveBeenCalledTimes(1);
  expect(() => engine.keepRunning()).toThrow('shutting down');

  await engine.shutdown();
  runner.tasks = [];
  const next = await start(1);
  await clock.advance(5 * MIN);
  await vi.waitFor(() => expect(stagesLaunched()).toEqual(['review']));
  expect(rows(next.db)[0]).toMatchObject({ recoveries: 0 });
  expect(retriesOf(next.db)).toEqual([]);
});

test('keep running launches what was held, with no recovery counted', async () => {
  const { engine, gate } = await shipping();
  const done = vi.fn();
  engine.stopWhenFinished(done);
  engine.keepRunning();
  engine.stopWhenFinished(done);
  await engine.setPaused(false);
  engine.reload(() => {});
  await flush();
  expect(stagesLaunched()).toEqual(['ship']);
  engine.keepRunning();
  engine.stopWhenFinished(done);
  runner.behavior = () => ({ exit: 'hang' });
  gate.open();
  await flush();
  expect(stagesLaunched()).toEqual(['ship']);
  // the run was imported with the request standing, so nothing is left to hold the stop
  await settled(engine);
  await clock.advance(10_000);
  expect(done).toHaveBeenCalledTimes(1);
});

test('keep running before the last run ends goes back to normal', async () => {
  const { engine, gate } = await shipping();
  const done = vi.fn();
  engine.stopWhenFinished(done);
  engine.keepRunning();
  gate.open();
  await vi.waitFor(() => expect(stagesLaunched()).toEqual(['ship', 'review']));
  await flush();
  expect(done).not.toHaveBeenCalled();
});

test('a run that ends as the request arrives is imported and its next stage held', async () => {
  const { engine, gate } = await shipping();
  const done = vi.fn();
  gate.open();
  await Promise.resolve();
  expect(engine.stopWhenFinished(done)).toBe(false);
  await settled(engine);
  await clock.advance(10_000);
  expect(stagesLaunched()).toEqual(['ship']);
  expect(done).toHaveBeenCalledTimes(1);
});

test('a next stage whose checkout is being prepared when the request arrives is not launched', async () => {
  const { engine, gate } = await shipping();
  const done = vi.fn();
  const prepare = workspaces.prepareReviewer.bind(workspaces);
  workspaces.prepareReviewer = async (...args) => (engine.stopWhenFinished(done), prepare(...args));
  gate.open();
  await settled(engine);
  await clock.advance(10_000);
  expect(stagesLaunched()).toEqual(['ship']);
  expect(executionsOf(engine.db)).toHaveLength(1);
  expect(done).toHaveBeenCalledTimes(1);
});

test.each(['keep running', 'the next start'] as const)('a request between two reviewers of a round holds the others, which %s launches', async (how) => {
  const config = everyRole(false);
  github.ready = { 'AshuLab/a': ready(1) };
  pull(50);
  const done = vi.fn();
  const gate = lateOpen();
  let engine: Awaited<ReturnType<typeof start>>;
  runner.behavior = (task) => {
    if (task.stage === 'ship') return { write: completed(task) };
    if (task.reviewer !== 'reviewer' || runner.tasks.length > 2) return { exit: 'hang' };
    engine.stopWhenFinished(done);
    return { when: gate.when, write: result(task, { ...ok, pr: { number: 50, headSha: SHA } }) };
  };
  engine = await start(1, config);
  await clock.advance(5 * MIN);
  await vi.waitFor(() => expect(runner.tasks).toHaveLength(2));
  await flush();
  expect(runner.tasks).toHaveLength(2);
  expect(done).not.toHaveBeenCalled();
  if (how === 'keep running') {
    engine.keepRunning();
    await vi.waitFor(() => expect(runner.tasks).toHaveLength(4));
  } else {
    gate.open();
    await settled(engine);
    await clock.advance(10_000);
    expect(done).toHaveBeenCalledTimes(1);
    await engine.shutdown();
    engine = await start(1, config);
    await clock.advance(5 * MIN);
    await vi.waitFor(() => expect(runner.tasks).toHaveLength(4));
  }
  expect(runner.tasks.slice(2).map((t) => t.reviewer)).toEqual(['seguridad-api', 'usabilidad']);
  expect(rows(engine.db)[0]).toMatchObject({ recoveries: 0 });
});

test('keep running retries a failed run that was held, spending that one retry', async () => {
  const { engine, gate } = await shipping(() => ({ sessionId: 's', exit: 'failed' }));
  engine.stopWhenFinished(() => {});
  runner.behavior = () => ({ exit: 'hang' });
  gate.open();
  await flush();
  expect(retriesOf(engine.db)).toEqual([]);
  engine.keepRunning();
  await vi.waitFor(() => expect(runner.tasks).toHaveLength(2));
  await flush();
  expect(runner.tasks).toHaveLength(2);
  expect(retriesOf(engine.db)).toMatchObject([{ type: 'execution_retried', data: { attempt: 2 } }]);
});

test('a retry held while its checkout was made is launched once by keep running, however long the checkout takes', async () => {
  github.ready = { 'AshuLab/a': ready(1, 2) };
  pull(50);
  runner.behavior = (task) => (task.epic === 2 ? { exit: 'hang' } : task.stage === 'ship' ? { write: completed(task) } : runner.tasks.filter((t) => t.stage === 'review').length === 1 ? { exit: 'failed' } : { exit: 'hang' });
  const engine = await start(2);
  const prepare = workspaces.prepareReviewer.bind(workspaces);
  const slow = lateOpen();
  let made = 0;
  workspaces.prepareReviewer = async (...args) => {
    made++;
    if (made === 2) engine.stopWhenFinished(() => {});
    if (made > 2) await slow.when;
    return prepare(...args);
  };
  await clock.advance(5 * MIN);
  await vi.waitFor(() => expect(made).toBe(2));
  await flush();
  engine.keepRunning();
  for (let i = 0; i < 20; i++) await flush();
  slow.open();
  for (let i = 0; i < 20; i++) await flush();
  expect(runner.tasks.filter((t) => t.stage === 'review')).toHaveLength(2);
});

test('an epic waiting for its retry does not hold the stop, and no run at all stops at once', async () => {
  const down: AgentFailure = { kind: 'api_error', detail: 'HTTP 503', exitCode: 1, signal: null, hostFreeMemMb: null, hostLoad: null };
  const { engine, gate } = await shipping(() => ({ sessionId: 's', exit: 'failed', failure: down }));
  gate.open();
  await settled(engine);
  expect(rows(engine.db)[0]!.retryAt).not.toBeNull();
  expect(engine.stopWhenFinished(() => {})).toBe(true);
  await clock.advance(60 * MIN);
  expect(runner.tasks).toHaveLength(1);
});

test('the other option of a failover waits for keep running', async () => {
  github.ready = { 'AshuLab/a': ready(1) };
  let engine: Awaited<ReturnType<typeof start>>;
  runner.behavior = (task) => (task.option === 'claude' ? (engine.stopWhenFinished(() => {}), outOf('claude')(task, { exit: 'hang' })) : { exit: 'hang' });
  engine = await start(1, failoverRepos({ author: [{ provider: 'spare' }] }));
  await clock.advance(5 * MIN);
  await settled(engine);
  expect(runner.tasks).toHaveLength(1);
  expect(rows(engine.db)[0]).toMatchObject({ status: 'running' });
  expect(eventTypes(engine.db)).toEqual([]); // the switch is written when it is made, so a restart does not write it twice
});

test('an epic reserved as the request arrives goes back to the queue', async () => {
  github.ready = { 'AshuLab/a': ready(1) };
  const engine = await start(1);
  const get = github.getIssue.bind(github);
  github.getIssue = async (repo, issue) => (engine.stopWhenFinished(() => {}), get(repo, issue));
  await clock.advance(5 * MIN);
  await settled(engine);
  expect(runner.tasks).toEqual([]);
  expect(rows(engine.db)[0]).toMatchObject({ status: 'queued', startedAt: null });
});

test('a stop during the wait is the stop of always', async () => {
  const { engine, gate } = await shipping();
  const done = vi.fn();
  engine.stopWhenFinished(done);
  await engine.shutdown();
  gate.open();
  await flush();
  expect(done).not.toHaveBeenCalled();
  expect(statuses(engine.db)).toEqual(['interrupted']);
});

test('no wake-up while stopping', async () => {
  const engine = await stoppedForQuota();
  expect(engine.stopWhenFinished(() => {})).toBe(true);
  fakeQuota.snapshots['/cfg/claude'] = back();
  await clock.advance(5 * HOUR);
  expect(rows(engine.db)[0]).toMatchObject({ status: 'needs_human', resumeAt: WAKE });
});

test('a resume waiting for the epic, and one asked while stopping, are refused', async () => {
  const { engine, gate } = await shipping();
  seedEpic(engine.db, 9, { status: 'needs_human', needsHumanKind: 'agent_needs_human' });
  const done = vi.fn();
  const waiting = refusal(engine.resumeEpic('AshuLab/a', 9, { answer: said }));
  await flush();
  engine.stopWhenFinished(done);
  await clock.advance(1000);
  expect(await waiting).toBe('saved while stopping');
  const before = storedAnswers(engine.db).length;
  expect(await refusal(engine.resumeEpic('AshuLab/a', 9, { answer: said }))).toBe('stopping');
  expect(storedAnswers(engine.db)).toHaveLength(before);
  await expect(engine.recoverEpic('AshuLab/a', 1)).rejects.toMatchObject({ code: 'recover.stopping' });
  gate.open();
  await settled(engine);
  await clock.advance(10_000);
  expect(done).toHaveBeenCalledTimes(1);
});

test('a check while stopping neither reserves the queue nor recovers what is held', async () => {
  const { engine, gate } = await shipping();
  seedEpic(engine.db, 7, { status: 'running', stage: 'review', prNumber: 50, prHeadSha: SHA, workspace: '/w' });
  const prepare = vi.spyOn(workspaces, 'prepareReviewer');
  const read = vi.spyOn(github, 'getIssue');
  engine.stopWhenFinished(() => {});
  settings = { ...settings, maxConcurrentEpics: 5 };
  await clock.advance(5 * MIN);
  await flush();
  expect(prepare).not.toHaveBeenCalled();
  expect(read.mock.calls.filter(([, issue]) => issue === 2)).toEqual([]);
  expect(eventTypes(engine.db)).toEqual([]);
  gate.open();
});

test('a recovery under way when the request arrives counts nothing', async () => {
  const engine = await start(1);
  seedEpic(engine.db, 7, { status: 'running', stage: 'review', prNumber: 50, prHeadSha: SHA, workspace: '/w' });
  const prepare = workspaces.prepareReviewer.bind(workspaces);
  workspaces.prepareReviewer = async (...args) => (engine.stopWhenFinished(() => {}), prepare(...args));
  await clock.advance(5 * MIN);
  await settled(engine);
  expect(runner.tasks).toEqual([]);
  expect(rows(engine.db)[0]).toMatchObject({ recoveries: 0 });
  expect(eventTypes(engine.db)).toEqual([]);
});

test('starting over drops the answer still pending', async () => {
  const died = await resumedAfterItsRunDied('ship', 'ship');
  expect(runner.tasks[0]!.context.answer).toBeUndefined();
  expect(storedAnswers(died.db)[0]!.doneAt).not.toBeNull();
});

test('one resume of an epic at a time: a second one is refused and stores nothing', async () => {
  const engine = await start(1);
  askedAt(engine.db, 'review', { epic: { needsHumanKind: 'review_limit' } });
  const first = engine.resumeEpic('AshuLab/a', 1, { answer: { side: 'author' } });
  const second = refusal(engine.resumeEpic('AshuLab/a', 1, { answer: { side: 'reviewer' } }));
  await flush();
  await clock.advance(1000);
  await first;
  expect(await second).toBe('not stopped');
  expect(storedAnswers(engine.db)).toMatchObject([{ side: 'author' }]);
});

test('a side decided again replaces the one no run received', async () => {
  const engine = await start(1);
  askedAt(engine.db, 'review', { epic: { needsHumanKind: 'review_limit' } });
  engine.db.insert(answers).values({ epicId: 1, at: clock.now(), stage: 'review', side: 'author', text: 'old', files: [], executionId: 'asked' }).run(); // the engine died before the label
  await answerResume(engine, { side: 'reviewer', text: 'new' });
  expect(runner.tasks[0]!.context.decisions).toMatchObject([{ side: 'reviewer', text: 'new' }]);
});

test('keep running after the last run ended, before the process does, goes on with the next stage', async () => {
  const { engine, gate } = await shipping();
  const done = vi.fn();
  engine.stopWhenFinished(done);
  gate.open();
  await settled(engine);
  runner.behavior = () => ({ exit: 'hang' });
  engine.keepRunning();
  await clock.advance(10_000);
  await vi.waitFor(() => expect(stagesLaunched()).toEqual(['ship', 'review']));
  expect(done).not.toHaveBeenCalled();
});

// Two hosts on one GitHub, each with its own database and runner (ADR 0127).
async function host(hostId: string) {
  const db = openDatabase(join(dir, `${hostId}.db`));
  dbs.push(db);
  const runner = new FakeAgentRunner();
  const engine = createEngine({ db, github, clock: new FakeClock(), hostId, repos: () => watched, settings: () => settings, profileDeclared: () => true, runner, workspaces, quota: fakeQuota.read, places: enginePlacesOf(join(dir, hostId)), pendingDir: join(dir, 'pending'), skills });
  await engine.start();
  return Object.assign(engine, { db, runner });
}
async function hosts(maxConcurrentEpics = 9) {
  settings = { pollIntervalMs: 5 * MIN, labels: defaultLabels, maxConcurrentEpics, maxExecutionHours: 4, maxExecutionRetries: 3, maxReviews: 5, maxLeadRounds: 3, autoResume: false, autoResumeMaxHours: 12 };
  watched = repos;
  return [await host('one'), await host('two')] as const;
}
type Host = Awaited<ReturnType<typeof host>>;
const launched = ({ runner }: Host) => runner.tasks.map((t) => `${t.epic}:${t.stage}`);
const both = (one: Host, two: Host) => [...launched(one), ...launched(two)].sort();
const listed = (engine: Host) => rows(engine.db).map((e) => e.issue);

test('two hosts that check at once launch each issue once, and the one that lost it shows nothing of it', async () => {
  github.ready = { 'AshuLab/a': [{ issue: 1, title: '' }, { issue: 2, title: '' }] };
  github.issues['AshuLab/a#3'] = { state: 'open', labels: [defaultLabels.triage] };
  const [one, two] = await hosts();
  await Promise.all([one.pollNow(), two.pollNow()]);

  expect(both(one, two)).toEqual(['1:ship', '2:ship', '3:triage']);
  for (const [engine, other] of [[one, two], [two, one]] as const) {
    expect(listed(engine).filter((issue) => listed(other).includes(issue))).toEqual([]);
    expect(engine.queue()).toEqual([]);
  }
  expect(Object.keys(github.claims).sort()).toEqual(['AshuLab/a#1', 'AshuLab/a#2', 'AshuLab/a#3']);
});

test('an issue queued on both and taken by the other leaves the queue with no label written and no agent', async () => {
  github.ready = { 'AshuLab/a': [{ issue: 1, title: '' }] };
  const [one, two] = await hosts(0);
  await one.pollNow();
  await two.pollNow();
  expect(ids(two)).toEqual(['AshuLab/a#1']);

  github.claims['AshuLab/a#1'] = 'one';
  github.issues['AshuLab/a#1'] = { state: 'open', labels: [defaultLabels.running] }; // what the winner leaves
  settings.maxConcurrentEpics = 9;
  await two.pollNow();
  expect(rows(two.db)).toEqual([]);
  expect(two.runner.tasks).toEqual([]);
  expect(github.issues['AshuLab/a#1']!.labels).toEqual([defaultLabels.running]);
});

test('an issue goes from triage to ship, stops and is answered on its host, and the other never launches it', async () => {
  github.issues['AshuLab/a#3'] = { state: 'open', labels: [defaultLabels.triage] };
  const [one, two] = await hosts();
  await one.pollNow();
  await two.pollNow();
  expect(launched(one)).toEqual(['3:triage']);

  // Stopped for a person, who puts the trigger or `ready` back: the other host's check finds it listed and claimed.
  for (const label of [defaultLabels.triage, defaultLabels.ready]) {
    one.db.update(epics).set({ status: 'needs_human', labelPending: false }).run();
    github.issues['AshuLab/a#3'] = { state: 'open', labels: [label] };
    github.ready = { 'AshuLab/a': [{ issue: 3, title: '' }] };
    await Promise.all([two.pollNow(), one.pollNow()]);
  }
  expect(launched(two)).toEqual([]);
  expect(rows(two.db)).toEqual([]);
  expect(launched(one).at(-1)).toBe('3:ship');
  expect(github.claims).toEqual({ 'AshuLab/a#3': 'one' });
});

test('an issue already claimed by this host starts; an unreadable claim is another host\'s', async () => {
  github.ready = { 'AshuLab/a': [{ issue: 1, title: '' }, { issue: 2, title: '' }] };
  github.claims = { 'AshuLab/a#1': 'one', 'AshuLab/a#2': null };
  const [one, two] = await hosts();
  await two.pollNow();
  await one.pollNow();
  expect(both(one, two)).toEqual(['1:ship']);
  expect(launched(one)).toEqual(['1:ship']);
});

test('nothing starts while GitHub does not answer about the claims, and the issue keeps its place', async () => {
  github.ready = { 'AshuLab/a': [{ issue: 1, title: '' }] };
  const [one] = await hosts();
  github.createClaimUnavailable = new GitHubRejected('GitHub answered HTTP 404: Not Found', 404);
  await one.pollNow();
  expect(rows(one.db)).toMatchObject([{ status: 'queued' }]);
  github.createClaimUnavailable = null;
  github.listClaimsUnavailable = new GitHubUnavailable('network', 'down');
  await one.pollNow();
  expect(rows(one.db)).toMatchObject([{ status: 'queued' }]);
  expect(one.runner.tasks).toEqual([]);
  expect(github.issues['AshuLab/a#1']!.labels).toEqual([defaultLabels.ready]);

  github.listClaimsUnavailable = null;
  await one.pollNow();
  expect(launched(one)).toEqual(['1:ship']);
});

test('a slot freed while the claim is asked writes nothing and launches nothing for that issue', async () => {
  github.ready = { 'AshuLab/a': [{ issue: 5, title: '' }] };
  const [one] = await hosts();
  let end!: () => void;
  const when = new Promise<void>((resolve) => (end = resolve));
  one.runner.behavior = (task) => (task.epic === 5 ? { exit: 'timed_out', when } : { exit: 'hang' });
  await one.pollNow();

  let answer!: (mine: boolean) => void;
  github.createClaim = () => new Promise<boolean>((resolve) => (answer = resolve));
  github.ready['AshuLab/a']!.push({ issue: 1, title: '' });
  const polling = one.pollNow();
  await vi.waitFor(() => expect(answer).toBeDefined());
  end();
  await vi.waitFor(() => expect(rows(one.db)[0]).toMatchObject({ status: 'needs_human', labelPending: false }));
  expect(launched(one)).toEqual(['5:ship']);
  expect(github.issues['AshuLab/a#1']!.labels).toEqual([defaultLabels.ready]);

  github.claims['AshuLab/a#1'] = 'two';
  answer(false);
  await polling;
  expect(launched(one)).toEqual(['5:ship']);
  expect(listed(one)).toEqual([5]);
});

test('each check lists the claims of a repository once', async () => {
  github.ready = { 'AshuLab/a': [{ issue: 1, title: '' }] };
  const [one] = await hosts();
  const list = vi.spyOn(github, 'listClaims');
  await one.pollNow();
  expect(list.mock.calls).toEqual([['AshuLab/a'], ['AshuLab/b']]);
});

test('a host that died between reserving and claiming claims the epic before it launches it, once', async () => {
  github.ready = { 'AshuLab/a': [{ issue: 1, title: '' }] };
  const db = openDatabase(join(dir, 'one.db'));
  seedEpic(db, 1, { status: 'running', stage: null });
  db.$client.close();
  github.createClaimUnavailable = new GitHubUnavailable('network', 'down');
  const [one] = await hosts();
  await one.pollNow();
  expect(one.runner.tasks).toEqual([]);
  expect(rows(one.db)).toMatchObject([{ status: 'running' }]);

  github.createClaimUnavailable = null;
  await one.pollNow();
  await one.pollNow();
  expect(launched(one)).toEqual(['1:ship']);
  expect(github.claims['AshuLab/a#1']).toBe('one');
});

test('a host that died between claiming and writing SQLite launches the issue once', async () => {
  github.ready = { 'AshuLab/a': [{ issue: 1, title: '' }] };
  github.claims = { 'AshuLab/a#1': 'one' };
  const [one] = await hosts();
  await one.pollNow();
  await one.pollNow();
  expect(launched(one)).toEqual(['1:ship']);
});

test('every live epic with no claim has this host\'s after a check, and one queued that never ran does not', async () => {
  const [one] = await hosts(0);
  seedEpic(one.db, 1, { status: 'queued' });
  seedExecution(one.db, 'e1', 1, { status: 'interrupted' });
  seedEpic(one.db, 2, { status: 'needs_human' });
  seedEpic(one.db, 3, { status: 'ready_for_test' });
  seedEpic(one.db, 4, { status: 'queued' });
  await one.pollNow();
  expect(github.claims).toEqual({ 'AshuLab/a#1': 'one', 'AshuLab/a#2': 'one', 'AshuLab/a#3': 'one' });
});

test('of two hosts on the same live epic the first to claim goes on, and the other launches nothing, writes nothing and records it as taken', async () => {
  const [one, two] = await hosts();
  for (const engine of [one, two]) {
    seedEpic(engine.db, 1, { status: 'running', stage: 'ship' });
    seedExecution(engine.db, 'e1', 1, { status: 'interrupted' });
  }
  const labels = vi.spyOn(github, 'setLabels');
  two.runner.behavior = () => ({ exit: 'hang' });
  await two.pollNow();
  labels.mockClear();
  await one.pollNow();
  await one.pollNow();
  expect(rows(one.db)).toMatchObject([{ status: 'cancelled', cancelKind: 'taken', cancelReason: 'another host has the issue', labelPending: false }]);
  expect(one.runner.tasks).toEqual([]);
  expect(labels).not.toHaveBeenCalled();
  expect(workspaces.cleanedUp.map((c) => c.epic)).toEqual([1]); // the only way anything goes from the disk, and it keeps unsaved work
  expect(rows(two.db)).toMatchObject([{ status: 'running' }]);
  expect(github.claims).toEqual({ 'AshuLab/a#1': 'two' });
});

test('an agent running here stops when another host has the issue, and what it ends with changes nothing', async () => {
  github.ready = { 'AshuLab/a': [{ issue: 1, title: '' }] };
  const [one] = await hosts();
  one.runner.behavior = () => ({ exit: 'hang' });
  await one.pollNow();

  github.claims['AshuLab/a#1'] = 'two';
  const labels = vi.spyOn(github, 'setLabels');
  await one.pollNow();
  await one.idle();
  expect(one.runner.stopped).toHaveLength(1);
  expect(rows(one.db)).toMatchObject([{ status: 'cancelled', cancelKind: 'taken' }]);
  expect(one.db.select().from(executions).all()).toMatchObject([{ status: 'interrupted' }]);
  expect(labels).not.toHaveBeenCalled();

  // Still the other's, `ready` back: it stays out. Released: it starts again, from the beginning.
  await one.pollNow();
  expect(rows(one.db)).toMatchObject([{ status: 'cancelled' }]);
  delete github.claims['AshuLab/a#1'];
  github.issues['AshuLab/a#1'] = { state: 'open', labels: [defaultLabels.ready] };
  await one.pollNow();
  expect(rows(one.db)).toMatchObject([{ status: 'running', stage: 'ship', cancelKind: null, cancelReason: null }]);
  expect(launched(one)).toEqual(['1:ship', '1:ship']);
});

test('an epic of a repository that left the configuration is not claimed or cancelled, and claims that cannot be read cancel nothing', async () => {
  const [one] = await hosts(0);
  seedEpic(one.db, 1, { repo: 'AshuLab/gone', status: 'ready_for_test' });
  seedEpic(one.db, 2, { status: 'needs_human' });
  github.claims = { 'AshuLab/gone#1': 'two', 'AshuLab/a#2': 'two' };
  github.listClaimsUnavailable = new GitHubUnavailable('network', 'down');
  await one.pollNow();
  expect(rows(one.db).map((e) => e.status)).toEqual(['ready_for_test', 'needs_human']);

  github.listClaimsUnavailable = null;
  delete github.claims['AshuLab/gone#1'];
  await one.pollNow();
  expect(rows(one.db).map((e) => e.status)).toEqual(['ready_for_test', 'cancelled']);
  expect(Object.keys(github.claims)).toEqual(['AshuLab/a#2']);
});

test('a finished issue leaves no claim, and the other host takes it when it is ready again', async () => {
  github.ready = { 'AshuLab/a': [{ issue: 1, title: '' }] };
  const [one, two] = await hosts();
  one.runner.behavior = () => ({ exit: 'hang' });
  await one.pollNow();
  github.ready = {};
  github.issues['AshuLab/a#1'] = { state: 'closed', labels: [] };
  const remove = github.deleteClaim.bind(github);
  const stoppedFirst: number[] = [];
  vi.spyOn(github, 'deleteClaim').mockImplementation((repo, issue) => {
    stoppedFirst.push(one.runner.stopped.length);
    return remove(repo, issue);
  });
  await one.pollNow();
  await one.idle();
  await one.pollNow();
  expect(rows(one.db)).toMatchObject([{ status: 'cancelled', cancelKind: 'issue_closed' }]);
  expect(github.claims).toEqual({});
  expect(stoppedFirst).toEqual([1]);

  github.issues['AshuLab/a#1'] = { state: 'open', labels: [defaultLabels.ready] };
  github.ready = { 'AshuLab/a': [{ issue: 1, title: '' }] };
  await two.pollNow();
  expect(launched(two)).toEqual(['1:ship']);
  expect(github.claims).toEqual({ 'AshuLab/a#1': 'two' });
});

test('a claim goes when its epic is merged or cancelled, and stays while it has not ended, is another host\'s or has no row', async () => {
  const [one] = await hosts(0);
  seedEpic(one.db, 1, { status: 'merged' });
  seedEpic(one.db, 2, { status: 'cancelled', cancelKind: 'issue_closed' });
  seedEpic(one.db, 3, { status: 'needs_human' });
  seedEpic(one.db, 4, { status: 'ready_for_test' });
  seedEpic(one.db, 5, { status: 'queued' });
  seedEpic(one.db, 6, { status: 'cancelled', cancelKind: 'taken' });
  github.claims = Object.fromEntries([1, 2, 3, 4, 5, 6, 7].map((n) => [`AshuLab/a#${n}`, n === 6 ? 'two' : 'one']));
  seedEpic(one.db, 8, { status: 'merged' });
  github.claims['AshuLab/a#8'] = null; // a claim nobody can read
  await one.pollNow();
  expect(Object.keys(github.claims).sort()).toEqual(['AshuLab/a#3', 'AshuLab/a#4', 'AshuLab/a#5', 'AshuLab/a#6', 'AshuLab/a#7', 'AshuLab/a#8']);
});

test.each(['merged', 'closed'] as const)('a final pull request that is %s releases the claim', async (state) => {
  const [one] = await hosts(0);
  seedEpic(one.db, 1, { status: 'ready_for_test', prNumber: 50 });
  pull(50, { state });
  github.claims = { 'AshuLab/a#1': 'one' };
  await one.pollNow();
  expect(rows(one.db)).toMatchObject([{ status: state === 'merged' ? 'merged' : 'cancelled' }]);
  expect(github.claims).toEqual({});
});

test('an issue claimed and not started loses its claim in the check that finds it is not ready', async () => {
  const [one] = await hosts();
  seedEpic(one.db, 1, { status: 'queued' });
  github.claims = { 'AshuLab/a#1': 'one' };
  github.issues['AshuLab/a#1'] = { state: 'open', labels: [] };
  await one.pollNow();
  expect(rows(one.db)).toMatchObject([{ status: 'cancelled', cancelKind: 'ready_removed' }]);
  expect(github.claims).toEqual({});
});

test('a claim that could not be deleted is tried again at the next check, and holds up nothing', async () => {
  const [one] = await hosts();
  seedEpic(one.db, 1, { status: 'merged' });
  github.claims = { 'AshuLab/a#1': 'one' };
  github.ready = { 'AshuLab/a': [{ issue: 2, title: '' }] };
  github.deleteClaimUnavailable = new GitHubUnavailable('network', 'down');
  await one.pollNow();
  expect(launched(one)).toEqual(['2:ship']);
  expect(github.claims['AshuLab/a#1']).toBe('one');
  expect(one.lastCheck('AshuLab/a')).toMatchObject({ ok: true });

  github.deleteClaimUnavailable = null;
  one.stop();
  const again = await host('one'); // a restart: the same database, nothing kept in memory
  await again.pollNow();
  expect(github.claims).toEqual({ 'AshuLab/a#2': 'one' });
});

test('a live epic whose claim GitHub refuses shows why on its repository, and the others go on', async () => {
  const [one] = await hosts();
  seedEpic(one.db, 1, { status: 'running', stage: 'ship' });
  github.ready = { 'AshuLab/b': [{ issue: 2, title: '' }] };
  const create = github.createClaim.bind(github);
  vi.spyOn(github, 'createClaim').mockImplementation(async (repo, issue, hostId) => {
    if (repo === 'AshuLab/a') throw new GitHubRejected('GitHub answered HTTP 403: Resource not accessible', 403);
    return create(repo, issue, hostId);
  });
  await one.pollNow();
  expect(one.lastCheck('AshuLab/a')).toMatchObject({ ok: false, error: 'GitHub answered HTTP 403: Resource not accessible' });
  expect(launched(one)).toEqual(['2:ship']);
});

test('the claim of an ended epic stays until its labels are written, so they never change those of the next host', async () => {
  const [one] = await hosts(0);
  seedEpic(one.db, 1, { status: 'merged', labelPending: true });
  github.claims = { 'AshuLab/a#1': 'one' };
  github.issues['AshuLab/a#1'] = { state: 'closed', labels: [defaultLabels.running] };
  const refused = vi.spyOn(github, 'setLabels').mockRejectedValue(new GitHubRejected('GitHub answered HTTP 403: Forbidden', 403));
  await one.pollNow();
  expect(github.claims).toEqual({ 'AshuLab/a#1': 'one' });

  refused.mockRestore();
  await one.pollNow();
  expect(github.issues['AshuLab/a#1']!.labels).toEqual([]);
  expect(github.claims).toEqual({});
});

test('a claim GitHub says exists and does not list cancels nothing: the epic waits and goes on once it is known', async () => {
  const [one] = await hosts();
  seedEpic(one.db, 1);
  seedExecution(one.db, 'e1', 1, { status: 'interrupted' });
  github.ready = { 'AshuLab/a': [{ issue: 2, title: '' }] };
  const create = vi.spyOn(github, 'createClaim').mockResolvedValue(false);
  await one.pollNow();
  await one.pollNow();
  expect(rows(one.db)).toMatchObject([{ issue: 1, status: 'running', cancelKind: null }, { issue: 2, status: 'queued' }]);
  expect(one.runner.tasks).toEqual([]);

  create.mockRestore();
  github.claims = { 'AshuLab/a#1': 'one', 'AshuLab/a#2': 'one' };
  await one.pollNow();
  await one.pollNow();
  expect(launched(one).sort()).toEqual(['1:ship', '2:ship']);
});

test('a resume of an issue another host has is refused, with nothing written, and the host that has it does not go on', async () => {
  const [one, two] = await hosts();
  for (const engine of [one, two]) seedEpic(engine.db, 1, { status: 'needs_human', needsHumanKind: 'agent_needs_human' });
  github.claims = { 'AshuLab/a#1': 'one' };
  github.issues['AshuLab/a#1'] = { state: 'open', labels: [defaultLabels.needsHuman] };
  expect(await refusal(two.resumeEpic('AshuLab/a', 1, { answer: { text: 'this' } }))).toBe('taken by another host');
  expect(github.issues['AshuLab/a#1']!.labels).toEqual([defaultLabels.needsHuman]);
  expect(two.db.select().from(answers).all()).toEqual([]);
  await one.pollNow();
  expect(both(one, two)).toEqual([]);

  github.listClaimsUnavailable = new GitHubUnavailable('network', 'down');
  expect(await refusal(one.resumeEpic('AshuLab/a', 1))).toBe('github unavailable');
  expect(github.issues['AshuLab/a#1']!.labels).toEqual([defaultLabels.needsHuman]);
});

test.each(['two', 'one'] as const)('a repo back during a check launches its epic only once the claim is known (%s has it)', async (holder) => {
  const [one] = await hosts();
  watched = repos.slice(1);
  await one.pollNow();
  seedEpic(one.db, 1, { status: 'repo_removed', removedFrom: 'running' });
  seedExecution(one.db, 'e1', 1, { status: 'interrupted' });
  github.claims = { 'AshuLab/a#1': holder };
  let go!: () => void;
  const gate = new Promise<void>((resolve) => (go = resolve));
  const list = github.listClaims.bind(github);
  const seen: string[][] = []; // what was launched when each listing of the claims was asked
  vi.spyOn(github, 'listClaims').mockImplementation(async (repo) => {
    if (repo === 'AshuLab/a') seen.push(launched(one));
    else if (seen.length === 0) await gate;
    return list(repo);
  });
  const polling = one.pollNow();
  await flush();
  one.reload(() => (watched = repos));
  go();
  await polling;
  expect(seen[0]).toEqual([]);
  expect(launched(one)).toEqual(holder === 'one' ? ['1:ship'] : []);
  expect(rows(one.db)).toMatchObject([holder === 'one' ? { status: 'running', recoveries: 0 } : { status: 'cancelled', cancelKind: 'taken' }]);
});

// Each is something a check does by itself to a live epic: none may happen before the claim is known, and all do after.
test.each<[string, (db: Db) => void]>([
  ['a cut run', (db) => (seedEpic(db, 1), seedExecution(db, 'e1', 1, { status: 'interrupted' }))],
  ['a retry', (db) => (seedEpic(db, 1), seedExecution(db, 'e1', 1, { status: 'finished', failureKind: 'crashed', error: 'crash', finishedAt: 0 }))],
  ['a run whose result was not read', (db) => (seedEpic(db, 1), seedExecution(db, 'e1', 1, { status: 'finished', finishedAt: 0 }))],
  ['a start with no stage', (db) => seedEpic(db, 1, { stage: null })],
  ['labels to write', (db) => seedEpic(db, 1, { status: 'ready_for_test', labelPending: true })],
  ['a wait for the quota that is over', (db) => (seedEpic(db, 1, { status: 'needs_human', needsHumanKind: 'usage_limit', resumeAt: 0, waitAsked: true }), seedExecution(db, 'e1', 1, { status: 'failed', harness: 'claude', failureKind: 'usage_limit', finishedAt: 0 }))],
])('%s waits until the claim of its epic is known', async (_, seed) => {
  const db = openDatabase(join(dir, 'one.db'));
  seed(db);
  const state = (d: Db) => [rows(d), executionsOf(d), d.select().from(callerResults).all(), d.select().from(epicEvents).all()];
  db.$client.close();
  fakeQuota.snapshots.claude = { provider: 'claude', status: 'ok', checkedAt: 0, windows: [{ id: 'w', label: 'w', usedPercent: 1 }] };
  github.createClaimUnavailable = new GitHubUnavailable('network', 'down');
  const labels = vi.spyOn(github, 'setLabels');
  const [one] = await hosts();
  const before = state(one.db);
  await one.pollNow();
  await one.pollNow();
  expect(state(one.db)).toEqual(before);
  expect(one.runner.tasks).toEqual([]);
  expect(labels).not.toHaveBeenCalled();

  github.createClaimUnavailable = null;
  await one.pollNow();
  await flush();
  await one.pollNow();
  expect(github.claims).toEqual({ 'AshuLab/a#1': 'one' });
  expect(state(one.db)).not.toEqual(before);
  expect(labels.mock.calls.length + one.runner.tasks.length).toBeGreaterThan(0);
});

test('the claim stays while the agent of an ended epic is still stopping', async () => {
  github.ready = { 'AshuLab/a': [{ issue: 1, title: '' }] };
  const [one] = await hosts();
  await one.pollNow();
  one.db.update(epics).set({ status: 'cancelled', cancelKind: 'issue_closed', labelPending: false }).run();
  await one.pollNow();
  expect(github.claims).toEqual({ 'AshuLab/a#1': 'one' });

  one.db.update(executions).set({ status: 'interrupted' }).run();
  await one.pollNow();
  expect(github.claims).toEqual({});
});

test('an epic taken by another host while its launch is being prepared launches nothing', async () => {
  github.ready = { 'AshuLab/a': [{ issue: 1, title: '' }] };
  const [one] = await hosts();
  let go!: () => void;
  const gate = new Promise<void>((resolve) => (go = resolve));
  const prepare = workspaces.prepareAuthor.bind(workspaces);
  workspaces.prepareAuthor = async (repo, epic) => (await gate, prepare(repo, epic));
  const polling = one.pollNow();
  await flush();
  github.claims['AshuLab/a#1'] = 'two';
  go();
  await polling;
  await one.pollNow();
  await one.idle();
  expect(rows(one.db)).toMatchObject([{ status: 'cancelled', cancelKind: 'taken' }]);
  expect(one.runner.alive.size).toBe(0);
});

test('a restart launches nothing of a repository that refuses to list its claims', async () => {
  const db = openDatabase(join(dir, 'one.db'));
  seedEpic(db, 1);
  seedExecution(db, 'e1', 1, { status: 'interrupted' });
  db.$client.close();
  github.listClaimsUnavailable = new GitHubRejected('GitHub answered HTTP 403: Forbidden', 403);
  const [one] = await hosts();
  await one.pollNow();
  expect(one.runner.tasks).toEqual([]);

  github.listClaimsUnavailable = null;
  await one.pollNow();
  expect(launched(one)).toEqual(['1:ship']);
});

test('a stage being prepared when the claim is lost is not launched until this host has it again', async () => {
  github.ready = { 'AshuLab/a': [{ issue: 1, title: '' }] };
  pull(50);
  const [one] = await hosts();
  let go!: () => void;
  const gate = new Promise<void>((resolve) => (go = resolve));
  const prepare = workspaces.prepareReviewer.bind(workspaces);
  const prepared = vi.spyOn(workspaces, 'prepareReviewer').mockImplementation(async (...args) => (await gate, prepare(...args)));
  one.runner.behavior = (task) => (task.stage === 'ship' ? { sessionId: 's', write: completed(task) } : { exit: 'hang' });
  await one.pollNow();
  await vi.waitFor(() => expect(prepared).toHaveBeenCalled());

  delete github.claims['AshuLab/a#1'];
  github.createClaimUnavailable = new GitHubUnavailable('network', 'down');
  await one.pollNow();
  go();
  await flush();
  await flush();
  expect(launched(one)).toEqual(['1:ship']);

  github.createClaimUnavailable = null;
  await one.pollNow();
  await vi.waitFor(() => expect(launched(one)).toEqual(['1:ship', '1:review']));
});
