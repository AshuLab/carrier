import { expect, test } from 'vitest';
import { parseCallerResult, parseTriageResult, type Expected } from './caller-result.ts';

const expected: Expected = { executionId: 'e1', repo: 'AshuLab/carrier', epic: 3, stage: 'review' };
const sha = 'a'.repeat(40);
const completed = {
  ...expected,
  outcome: 'completed',
  summary: 'done',
  pr: { number: 7, headSha: sha },
  verification: { ci: 'passed', evidence: 'pnpm test green' },
};
const changes = { ...expected, outcome: 'changes_requested', summary: 's', pr: completed.pr, blockers: [{ title: 'bug' }] };
const human = { ...expected, outcome: 'needs_human', summary: 's', reason: 'stuck' };
const parse = (value: unknown, exp = expected) => parseCallerResult(JSON.stringify(value), exp);

test.each([completed, changes, human, { ...completed, verification: { ci: 'absent', evidence: 'no CI' } }])(
  'accepts a valid result',
  (value) => {
    expect(parse(value)).toEqual({ ok: true, result: value });
  },
);

test('missing file, empty, truncated and non-JSON are invalid', () => {
  for (const raw of [null, '', '   ', '{"outcome":"compl', 'not json']) {
    expect(parseCallerResult(raw, expected)).toMatchObject({ ok: false, kind: 'invalid' });
  }
});

test.each([
  ['array', []],
  ['empty object', {}],
  ['unknown outcome', { ...human, outcome: 'done' }],
  ['wrong type', { ...completed, epic: '3' }],
  ['short sha', { ...completed, pr: { number: 7, headSha: 'abc123' } }],
  ['epic 0', { ...completed, epic: 0 }],
  ['repo with extra slash', { ...completed, repo: 'AshuLab/carrier/x' }],
  ['repo with newline', { ...completed, repo: 'AshuLab/carrier\n' }],
  ['empty blockers', { ...changes, blockers: [] }],
  ['changes_requested outside review', { ...changes, stage: 'fix' }],
  ['failed CI', { ...completed, verification: { ci: 'failed', evidence: 'red' } }],
  ['completed without verification', { ...completed, verification: undefined }],
])('rejects %s', (_name, value) => {
  expect(parse(value, { ...expected, stage: 'fix' })).toMatchObject({ ok: false, kind: expect.stringMatching(/invalid|mismatch/) });
  expect(parse(value)).toMatchObject({ ok: false, kind: 'invalid' });
});

test.each([
  ['executionId', { ...completed, executionId: 'other' }],
  ['repo', { ...completed, repo: 'AshuLab/other' }],
  ['epic', { ...completed, epic: 4 }],
  ['stage', { ...completed, stage: 'ship' }],
])('a well-formed result with another %s is a mismatch, not invalid', (_name, value) => {
  expect(parse(value)).toMatchObject({ ok: false, kind: 'mismatch' });
});

// --- stable blocker ids and `resolved` (both optional) ---
const withIds = { ...changes, blockers: [{ id: 'token-expiry', title: 'Token expiry' }, { title: 'No id here' }], resolved: ['old-one'] };

test.each([withIds, { ...changes, resolved: [] }, { ...completed, resolved: ['old-one'] }])('accepts ids and resolved, and keeps them', (value) => {
  expect(parse(value)).toEqual({ ok: true, result: value });
});

test('a result without ids or resolved still validates (old results)', () => {
  expect(parse(changes)).toMatchObject({ ok: true });
  expect(parse(completed)).toMatchObject({ ok: true });
});

test.each([
  ['a very long id', { ...changes, blockers: [{ id: 'a'.repeat(65), title: 'x' }] }],
  ['resolved that is not a list', { ...changes, resolved: 'a' }],
  ['duplicate blocker ids in a round', { ...changes, blockers: [{ id: 'a', title: 'x' }, { id: 'a', title: 'y' }] }],
  ['a resolved id that is still a blocker', { ...changes, blockers: [{ id: 'a', title: 'x' }], resolved: ['a'] }],
  ['an oversize blocker list', { ...changes, blockers: Array.from({ length: 51 }, (_, i) => ({ id: `b${i}`, title: 'x' })) }],
])('rejects %s', (_name, value) => {
  expect(parse(value)).toMatchObject({ ok: false, kind: 'invalid' });
});

// --- observations (completed only, optional) ---
const obs = { ...completed, observations: [{ id: 'naming', title: 'Rename x', url: 'https://github.com/AshuLab/carrier/pull/7#discussion_r1' }, { title: 'No id, no url' }] };

test.each([obs, { ...completed, observations: [] }])('accepts a completed result with observations, or an empty list, and keeps them', (value) => {
  expect(parse(value)).toEqual({ ok: true, result: value });
});

test.each([
  ['a duplicate observation id', { ...completed, observations: [{ id: 'a', title: 'x' }, { id: 'a', title: 'y' }] }],
  ['an oversize observation list', { ...completed, observations: Array.from({ length: 51 }, (_, i) => ({ id: `o${i}`, title: 'x' })) }],
  ['an observation without a title', { ...completed, observations: [{ id: 'a' }] }],
  ['a bad observation url', { ...completed, observations: [{ title: 'x', url: 'not a url' }] }],
])('rejects %s', (_name, value) => {
  expect(parse(value)).toMatchObject({ ok: false, kind: 'invalid' });
});

// --- the lead reviewer's result ---

const lead: Expected = { ...expected, stage: 'lead' };
const leadCompleted = { ...completed, stage: 'lead' };
const leadChanges = { ...changes, stage: 'lead' };
const leadHuman = { ...human, stage: 'lead' };

test.each([leadCompleted, leadChanges, leadHuman])('the lead is a stage of the contract: its completed, changes_requested and needs_human results validate', (value) => {
  expect(parse(value, lead)).toEqual({ ok: true, result: value });
});

test.each([
  [{ submitted: true }],
  [{ submitted: true, url: 'https://github.com/AshuLab/carrier/pull/7#pullrequestreview-9' }],
  [{ submitted: false }],
])('a completed lead result may carry an approval, and keeps it', (approval) => {
  expect(parse({ ...leadCompleted, approval }, lead)).toEqual({ ok: true, result: { ...leadCompleted, approval } });
});

test.each([
  ['without submitted', { url: 'https://github.com/a/b' }],
  ['a url that is not one', { submitted: true, url: 'later' }],
  ['an unknown key', { submitted: true, by: 'me' }],
])('an approval %s is invalid', (_name, approval) => {
  expect(parse({ ...leadCompleted, approval }, lead)).toMatchObject({ ok: false, kind: 'invalid' });
});

test.each<[string, object, Expected]>([
  ['a completed review', { ...completed, approval: { submitted: true } }, expected],
  ['a completed ship', { ...completed, stage: 'ship', approval: { submitted: true } }, { ...expected, stage: 'ship' }],
  ['a completed fix', { ...completed, stage: 'fix', approval: { submitted: true } }, { ...expected, stage: 'fix' }],
  ['a lead that asks for changes', { ...leadChanges, approval: { submitted: false } }, lead],
])('an approval is accepted only on a completed lead result: %s with one is invalid', (_name, value, exp) => {
  expect(parse(value, exp)).toMatchObject({ ok: false, kind: 'invalid' });
});

test('a review result is not a lead result and the other way round: the stage is checked against the execution', () => {
  expect(parse(leadCompleted)).toMatchObject({ ok: false, kind: 'mismatch' });
  expect(parse(completed, lead)).toMatchObject({ ok: false, kind: 'mismatch' });
});

test('a lead that completes may list observations, as a reviewer does', () => {
  expect(parse({ ...leadCompleted, observations: [{ title: 'rename it' }] }, lead)).toMatchObject({ ok: true });
});

const options = [{ title: 'A' }, { title: 'B', detail: 'the other' }];
const triaged = { executionId: 'e1', repo: 'AshuLab/carrier', epic: 3, stage: 'triage' as const, summary: 's' };

test.each([human, { ...triaged, outcome: 'needs_human', reason: 'r' }, { ...triaged, outcome: 'completed' }])('keeps the options offered with %o', (value) => {
  const parser = value.stage === 'triage' ? parseTriageResult : parseCallerResult;
  expect(parser(JSON.stringify({ ...value, options }), value as Expected)).toMatchObject({ ok: true, result: { options } });
});

test.each([
  ['one option', options.slice(0, 1)],
  ['five options', Array(5).fill(options[0])],
  ['not a list', 'A or B'],
  ['an option with no title', [{ detail: 'x' }, options[0]]],
  ['a title too long', [{ title: 'x'.repeat(201) }, options[0]]],
  ['a detail too long', [{ title: 'x', detail: 'y'.repeat(1001) }, options[0]]],
  ['null', null],
])('drops %s and keeps the result', (_name, given) => {
  const parsed = parse({ ...human, options: given });
  expect(parsed).toMatchObject({ ok: true, result: { reason: 'stuck' } });
  expect(parsed.ok && parsed.result.outcome === 'needs_human' && parsed.result.options).toBeUndefined();
});
