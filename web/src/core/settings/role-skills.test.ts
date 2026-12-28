import { expect, test } from 'vitest';
import { signersOf } from './identities.ts';
import { roleSkills, skillAnswer, skillNameProblem } from './role-skills.ts';
import { keyFor, type FleetConfig } from './roles.ts';

const config = {
  profiles: { me: { kind: 'gh' }, bot: { kind: 'forge', agent: 'ci' }, again: { kind: 'forge', agent: 'ci' } },
  skills: { ship: 'ship', fix: 'mine:fix', review: { review: 'code-review', publish: 'code-post' }, lead: { publish: null } },
  agents: {
    author: { profile: 'me', skills: { ship: 'ship' } },
    reviewer: { profile: 'bot' },
    leadReviewer: { profile: 'again' },
    extraReviewers: { fast: { name: 'Fast', profile: 'me', skills: { review: { review: 'quick' } } } },
  },
  repos: [{ name: 'a/b', agents: { author: { profile: 'again' } } }],
} as unknown as FleetConfig;

test('each stage says its skill and who set it: the role, everywhere or Solve', () => {
  expect(roleSkills(config, 'author', false)).toEqual([{ stage: 'ship', name: 'ship', origin: 'role' }, { stage: 'fix', name: 'mine:fix', origin: 'global' }]);
  expect(roleSkills(config, 'reviewer', false).map(({ origin }) => origin)).toEqual(['solve', 'solve']);
  expect(roleSkills(config, 'leadReviewer', false)[1]).toEqual({ stage: 'publish', name: null, origin: 'global' });
  expect(roleSkills(config, 'fast', true)[0]).toEqual({ stage: 'review', name: 'quick', origin: 'role' });
});

test('a skill is found with or without its plugin, and one that is off is not missing', () => {
  const list = { skills: [{ name: 'solve:ship', on: true }, { name: 'fix', on: false }], approximate: false };
  const answer = (name: string, more = {}) => skillAnswer({ ...list, ...more }, { name, origin: 'role' });
  expect([answer('ship'), answer('solve:ship'), answer('fix'), answer('gone'), answer('gone', { approximate: true })]).toEqual(['found', 'found', 'off', 'missing', 'approximate']);
  expect(['ship', '-a', 'a b', 'a'.repeat(65), 'Fix'].map((name) => skillNameProblem(name, ['fix']))).toEqual([undefined, 'badStart', 'badCharacters', 'tooLong', 'taken']);
});

test('an identity is of every role that signs with it, through any profile', () => {
  expect(signersOf(config, 'bot:ci').map(({ path }) => path)).toEqual(['roles/reviewer', 'roles/leadReviewer', 'watching/a%2Fb/author']);
  expect(signersOf(config, 'gh').map(({ role }) => role)).toEqual(['author', { name: 'Fast' }]);
});

test('a reviewer gets a key from its name that nobody has', () => {
  expect([keyFor('Revisión Rápida', []), keyFor('Fast', ['fast', 'fast-2']), keyFor('!!', [])]).toEqual(['revision-rapida', 'fast-3', 'reviewer']);
});
