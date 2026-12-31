import { mkdtempSync, rmSync } from 'node:fs';
import { tmpdir } from 'node:os';
import { join } from 'node:path';
import Database from 'better-sqlite3';
import { drizzle } from 'drizzle-orm/better-sqlite3';
import { eq } from 'drizzle-orm';
import { afterEach, beforeEach, expect, test } from 'vitest';
import { callerResults } from '../storage/caller-results.ts';
import { openDatabase, type Db } from '../storage/db.ts';
import { epicEvents } from '../storage/events.ts';
import { executions } from '../storage/executions.ts';
import { epics, epicStates } from '../storage/schema.ts';
import { renderPanel } from '../terminal/dashboard/plain.ts';
import { buildSnapshot, optionsOf, watchedOf } from './snapshot.ts';
import { defaultLabels } from '../orchestration/github.ts';

let dir: string;
let db: Db;
beforeEach(() => {
  dir = mkdtempSync(join(tmpdir(), 'carrier-snapshot-'));
  db = openDatabase(join(dir, 'carrier.db'));
});
afterEach(() => {
  db.$client.close();
  rmSync(dir, { recursive: true, force: true });
});

const add = (issue: number, status: (typeof epicStates)[number], extra: Partial<typeof epics.$inferInsert> = {}) =>
  db.insert(epics).values({ repo: 'acme/web', issue, status, ...extra }).returning().get();
let slices: Parameters<typeof buildSnapshot>[1]['slices'] = () => null;
const snapshot = (now = 100_000) => buildSnapshot(db, { now, maxConcurrentEpics: 3, maxReviews: 5, finishedWindowDays: 15, startedAt: 40_000, repos: 2, nextCheckAt: 160_000, problem: null, paused: false, slices, version: '0.1.0', pollIntervalMs: 300_000, labels: defaultLabels });

test('an epic shows its own cap of rounds: the granted roundLimit, else the live maxReviews', () => {
  add(1, 'running', { round: 5, roundLimit: 10 });
  add(2, 'running', { round: 2 });
  expect(snapshot().epics.map((e) => [e.issue, e.maxReviews])).toEqual([[1, 10], [2, 5]]);
});

test('an epic stopped with a resumeAt carries it, and one with none has no such field', () => {
  add(1, 'needs_human', { needsHumanKind: 'usage_limit', resumeAt: 190_000 });
  add(2, 'needs_human', { needsHumanKind: 'usage_limit' });
  const [waiting, plain] = snapshot().epics;
  expect(waiting).toMatchObject({ issue: 1, resumeAt: 190_000 });
  expect(plain).not.toHaveProperty('resumeAt');
  expect(renderPanel(snapshot()).join('\n')).toContain('resumes: in 1m 30s');
});

test('a running epic waiting to retry carries its due time, and one that is not waiting has no such field', () => {
  add(1, 'running', { retryAt: 130_000 });
  add(2, 'running');
  add(3, 'needs_human', { needsHumanKind: 'retries_exhausted', retryAt: 130_000 });
  const [waiting, plain, stopped] = snapshot().epics;
  expect(waiting).toMatchObject({ issue: 1, retryAt: 130_000 });
  expect(plain).not.toHaveProperty('retryAt');
  expect(stopped).not.toHaveProperty('retryAt');
  expect(renderPanel(snapshot()).join('\n')).toContain('retries: in 30s');
});

test('an epic carries its stage, round, links, activity, error and the blockers of the last review that asked for changes', () => {
  const epic = add(12, 'running', {
    stage: 'fix', round: 2, prNumber: 50, startedAt: 1_000, stageStartedAt: 40_000, lastActivityAt: 90_000, lastError: 'the agent process ended with an error',
  });
  const base = { epicId: epic.id, stage: 'review' as const, resultPath: '/r', startedAt: 1_000 };
  const review = (executionId: string, outcome: string, result: object) => {
    db.insert(executions).values({ ...base, executionId }).run();
    db.insert(callerResults).values({ executionId, outcome, result: JSON.stringify(result) }).run();
  };
  review('r1', 'changes_requested', { blockers: [{ title: 'a' }, { title: 'b' }, { title: 'c' }] });
  review('r2', 'changes_requested', { blockers: [{ title: 'a' }, { title: 'b' }] });

  expect(snapshot().epics).toEqual([
    {
      repo: 'acme/web', issue: 12, status: 'running', stage: 'fix', round: 2, maxReviews: 5, blockers: 2, stageSince: 40_000, lastActivityAt: 90_000,
      issueUrl: 'https://github.com/acme/web/issues/12', prUrl: 'https://github.com/acme/web/pull/50',
      lastError: 'the agent process ended with an error', needsHumanReason: null, slices: null, executionId: 'r2',
      title: null, labels: [], queuedAt: 0, startedAt: 1_000, finishedAt: null, branch: null, workspace: null, needsHumanKind: null, blockerTitles: ['a', 'b'], agents: null,
    },
  ]);
});

test('watched lists every repo with the agents it resolves to and its last check, ok and unchecked before the first poll', () => {
  const agent = (harness: 'claude' | 'codex', model: string) => ({ profile: 'secret-profile', option: 'o', harness, model });
  const repos = ['acme/web', 'acme/api'].map((name) => ({ name, agents: { author: agent('claude', 'm-author'), reviewer: { ...agent('codex', 'm-review'), provider: 'ollama' as const } } }));
  const checks: Record<string, { at: number; ok: boolean; error: string | null }> = { 'acme/api': { at: 90_000, ok: false, error: 'GitHub unavailable (rate_limited: HTTP 403)' } };
  const watched = watchedOf(repos, (repo) => checks[repo]);
  const agents = { author: { harness: 'claude', model: 'm-author', provider: null }, reviewer: { harness: 'codex', model: 'm-review', provider: 'ollama' } };
  expect(watched).toEqual([
    { repo: 'acme/web', lastCheckedAt: null, ok: true, error: null, agents },
    { repo: 'acme/api', lastCheckedAt: 90_000, ok: false, error: 'GitHub unavailable (rate_limited: HTTP 403)', agents },
  ]);
  expect(buildSnapshot(db, { now: 1, maxConcurrentEpics: 3, maxReviews: 5, finishedWindowDays: 15, startedAt: 0, repos: 2, nextCheckAt: null, problem: null, paused: false, slices, version: '0.1.0', pollIntervalMs: 1, labels: defaultLabels, watched }).watched).toBe(watched);
});

test('finished lists the merged and cancelled epics inside the window, newest first, and nothing else', () => {
  const day = 86_400_000;
  const now = 20 * day;
  const edge = now - 15 * day;
  const edgeEpic = add(1, 'merged', { finishedAt: edge, prNumber: 101, title: 'Edge', labels: ['solve:epic'] });
  add(2, 'merged', { finishedAt: edge - 1 });
  add(3, 'cancelled', { finishedAt: now - day, cancelReason: 'final PR closed', cancelKind: 'pr_closed' });
  add(4, 'merged', { finishedAt: now - 2 * day, cancelKind: 'taken' });
  add(6, 'cancelled', { finishedAt: now - 3 * day, cancelReason: 'before kinds existed' });
  add(5, 'merged', { finishedAt: null });
  for (const status of epicStates.filter((s) => s !== 'merged' && s !== 'cancelled')) add(10 + epicStates.indexOf(status), status, { finishedAt: now - 1000 });
  db.insert(executions).values({ executionId: 'exec-edge', epicId: edgeEpic.id, stage: 'ship', resultPath: '/r', startedAt: 1000 }).run();
  const s = snapshot(now);
  expect(s.finished.map((f) => [f.issue, f.status])).toEqual([[3, 'cancelled'], [4, 'merged'], [6, 'cancelled'], [1, 'merged']]);
  expect(s.finished[0]).toEqual({ repo: 'acme/web', issue: 3, title: null, labels: [], prNumber: null, finishedAt: now - day, status: 'cancelled', cancelReason: 'final PR closed', cancelKind: 'pr_closed', executionId: null });
  expect(s.finished.slice(1, 3).map((f) => f.cancelKind)).toEqual([null, null]);
  expect(s.finished[3]).toEqual({ repo: 'acme/web', issue: 1, title: 'Edge', labels: ['solve:epic'], prNumber: 101, finishedAt: edge, status: 'merged', cancelReason: null, cancelKind: null, executionId: 'exec-edge' });
  expect(s.done.map((d) => d.issue)).toEqual([epicStates.indexOf('ready_for_test') + 10]);
});

test('a ready-for-test epic carries its unanswered observations only when it has them', () => {
  add(1, 'ready_for_test', { finishedAt: 5000, unansweredObservations: 3, unansweredReason: 'last_round' });
  add(2, 'ready_for_test', { finishedAt: 4000 });
  expect(snapshot().done.map((d) => [d.issue, d.unansweredObservations])).toEqual([[1, { count: 3, reason: 'last_round' }], [2, undefined]]);
});

test('the options of the extra reviewers are given by key, and the stopped epic names the key of the one that stopped it', () => {
  const providers = { claude: { harness: 'claude' as const }, codex: { harness: 'codex' as const } };
  const withOptions = { ...severalConfig, providers, agents: { ...severalConfig.agents, extraReviewers: severalConfig.agents.extraReviewers!.map((extra, i) => ({ ...extra, option: ['codex', 'claude'][i] })) } } as never;
  expect(optionsOf({ config: withOptions, authorOption: 'claude', reviewerOption: 'codex' })).toEqual({ names: ['claude', 'codex'], author: 'claude', reviewer: 'codex', extraReviewers: { 'seguridad-api': 'codex', usabilidad: 'claude' } });
  const { id } = add(1, 'needs_human', { stage: 'review', startedAt: 500, finishedAt: 900, config: withOptions });
  run(id, 'b', 2_000, { reviewer: 'seguridad-api', status: 'failed', failureKind: 'usage_limit' });
  expect(snapshot().epics[0]!.options).toMatchObject({ extraReviewers: { 'seguridad-api': 'codex', usabilidad: 'claude' }, failed: 'seguridad-api' });
});

test('an epic saved before the names still builds, giving its extra reviewers without key, name or type and no options by key', () => {
  const saved = { name: 'acme/web', providers: { claude: { harness: 'claude' as const } }, agents: { author: agentOf('claude', 'opus'), reviewer: agentOf('codex', 'gpt'), extraReviewers: [agentOf('agy', 'flash'), agentOf('claude', 'sonnet')] } } as never;
  add(1, 'running', { config: saved });
  const [epic] = snapshot().epics;
  expect(epic!.agents!.extraReviewers).toEqual([{ harness: 'agy', model: 'flash', provider: null }, { harness: 'claude', model: 'sonnet', provider: null }]);
  expect(epic!.options).not.toHaveProperty('extraReviewers');
});

// --- a round of several reviewers, and a session for each running execution of an epic ---

const agentOf = (harness: 'claude' | 'codex' | 'agy', model: string) => ({ profile: `${harness}-p`, harness, model });
const severalConfig = { name: 'acme/web', agents: { author: agentOf('claude', 'opus'), reviewer: agentOf('codex', 'gpt'), extraReviewers: [{ ...agentOf('agy', 'flash'), key: 'seguridad-api', name: 'Seguridad API', type: 'security' }, { ...agentOf('claude', 'sonnet'), key: 'usabilidad', name: 'Usabilidad', type: 'ux', provider: 'ollama' as const }] } } as unknown as NonNullable<(typeof epics.$inferInsert)['config']>;
const run = (epicId: number, executionId: string, startedAt: number, extra: Partial<typeof executions.$inferInsert> = {}) =>
  db.insert(executions).values({ executionId, epicId, stage: 'review', status: 'finished', resultPath: '/r.json', startedAt, ...extra }).run();
const verdict = (executionId: string, outcome: 'completed' | 'changes_requested' | 'needs_human') => db.insert(callerResults).values({ executionId, outcome, result: JSON.stringify({ outcome, blockers: [] }) }).run();
const none = (epicId: number, round: number, headSha: string, slot: string, why: string, at = 2_000) =>
  db.insert(epicEvents).values({ epicId, at, type: 'reviewer_no_verdict', data: { round, headSha, none: { slot, kind: 'agent_needs_human', why } } }).run();

test('the count is of the latest round that was decided, not of one still waiting for a reviewer, and not of a head a moved pull request set aside', () => {
  const { id } = add(1, 'running', { stage: 'review', round: 2, startedAt: 500, config: { ...severalConfig, agents: { ...severalConfig.agents, extraReviewers: [{ ...agentOf('agy', 'flash'), key: 'seguridad-api', name: 'Seguridad API', type: 'security' }] } } as never });
  run(id, 'a1', 1_000, { reviewer: 'reviewer', round: 1, headSha: 'H1' });
  run(id, 'b1', 1_100, { reviewer: 'seguridad-api', round: 1, headSha: 'H1' });
  verdict('a1', 'completed');
  verdict('b1', 'completed');
  run(id, 'a2', 2_000, { reviewer: 'reviewer', round: 2, headSha: 'H2' }); // round 2 waits for seguridad-api
  verdict('a2', 'completed');
  run(id, 'b2', 2_100, { reviewer: 'seguridad-api', round: 2, headSha: 'H2', status: 'running' });

  expect(snapshot().epics[0]!.reviewers).toEqual({ given: 2, of: 2, none: [] }); // round 1's

  db.update(callerResults).set({ outcome: 'superseded' }).where(eq(callerResults.executionId, 'a1')).run(); // round 1's head moved: nothing decided is left
  expect(snapshot().epics[0]).not.toHaveProperty('reviewers');
});

test('an epic with one reviewer carries no count, and neither does an epic that has no round yet', () => {
  const one = { name: 'acme/web', agents: { author: agentOf('claude', 'opus'), reviewer: agentOf('codex', 'gpt') } } as unknown as NonNullable<(typeof epics.$inferInsert)['config']>;
  const { id } = add(1, 'running', { stage: 'fix', round: 1, startedAt: 500, config: one });
  run(id, 'a', 1_000, { reviewer: 'reviewer', round: 1, headSha: 'H1' });
  verdict('a', 'changes_requested');
  add(2, 'running', { stage: 'ship', startedAt: 500, config: severalConfig });

  const [single, early] = snapshot().epics;
  expect(single).not.toHaveProperty('reviewers');
  expect(early).not.toHaveProperty('reviewers');
});

test('a ready-for-test epic with fewer verdicts than reviewers carries the count too', () => {
  const { id } = add(1, 'ready_for_test', { round: 1, startedAt: 500, finishedAt: 5_000, reviewedSha: 'H1', config: severalConfig });
  run(id, 'a', 1_000, { reviewer: 'reviewer', round: 1, headSha: 'H1' });
  verdict('a', 'completed');
  none(id, 1, 'H1', 'seguridad-api', 'ran out of usage');
  none(id, 1, 'H1', 'usabilidad', 'the skill mine is not installed');

  expect(snapshot().done[0]!.reviewers).toEqual({ given: 1, of: 3, none: [{ slot: 'seguridad-api', why: 'ran out of usage' }, { slot: 'usabilidad', why: 'the skill mine is not installed' }] });
});

// --- the lead reviewer: the app's stage has no `lead`, so the snapshot reports a review with a flag ---

const leadConfig = { ...severalConfig, agents: { ...severalConfig.agents, leadReviewer: agentOf('claude', 'opus-lead') } } as unknown as NonNullable<(typeof epics.$inferInsert)['config']>;

test('the stage lead is reported as review with a lead flag, never as lead, in the epic and in the session of the lead', () => {
  const { id } = add(1, 'running', { stage: 'lead', round: 2, leadRound: 1, startedAt: 500, config: leadConfig, reviewedSha: 'H1' });
  run(id, 'lead-run', 2_000, { stage: 'lead', reviewer: 'lead', status: 'running', harness: 'claude', model: 'opus-lead' });
  add(2, 'running', { stage: 'review', round: 1, config: leadConfig });

  const s = snapshot();
  expect(s.epics[0]).toMatchObject({ issue: 1, stage: 'review', lead: true, round: 2, reviewedSha: 'H1' });
  expect(s.epics[1]).not.toHaveProperty('lead');
  expect(s.sessions).toEqual([{ executionId: 'lead-run', repo: 'acme/web', issue: 1, stage: 'review', lead: true, round: 2, harness: 'claude', model: 'opus-lead', startedAt: 2_000, last: null, reviewer: 'lead' }]);
  expect(JSON.stringify(s)).not.toContain('"stage":"lead"');
  expect(renderPanel(s).join('\n')).toContain('#1'); // the terminal panel reads the same stage
});

test('a fix the lead asked for says so, and a fix the reviewers asked for does not', () => {
  add(71, 'running', { stage: 'fix', leadRound: 1 });
  add(72, 'running', { stage: 'fix' });
  add(73, 'running', { stage: 'review', leadRound: 1 });
  expect(snapshot().epics.filter((e) => e.issue > 70).map((e) => e.leadFix ?? false)).toEqual([true, false, false]);
});

test('a triage or a refine is reported as ship with what it prepares, never as triage, in the epic and in its session', () => {
  const { id } = add(1, 'running', { stage: 'triage', startedAt: 500, config: leadConfig });
  run(id, 'triage-run', 2_000, { stage: 'triage', status: 'running', harness: 'claude', model: 'opus' });
  add(2, 'running', { stage: 'ship', config: leadConfig });
  add(3, 'running', { stage: 'refine', config: leadConfig });

  const s = snapshot();
  expect(s.epics[0]).toMatchObject({ issue: 1, stage: 'ship', preparing: 'triage' });
  expect(s.epics[1]).not.toHaveProperty('preparing');
  expect(s.epics[2]).toMatchObject({ issue: 3, stage: 'ship', preparing: 'refine' });
  expect(s.sessions[0]).toMatchObject({ executionId: 'triage-run', stage: 'ship', preparing: 'triage' });
  expect(JSON.stringify(s)).not.toMatch(/"stage":"(triage|refine)"/);
});

test('the blockers of an epic in the lead\'s exchange are the lead\'s open ones, and the reviewers\' that were answered are not counted', () => {
  const { id } = add(1, 'running', { stage: 'fix', round: 1, leadRound: 1, startedAt: 500, config: leadConfig });
  const answer = (executionId: string, stage: 'review' | 'lead', outcome: string, result: object) => {
    db.insert(executions).values({ epicId: id, stage, reviewer: stage === 'lead' ? 'lead' : 'reviewer', executionId, resultPath: '/r', startedAt: 0 }).run();
    db.insert(callerResults).values({ executionId, outcome, result: JSON.stringify(result) }).run();
  };
  answer('r1', 'review', 'completed', { outcome: 'completed' });
  answer('l1', 'lead', 'changes_requested', { blockers: [{ title: 'the rollback is untested' }] });

  expect(snapshot().epics[0]).toMatchObject({ stage: 'fix', blockers: 1, blockerTitles: ['the rollback is untested'] });
});

test('an epic that was approved carries the head the lead approved beside the head the reviewers agreed on, and whether its result says it submitted an approval; one without a lead carries none of them', () => {
  const approved = add(1, 'ready_for_test', { finishedAt: 90_000, startedAt: 500, reviewedSha: 'H1', approvedSha: 'H2' });
  const quiet = add(2, 'ready_for_test', { finishedAt: 80_000, startedAt: 500, reviewedSha: 'H1', approvedSha: 'H1' });
  add(3, 'ready_for_test', { finishedAt: 70_000 });
  db.insert(epicEvents).values({ epicId: approved.id, at: 89_000, type: 'lead_completed', data: { headSha: 'H2', approval: { submitted: true, url: 'https://github.com/acme/web/pull/1#pullrequestreview-1' } } }).run();
  db.insert(epicEvents).values({ epicId: quiet.id, at: 79_000, type: 'lead_completed', data: { headSha: 'H1', approval: { submitted: false } } }).run();

  const [first, second, third] = snapshot().done;
  expect(first).toMatchObject({ issue: 1, reviewedSha: 'H1', approvedSha: 'H2', leadApproval: true });
  expect(second).toMatchObject({ approvedSha: 'H1', leadApproval: false });
  for (const field of ['reviewedSha', 'approvedSha', 'leadApproval']) expect(third).not.toHaveProperty(field);
  const running = add(4, 'running', { stage: 'review', reviewedSha: 'H3' });
  db.update(epics).set({ approvedSha: 'H3' }).where(eq(epics.id, running.id)).run();
  expect(snapshot().epics.find((e) => e.issue === 4)).toMatchObject({ reviewedSha: 'H3', approvedSha: 'H3' }); // no event yet: the flag is absent
  expect(snapshot().epics.find((e) => e.issue === 4)).not.toHaveProperty('leadApproval');
});

test('a stopped epic carries the options its agent offered, redacted, and no other does', () => {
  const needsHumanOptions = [{ title: 'use ghp_abcdefghijklmnopqrstuvwxyz0123456789' }, { title: 'B', detail: 'token ghp_abcdefghijklmnopqrstuvwxyz0123456789' }];
  add(1, 'needs_human', { needsHumanKind: 'agent_needs_human', needsHumanOptions });
  add(2, 'running', { needsHumanOptions });
  const [stopped, running] = snapshot().epics;
  expect(stopped!.needsHumanOptions?.map((o) => o.title)).toHaveLength(2);
  expect(JSON.stringify(stopped!.needsHumanOptions)).not.toContain('ghp_abc');
  expect(running).not.toHaveProperty('needsHumanOptions');
});
