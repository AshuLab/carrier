import { expect, test } from 'vitest';
import { references, wordsFor } from './references.ts';

test('each token becomes words that name it, in one pass, longest first', () => {
  const refs = references.parse([
    { kind: 'session', token: '#Fix', sessionId: 'a' },
    { kind: 'session', token: '#Fix (the) bug', sessionId: 'b' },
    { kind: 'agent', token: '@diego', agent: 'diego', model: 'opus', effort: 'high' },
    { kind: 'agent', token: '@work', agent: 'work' },
  ]);
  expect(wordsFor('@diego read #Fix (the) bug and #Fix, then @work', refs, (id) => ({ a: 'now #Fix', b: 'B' })[id]!)).toBe(
    'the agent "diego" (model opus, effort high) read the session "B" (id b) and the session "now #Fix" (id a), then the agent "work"',
  );
  expect(wordsFor('#nothing named', [], () => '')).toBe('#nothing named');
});
