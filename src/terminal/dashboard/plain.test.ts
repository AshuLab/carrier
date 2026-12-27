import { expect, test } from 'vitest';
import { renderPanel } from './plain.ts';
import type { PanelEpic, PanelSnapshot } from '../../status/types.ts';

const now = 1_000_000_000;
const epic = (over: Partial<PanelEpic> = {}): PanelEpic => ({
  repo: 'acme/web',
  issue: 12,
  status: 'running',
  stage: 'ship',
  round: null,
  maxReviews: 5,
  blockers: 0,
  stageSince: now - 185_000,
  lastActivityAt: now - 12_000,
  issueUrl: 'https://github.com/acme/web/issues/12',
  prUrl: null,
  lastError: null,
  needsHumanReason: null,
  slices: null,
  executionId: null,
  ...over,
});
const snapshot = (over: Partial<PanelSnapshot> = {}): PanelSnapshot => ({ now, slots: { busy: 0, total: 3 }, queue: [], epics: [], startedAt: 0, repos: 1, nextCheckAt: null, problem: null, paused: false, done: [], ...over });

test('an epic that resumes by itself says when, and one past its time says at the next check', () => {
  const lines = (resumeAt: number) => renderPanel(snapshot({ epics: [epic({ status: 'needs_human', needsHumanReason: 'ran out', resumeAt })] })).join('\n');
  expect(lines(now + 90 * 60_000)).toContain('reason: ran out\n  resumes: in 1h 30m');
  expect(lines(now - 1_000)).toContain('resumes: at the next check');
  expect(renderPanel(snapshot({ epics: [epic({ status: 'needs_human' })] })).join('\n')).not.toContain('resumes');
});

test('a running epic waiting to retry says in how long, and at the next check once the time has passed', () => {
  const lines = (retryAt?: number) => renderPanel(snapshot({ epics: [epic({ ...(retryAt !== undefined && { retryAt }) })] })).join('\n');
  expect(lines(now + 150_000)).toContain('retries: in 2m 30s');
  expect(lines(now - 1_000)).toContain('retries: at the next check');
  expect(lines()).not.toContain('retries:');
});

test('slices show next to the round when GitHub reports some, and nothing when it sends none or the epic has no sub-issues', () => {
  const line = (slices: PanelEpic['slices']) => renderPanel(snapshot({ epics: [epic({ round: 2, slices })] }))[1];
  expect(line({ done: 3, total: 5 })).toContain('review 2/5  slices 3/5  blockers 0');
  expect(line(null)).not.toContain('slices');
  expect(line({ done: 0, total: 0 })).not.toContain('slices');
});

test('an epic with no stage yet is starting, whatever accounts it has', () => {
  const starting = renderPanel(snapshot({ epics: [epic({ stage: null, options: { names: ['claude', 'codex'], author: 'claude', reviewer: 'codex' } })] }))[1];
  expect(starting).toContain('acme/web#12  starting  ');
  expect(starting).not.toContain('choice');
});

test('queued epics in order next to the busy slots', () => {
  const lines = renderPanel(
    snapshot({
      slots: { busy: 1, total: 3 },
      queue: [
        { repo: 'acme/api', issue: 7 },
        { repo: 'acme/web', issue: 30 },
      ],
      epics: [epic()],
    }),
  );
  expect(lines.join('\n')).toMatchInlineSnapshot(`
    "carrier  slots 1/3  queue 2: acme/api#7, acme/web#30
    acme/web#12  ship  blockers 0  in stage 3m 05s  activity 12s ago
      issue https://github.com/acme/web/issues/12"
  `);
});

test.each(['triage', 'refine'] as const)('an issue in %s is a line with that stage, not ship', (preparing) => {
  const line = renderPanel(snapshot({ epics: [epic({ stage: 'ship', preparing, round: null })] }))[1];
  expect(line).toContain(`acme/web#12  ${preparing}  blockers`);
  expect(line).not.toContain('ship');
});

test('an epic in the stage lead is a line with the stage lead, not review', () => {
  const line = renderPanel(snapshot({ epics: [epic({ stage: 'review', lead: true, round: 2 })] }))[1];
  expect(line).toContain('acme/web#12  lead  review 2/5');
  expect(line).not.toContain('  review  ');
});

test('epic in review with blockers, round, PR link and no output yet', () => {
  const lines = renderPanel(
    snapshot({
      slots: { busy: 1, total: 1 },
      epics: [epic({ stage: 'review', round: 2, blockers: 3, prUrl: 'https://github.com/acme/web/pull/40', lastActivityAt: null, stageSince: now - 7_380_000 })],
    }),
  );
  expect(lines.join('\n')).toMatchInlineSnapshot(`
    "carrier  slots 1/1  queue 0
    acme/web#12  review  review 2/5  blockers 3  in stage 2h 03m  no activity
      issue https://github.com/acme/web/issues/12  PR https://github.com/acme/web/pull/40"
  `);
});

test('epic with a last error', () => {
  const lines = renderPanel(snapshot({ epics: [epic({ lastError: 'the agent process ended with an error' })] }));
  expect(lines.join('\n')).toMatchInlineSnapshot(`
    "carrier  slots 0/3  queue 0
    acme/web#12  ship  blockers 0  in stage 3m 05s  activity 12s ago
      issue https://github.com/acme/web/issues/12
      error: the agent process ended with an error"
  `);
});

const fin = (issue: number, over: Partial<NonNullable<PanelSnapshot['finished']>[number]> = {}): NonNullable<PanelSnapshot['finished']>[number] => ({
  repo: 'acme/web', issue, title: `Epic ${issue}`, labels: [], prNumber: 100 + issue, finishedAt: now - 3_600_000 * issue, status: 'merged', cancelReason: null, executionId: null, ...over,
});

test('finished epics are listed after the live ones: merged, then cancelled with the reason, ten each and a count of the rest', () => {
  const lines = renderPanel(snapshot({ finished: [...Array.from({ length: 11 }, (_, i) => fin(i + 1)), fin(20, { status: 'cancelled', prNumber: null, cancelReason: 'final PR closed' })] }));
  expect(lines[1]).toBe('done  acme/web#1  PR #101  1h 00m ago  Epic 1');
  expect(lines).toContain('done  acme/web#10  PR #110  10h 00m ago  Epic 10');
  expect(lines.some((l) => l.includes('#11 '))).toBe(false);
  expect(lines[11]).toBe('done  +1 more');
  expect(lines[12]).toBe('cancelled  acme/web#20  20h 00m ago  Epic 20  reason: final PR closed');
  expect(lines).toHaveLength(13);
});

test('an epic with several reviewers says how many gave a verdict out of how many, and why each other gave none; one with a single reviewer shows nothing new', () => {
  const reviewers = { given: 1, of: 3, none: [{ slot: 'seguridad-api' as const, why: 'cannot verify\x1b[2J the migration' }, { slot: 'usabilidad' as const, why: 'ran out of usage' }] };
  const lines = renderPanel(snapshot({ epics: [epic({ stage: 'fix', round: 1, reviewers })] }));
  expect(lines.slice(1)).toEqual([
    expect.stringContaining('acme/web#12  fix  review 1/5'),
    '  issue https://github.com/acme/web/issues/12',
    '  reviewers: 1 of 3 gave a verdict',
    '    seguridad-api: cannot verify [2J the migration',
    '    usabilidad: ran out of usage',
  ]);
  expect(renderPanel(snapshot({ epics: [epic({ stage: 'fix', round: 1 })] })).join('\n')).not.toContain('reviewers');
});

test('a stop waiting for the agents is said, and absent otherwise', () => {
  expect(renderPanel(snapshot({ stopping: true }))[0]).toContain('stopping when the agents finish');
  expect(renderPanel(snapshot())[0]).not.toContain('stopping');
});
