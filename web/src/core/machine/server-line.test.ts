import { expect, it } from 'vitest';
import { uptimeWords, versionWords } from './server-line.ts';

const chosen = { 'display.timeStyle': 'relative', 'display.clock': 'h24' } as const;

it('says how long the server runs in its two biggest units', () => {
  const start = new Date(2026, 11, 26, 9, 5).getTime();
  expect(uptimeWords(start, start + 20_000, chosen, 'en')).toBe('Running for less than a minute, since 09:05');
  expect(uptimeWords(start, start + (2 * 1440 + 3 * 60 + 4) * 60_000, chosen, 'en')).toBe('Running for 2d 3h, since Dec 26 09:05');
});

it('says when the server is of another version than the app', () => {
  expect(versionWords('0.45.0', '0.45', 'en')).toBe('Version 0.45.0');
  expect(versionWords('0.9.0', '0.45.0', 'en')).toContain('older');
  expect(versionWords('1.0.0', '0.45.0', 'en')).toContain('newer');
  expect(versionWords('0.45.0-dev', '0.45.0', 'en')).toBe('Version 0.45.0-dev');
});
