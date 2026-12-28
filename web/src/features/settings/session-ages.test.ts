import { expect, test } from 'vitest';
import { agesLine } from './session-ages.ts';

test('the ages are told in dates, with the year only when it is another one', () => {
  const today = new Date(2026, 11, 20);
  expect(agesLine('never', 30, today, 'en')).toBe('Sessions are never archived or deleted.');
  expect(agesLine(3, 'never', today, 'en')).toBe('A session you stop using today is archived on Dec 23 and never deleted.');
  expect(agesLine(3, 30, today, 'en')).toBe('A session you stop using today is archived on Dec 23 and deleted on Jan 19, 2027.');
});
