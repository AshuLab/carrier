import { expect, test } from 'vitest';
import { decideRound, type NoVerdict, type Verdict } from './round.ts';

const base = { executionId: 'e', repo: 'AshuLab/a', epic: 1 };
const pr = { number: 50, headSha: 'a'.repeat(40) };
const done = (slot: Verdict['slot'], observations: { title: string }[] = [], evidence: string = slot): Verdict => ({ slot, result: { ...base, stage: 'review', outcome: 'completed', summary: 's', pr, verification: { ci: 'passed', evidence }, observations } });
const asks = (slot: Verdict['slot']): Verdict => ({ slot, result: { ...base, stage: 'review', outcome: 'changes_requested', summary: 's', pr, blockers: [{ title: 'fix it' }] } });

const none = (slot: Verdict['slot'], kind: NoVerdict['kind'] = 'agent_needs_human'): NoVerdict => ({ slot, kind, why: `${slot} gave none` });

test('a slot with no verdict is absent: one verdict out of two decides the round', () => {
  expect(decideRound(['reviewer', 'seguridad-api'], [done('reviewer', [{ title: 'a' }])], [none('seguridad-api')])).toEqual({ kind: 'completed', observations: [{ title: 'a', slot: 'reviewer' }], verification: { ci: 'passed', evidence: 'reviewer' } });
  expect(decideRound(['reviewer', 'seguridad-api'], [asks('seguridad-api')], [none('reviewer')])).toEqual({ kind: 'changes_requested' });
});

test('a round waits while a slot has neither a verdict nor a reason for none', () => {
  expect(decideRound(['reviewer', 'seguridad-api', 'usabilidad'], [done('reviewer')], [none('seguridad-api')])).toEqual({ kind: 'waiting' });
});

test('with no verdict at all the round failed, each slot with its reason', () => {
  const decision = decideRound(['reviewer', 'seguridad-api'], [], [none('seguridad-api', 'skill_missing'), none('reviewer')]);
  expect(decision).toEqual({ kind: 'failed', none: [none('reviewer'), none('seguridad-api', 'skill_missing')] });
});

test('a slot with blockers still open that gave no verdict does not let completed verdicts close the round: it fails naming that slot', () => {
  const decision = decideRound(['reviewer', 'seguridad-api'], [done('reviewer')], [none('seguridad-api')], ['seguridad-api']);
  expect(decision).toEqual({ kind: 'open_blockers', none: [none('seguridad-api')] });
});

test('another slot that asks for changes lets the round go on to the fix, which answers the open blockers too', () => {
  expect(decideRound(['reviewer', 'seguridad-api'], [asks('reviewer')], [none('seguridad-api')], ['seguridad-api'])).toEqual({ kind: 'changes_requested' });
});
