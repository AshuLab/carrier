import { expect, test } from 'vitest';
import { references, wordsFor } from './references.ts';

test('each token becomes words that name it, in one pass, longest first', () => {
  const refs = references.parse([
    { kind: 'session', token: '@Fix', sessionId: 'a' },
    { kind: 'session', token: '@Fix (the) bug', sessionId: 'b' },
    { kind: 'agent', token: '@diego', agent: 'diego', model: 'opus', effort: 'high' },
    { kind: 'agent', token: '@work', agent: 'work' },
  ]);
  expect(wordsFor('@diego read @Fix (the) bug and @Fix, then @work', refs, (id) => ({ a: 'now @Fix', b: 'B' })[id]!)).toBe(
    'the agent "diego" (model opus, effort high) read the session "B" (id b) and the session "now @Fix" (id a), then the agent "work"',
  );
  expect(wordsFor('@nothing named', [], () => '')).toBe('@nothing named');
});

test('a token inside a longer word, or after a letter, is text', () => {
  const fix = [{ kind: 'session' as const, token: '@Fix', sessionId: 'a' }];
  expect(wordsFor('see @Fixture and @Fix.', fix, () => 'T')).toBe('see @Fixture and the session "T" (id a).');
  expect(wordsFor('mail me@diego.com', [{ kind: 'agent', token: '@diego', agent: 'diego' }], () => '')).toBe('mail me@diego.com');
});

test('a host becomes words that name it by name and server id', () => {
  const refs = references.parse([{ kind: 'host', token: '@Mac mini', serverId: '0b3c7a4e-5d6f-4a1b-8c9d-0e1f2a3b4c5d', name: 'Mac mini' }]);
  expect(wordsFor('build it on @Mac mini.', refs, () => '')).toBe('build it on the host "Mac mini" (id 0b3c7a4e-5d6f-4a1b-8c9d-0e1f2a3b4c5d).');
});
