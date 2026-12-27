import { expect, test } from 'vitest';
import { asTabs } from './table-text.ts';

test('a table goes to a spreadsheet with a tab between its cells, and none inside', () => {
  expect(asTabs([['Name', 'What'], ['a\tb', 'one\ntwo ']])).toBe('Name\tWhat\na b\tone two');
});
