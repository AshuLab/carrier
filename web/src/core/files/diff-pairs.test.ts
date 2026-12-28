import { expect, test } from 'vitest';
import { diffPairs, type DiffLine } from './diff-pairs.ts';

test('side by side, each block pairs what went with what came, and what did not change is at both sides', () => {
  const rows = ['@1', ' a', '-b', '-c', '+B', ' d', '+e', '-f'].map((line) => ({ sign: line[0], text: line.slice(1) }) as DiffLine);
  expect(diffPairs(rows).map(({ left, right }) => [left?.text, right?.text])).toEqual([['1', '1'], ['a', 'a'], ['b', 'B'], ['c', undefined], ['d', 'd'], ['f', 'e']]);
});
