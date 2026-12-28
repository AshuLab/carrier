import { readFileSync } from 'node:fs';
import { expect, test } from 'vitest';
import type { SessionsReplies } from '../../../../src/client/connection/protocol.ts';
import { heaviestPlaces, tokenMix, totalTokens, usageFigures, usageRecords } from './figures.ts';
import { epicLimitWatch, limitWatch } from './limits.ts';
import { checkPrice } from './price.ts';
import { accountUsage, limitsOf, meterOf, providerUsage, type Quota } from './quotas.ts';

const fixture = JSON.parse(readFileSync(new URL('../../../../apple/Tests/Fixtures/chat-usage.json', import.meta.url), 'utf8')) as SessionsReplies['usage'];
const quota = (over: Partial<Quota>) => ({ provider: 'claude', account: 'a', status: 'ok', checkedAt: 0, windows: [], ...over }) as Quota;
const window = (label: string, usedPercent: number, over: object = {}) => ({ id: label, label, usedPercent, ...over });

test('the accounts of a provider are one row: their limits together, with what the first reset gives back', () => {
  const [claude] = providerUsage([
    quota({ windows: [window('5h', 50, { resetsAt: 100 }), window('Weekly', 20), window('Opus', 90, { group: 'model_scoped' })] }),
    quota({ account: 'b', status: 'signed_out', windows: [window('5h', 100, { resetsAt: 200 })] }),
  ], 150);
  expect(claude).toMatchObject({ provider: 'claude', mark: 'failure', resetsAt: 200, meters: [{ kind: 'fiveHour', meter: { solid: 0.5, refilling: 0.25, resetsAt: 100 } }, { kind: 'weekly', meter: { solid: 0.2, refilling: 0 } }] });
  expect(claude!.accounts[0]!.limits.map(({ group, windows }) => [group, windows.length])).toEqual([[undefined, 2], ['others', 1]]);
  expect(meterOf([window('x', 140, { resetLabel: 'on Monday' })])).toEqual({ solid: 1, refilling: 0, resetsAt: undefined, resetLabel: 'on Monday' });
  const pools = limitsOf(quota({ provider: 'agy', windows: [window('Pro · 7d', 1, { group: 'Pro' }), window('Pro · 5h', 1, { group: 'Pro' }), window('Flash · 5h', 1, { group: 'Flash' })] }));
  expect(pools.map(({ group, windows }) => [group, ...windows.map(({ kind }) => kind)])).toEqual([['Pro', 'fiveHour', 'weekly'], ['Flash', 'fiveHour']]);
  expect(accountUsage(fixture.quotas, 'none')).toBeUndefined();
  expect(providerUsage(fixture.quotas, fixture.checkedAt).map(({ provider }) => provider)).toEqual(['claude', 'codex', 'agy', 'local'].filter((one) => fixture.quotas.some(({ provider }) => provider === one)));
});

test('the figures add up, and with nothing used there are none', () => {
  const figures = usageFigures(fixture, 'tokens', 30);
  expect(figures.tokens).toBe(totalTokens(fixture.summary));
  expect(figures.tokensPerTurn).toBeCloseTo(figures.tokens / fixture.summary.turns);
  expect(tokenMix(fixture).parts.reduce((all, { share }) => all + share, 0)).toBeCloseTo(1);
  const places = heaviestPlaces(fixture).map(totalTokens);
  expect(places).toEqual(places.toSorted((a, b) => b - a));
  const none = { summary: { tokens: { input: 0, cachedInput: 0, cacheWrite: 0, output: 0, reasoning: 0 }, costUsd: 0, turns: 0 }, daily: [], byModel: [], byWorkspace: [] } as never;
  expect(usageFigures(none, 'cost', 1)).toMatchObject({ cacheHit: undefined, costPerTurn: undefined, topModel: undefined, costPerDay: 0 });
  expect(usageRecords(none)).toEqual({ hourly: false, busiest: undefined, costliest: undefined, spender: undefined, streak: 0 });
});

test('the records: the longest run of days, and a place whose sources are added together', () => {
  const row = (date: string, turns: number, input: number) => ({ date, turns, costUsd: input, tokens: { input, cachedInput: 0, cacheWrite: 0, output: 0, reasoning: 0 }, providers: {} });
  const daily = [row('2026-12-03', 1, 5), row('2026-12-01', 1, 9), row('2026-12-02', 1, 1), row('2026-12-04', 0, 0), row('2026-12-05', 1, 1)];
  const byWorkspace = [{ workspace: '/a', costUsd: 3 }, { workspace: '/b', costUsd: 2 }, { workspace: '/b', costUsd: 2 }];
  expect(usageRecords({ ...fixture, daily, byWorkspace } as never)).toEqual({ hourly: false, busiest: { date: '2026-12-01', tokens: 9 }, costliest: { date: '2026-12-01', costUsd: 9 }, spender: { workspace: '/b', costUsd: 4 }, streak: 3 });
});

test('a price is saved whole or not at all', () => {
  expect(checkPrice('m', { action: 'custom', inputPerMillionUsd: ' 1.5 ', outputPerMillionUsd: '3' }, [])).toEqual({ price: { model: 'm', action: 'custom', inputPerMillionUsd: 1.5, outputPerMillionUsd: 3 } });
  expect(checkPrice('m', { action: 'custom', inputPerMillionUsd: 'x', cachedInputPerMillionUsd: '-1', cacheWritePerMillionUsd: '10001' }, [])).toEqual({ problems: { inputPerMillionUsd: 'notANumber', cachedInputPerMillionUsd: 'negative', cacheWritePerMillionUsd: 'tooHigh', outputPerMillionUsd: 'missing' } });
  expect([checkPrice('m', { action: 'alias', aliasTo: 'known' }, ['known']), checkPrice('m', { action: 'alias', aliasTo: 'other' }, ['known'])]).toEqual([{ price: { model: 'm', action: 'alias', aliasTo: 'known' } }, { problems: { aliasTo: 'notInCatalog' } }]);
});

test('a quota that runs out is told once, and not for what was there at first', () => {
  const error = (id: number) => ({ id, kind: 'error', text: '', reason: 'usage_limit' }) as never;
  const isLimited = limitWatch();
  expect([isLimited({ loaded: false, events: [] }), isLimited({ loaded: true, events: [error(1)] }), isLimited({ loaded: true, events: [error(1), error(2)] }), isLimited({ loaded: true, events: [error(1), error(2)] })]).toEqual([false, false, true, false]);
  const epics = epicLimitWatch();
  const snapshot = (...issues: number[]) => ({ epics: issues.map((issue) => ({ repo: 'a/b', issue, status: 'needs_human', needsHumanKind: 'usage_limit' })) }) as never;
  expect([epics(snapshot(1)), epics(snapshot(1, 2)), epics(snapshot(2))]).toEqual([false, true, false]);
});
