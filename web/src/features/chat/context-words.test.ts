import { expect, test } from 'vitest';
import { noLimitsWords, ringWords } from './context-words.ts';

const limits = (used: number, stale = false) => ({ stale, meters: [{ kind: 'fiveHour' as const, meter: { solid: used, refilling: 0 } }] });

test('the rings say what is used, what is about to run out and that the limits are old', () => {
  expect([ringWords(undefined, undefined), ringWords(0.42, undefined), ringWords(0.95, limits(0.1, true))]).toEqual(['Context and usage limits', 'Context 42%', 'Context 95%, near the limit · 5h 10% · limits last known']);
});

test('no limits: why, and of which host', () => {
  const none = { quotas: [], loading: false, value: {} as never };
  const problem = new Error('no');
  expect([noLimitsWords({ ...none, value: undefined }, 'me'), noLimitsWords({ ...none, problem }, 'me', 'Studio'), noLimitsWords(none, 'me', 'Studio')]).toEqual([
    'Checking the limits…', 'The limits of Studio could not be read.', 'Studio has no limits to show for this account.',
  ]);
  expect(noLimitsWords({ ...none, quotas: [{ account: 'me', status: 'signed_out', windows: [] }] as never }, 'me')).toBe('me is signed out.');
});
