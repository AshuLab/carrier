import { expect, test } from 'vitest';
import { codeSpans } from './code-spans.ts';

test('only what is between two backticks of a line is code', () => {
  expect(codeSpans('run `pnpm test` now')).toEqual([{ code: false, text: 'run ' }, { code: true, text: 'pnpm test' }, { code: false, text: ' now' }]);
  expect(codeSpans('a ` alone and *stars*')).toEqual([{ code: false, text: 'a ` alone and *stars*' }]);
  expect(codeSpans('one `\n` two')).toEqual([{ code: false, text: 'one `\n` two' }]);
});
