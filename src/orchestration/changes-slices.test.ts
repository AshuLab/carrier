import { expect, test } from 'vitest';
import { changesSlices } from './changes-slices.ts';

test.each([
  'gh issue edit 312 --add-assignee @me',
  'gh issue close 312',
  'gh pr create',
])('%j changes slices', (command) => expect(changesSlices(command)).toBe(true));

test.each(['git push -u origin x', ])('%j does not', (command) =>
  expect(changesSlices(command)).toBe(false),
);
