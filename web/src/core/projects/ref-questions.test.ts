import { expect, test } from 'vitest';
import type { CheckedRef } from './project-refs.ts';
import { refQuestion, refsQuestion } from './ref-questions.ts';

const ref = (over: Partial<CheckedRef>): CheckedRef => ({
  id: 'b:one', where: 'branch', category: 'other', feature: null, path: null, branch: 'one', sha: 'abc', origin: null, isDefault: false, session: null, sessionBranch: false, open: false, locked: false, at: 1,
  verdict: 'pushed', dirty: 0, hidden: false, onlyHere: 0, env: [], unread: false, pullRequest: null, ...over,
});
const removals = (question = refQuestion(ref({}), 'main', 'en')) => question.answers.map((answer) => answer?.removals);

test('a worktree goes with its branch only when the person says so', () => {
  const tree = ref({ id: 'w:one', where: 'worktree', path: '/one', dirty: 2, env: ['.env'] });
  expect(removals(refQuestion(tree, 'main', 'en'))).toEqual([[{ id: 'w:one', sha: 'abc', dirty: 2 }], [{ id: 'w:one', sha: 'abc', dirty: 2, branch: true }]]);
  expect(refQuestion(tree, 'main', 'en').message).toContain('.env');
  expect(removals(refQuestion({ ...tree, branch: null }, 'main', 'en'))[1]).toBeUndefined();
});

test('a branch that is on GitHub stays there unless the person says so', () => {
  expect(removals(refQuestion(ref({ origin: 'def' }), 'main', 'en'))).toEqual([[{ id: 'b:one', sha: 'abc' }], [{ id: 'b:one', sha: 'abc', origin: 'def' }]]);
  expect(removals(refQuestion(ref({ onlyHere: 3 }), 'main', 'en'))).toEqual([[{ id: 'b:one', sha: 'abc' }]]);
});

test('of several, the ones with nothing to lose can go alone', () => {
  const [sound, lost] = [ref({}), ref({ id: 'b:two', branch: 'two', onlyHere: 1 })];
  expect(removals(refsQuestion([sound, lost, ref({ id: 'b:open', open: true })], '1 GB', 'main', 'en'))).toEqual([[{ id: 'b:one', sha: 'abc' }], [{ id: 'b:one', sha: 'abc' }, { id: 'b:two', sha: 'abc' }]]);
  expect(removals(refsQuestion([sound], '', 'main', 'en'))).toHaveLength(1);
  expect(refsQuestion([ref({ unread: true })], '', 'main', 'en')).toBeUndefined();
});
