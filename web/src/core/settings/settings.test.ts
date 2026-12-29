import { expect, test, vi } from 'vitest';
import { fleetAnswer, saver } from '../../../../src/client/base/saver.ts';
import { repoExtras, roleRows, sharedAccount, type FleetConfig } from './roles.ts';

const config = {
  profiles: { bot: { kind: 'forge', agent: 'bot' }, twin: { kind: 'forge', agent: 'bot' }, me: { kind: 'gh' } },
  agents: {
    author: { profile: 'bot', provider: 'work', model: 'opus', effort: 'high' },
    reviewer: { profile: 'me', provider: 'work', model: 'opus' },
    extraReviewers: { security: { profile: 'gone', provider: 'closed', model: 'opus' } },
  },
  repos: [
    { name: 'a/plain' },
    { name: 'a/own', agents: { reviewer: { profile: 'bot' }, extraReviewers: {} } },
    { name: 'a/twin', agents: { reviewer: { profile: 'twin' } } },
    { name: 'a/extra', agents: { extraReviewers: { speed: {} } } },
  ],
} as unknown as FleetConfig;

test('a repository has the roles of everywhere with what it changes, and its own extra reviewers instead of theirs', () => {
  const rows = (repo?: string) => roleRows(config, ['work'], repo);
  expect(rows().map(({ key, problems }) => [key, problems])).toEqual([['author', []], ['reviewer', []], ['security', ['identityMissing', 'accountMissing']]]);
  expect(rows('a/plain')).toEqual(rows());
  expect(rows('a/own').map(({ key }) => key)).toEqual(['author', 'reviewer']);
  expect(rows('a/own')[1]).toMatchObject({ value: { profile: 'bot', provider: 'work', model: 'opus' }, own: { profile: 'bot' } });
  expect(rows('a/extra').at(-1)).toMatchObject({ key: 'speed', extra: true, problems: ['noIdentity', 'noAccount', 'noModel'] });
  expect(['a/plain', 'a/own', 'a/extra'].map((repo) => repoExtras(config, repo))).toEqual(['everywhere', 'none', 'own']);
  expect(['a/plain', 'a/own', 'a/twin'].map((repo) => sharedAccount(config, rows(repo)))).toEqual([undefined, { author: 'bot', reviewer: 'bot' }, { author: 'bot', reviewer: 'twin' }]);
});

test('what Fleet did with a change is one shape, whichever the host said it in', () => {
  const reason = { error: 'busy', params: {} };
  expect(fleetAnswer({ engine: 'refused', reason })).toEqual({ engine: 'refused', reason });
  expect(fleetAnswer({ engine: 'refused', engineReason: reason })).toEqual({ engine: 'refused', reason });
  expect(fleetAnswer({ engine: 'applied' })).toEqual({ engine: 'applied' });
  expect(fleetAnswer({ settings: {} })).toBeUndefined();
});

test('a change is asked once while it is on its way, and its problem stays with its row until it is tried again', async () => {
  const saved = vi.fn();
  const changes = saver(saved);
  const refused = new Error('no');
  let refuse!: (error: Error) => void;
  const first = changes.save('a', () => new Promise<never>((_, reject) => (refuse = reject)));
  const again = vi.fn(async () => 1);
  expect(await changes.save('a', again)).toBeUndefined();
  expect(again).not.toHaveBeenCalled();
  expect(await changes.save('b', async () => 2)).toBe(2);
  refuse(refused);
  expect(await first).toBeUndefined();
  expect(changes.state()).toMatchObject({ saving: [], problems: { a: refused } });
  expect(await changes.save('a', again)).toBe(1);
  expect(changes.state().problems).toEqual({});
  expect(saved).toHaveBeenCalledTimes(3);
});
