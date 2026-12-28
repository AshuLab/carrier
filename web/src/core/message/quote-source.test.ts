import { expect, test } from 'vitest';
import { findQuote } from './quote-source.ts';

const found = (quote: string, text: string) => {
  const at = findQuote(quote, text);
  return at && text.slice(at.start, at.end);
};

test('a quote is found whatever is drawn around its words', () => {
  expect(found('one\ntwo', 'First: • one\t• two. Then')).toBe('one\t• two');
  expect(found('The start of a…', 'x. The start of a message')).toBe('The start of a');
  expect(found('año 2026', 'del año  2026')).toBe('año  2026');
});

test('a short one is a whole word, a longer one can begin inside one', () => {
  expect(found('use', 'because we use it')).toBe('use');
  expect(findQuote('use', 'because we use it')?.start).toBe(11);
  expect(found('ause we use it now', 'because we use it now')).toBe('ause we use it now');
  expect(findQuote('nothing', 'because')).toBeUndefined();
  expect(findQuote('…', 'because')).toBeUndefined();
});

test('a long one that is not there word by word is found by its ends', () => {
  const [head, tail] = ['The first part of what was selected in that message, whole', 'and the last one that comes after a word the page draws'];
  expect(found(`${head} ${tail}`, `x ${head} copy ${tail} y`)).toBe(`${head} copy ${tail}`);
});
