import { expect, test } from 'vitest';
import { changesPullRequest, changesSlices } from './changes-slices.ts';

test.each([
  'gh issue edit 312 --add-assignee @me',
  'gh issue close 312',
  'gh pr create',
])('%j changes slices', (command) => expect(changesSlices(command)).toBe(true));

test.each(['git push -u origin x', ])('%j does not', (command) =>
  expect(changesSlices(command)).toBe(false),
);

test.each([
  'git push -u origin x',
  'git add -A && git commit -m "x" && git -C /work/a push',
  'gh pr ready 5',
  'gh pr comment 5 --body-file x',
  'gh api repos/o/r/pulls/5/comments/9/replies -f body=done',
  "gh api graphql -f query='mutation { resolveReviewThread(input: {}) { clientMutationId } }'",
])('%j changes the pull request', (command) => expect(changesPullRequest(command)).toBe(true));

test.each(['git commit -m "push"', 'gh pr view 5', 'gh pr checks 5 --watch', 'gh api repos/o/r/pulls/5', 'git status'])('%j does not change it', (command) => expect(changesPullRequest(command)).toBe(false));
