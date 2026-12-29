import { expect, test } from 'vitest';
import { preferencesStore } from '../../../../src/client/preferences/preferences.ts';
import { timeAgoWords, timeWords } from './time.ts';

const at = (month: number, day: number, hour: number, minute = 0) => new Date(2026, month, day, hour, minute).getTime();
const now = at(10, 1, 14, 32);
const chosen = preferencesStore({ getItem: () => null, setItem: () => {} }).state();

test('a time is an age, or the time of the clock the person chose with the day it was', () => {
  const ages = [now + 5000, now - 59_000, now - 5 * 60_000, at(10, 1, 11), at(9, 29, 14)];
  expect(ages.map((one) => timeWords(one, now, chosen, 'en'))).toEqual(['now', 'now', '5m', '3h', '3d']);
  expect([timeAgoWords(now, now, chosen, 'en'), timeAgoWords(ages[2]!, now, chosen, 'en')]).toEqual(['now', '5m ago']);
  const by = (clock: 'h12' | 'h24') => ({ ...chosen, 'display.timeStyle': 'clock', 'display.clock': clock }) as const;
  expect([at(10, 1, 0, 5), at(9, 31, 9), at(9, 28, 23)].map((one) => timeWords(one, now, by('h24'), 'en'))).toEqual(['00:05', 'Yesterday 09:00', 'Oct 28 23:00']);
  expect(timeAgoWords(at(10, 1, 14), now, by('h12'), 'en').replace(/\s/g, ' ')).toBe('2:00 PM');
});
