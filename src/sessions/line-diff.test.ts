import { expect, test } from 'vitest';
import { lineDiff } from './line-diff.ts';

const numbered = (from: number, to: number) => Array.from({ length: to - from + 1 }, (_, i) => `l${from + i}`);

test('two changes far apart are two hunks, each with its context and the lines it starts at', () => {
  const before = numbered(1, 30);
  const after = [...before];
  after.splice(1, 1, 'two', 'two and a half');
  after.splice(after.indexOf('l25'), 1);
  expect(lineDiff(`${before.join('\n')}\n`, `${after.join('\n')}\n`)).toEqual([
    '@@ -1,5 +1,6 @@', ' l1', '-l2', '+two', '+two and a half', ' l3', ' l4', ' l5',
    '@@ -22,7 +23,6 @@', ' l22', ' l23', ' l24', '-l25', ' l26', ' l27', ' l28',
  ]);
});

test('a new file is all added, an emptied one all removed, and the same text says nothing', () => {
  expect(lineDiff(undefined, 'x\ny\n')).toEqual(['+x', '+y']);
  expect(lineDiff('x\ny\n', '')).toEqual(['@@ -1,2 +0,0 @@', '-x', '-y']);
  expect(lineDiff('', 'x\n')).toEqual(['@@ -0,0 +1,1 @@', '+x']);
  expect(lineDiff('x\n', 'x\n')).toEqual([]);
});
