import { expect, test } from 'vitest';
import { formatLogLine, tailLines } from './server-logs.ts';

test('the last lines of a text, without the empty one a final newline leaves', () => {
  expect(tailLines('a\nb\nc\n', 2)).toEqual(['b', 'c']);
  expect(tailLines('a\nb\nc', 5)).toEqual(['a', 'b', 'c']);
  expect(tailLines('a\nb\n', 0)).toEqual([]);
  expect(tailLines('', 3)).toEqual([]);
});

test('a log entry reads as time, level and message, and anything else is left as it is', () => {
  const line = '[info] {"message":"[server] front door open on 127.0.0.1:47770, server abc","timestamp":"2026-12-05T18:10:29.360Z"}';
  const text = formatLogLine(line);
  expect(text).toContain('info  [server] front door open on 127.0.0.1:47770, server abc');
  expect(text).not.toContain('{');
  expect(formatLogLine('[warn] {"message":"x"}')).toBe('warn  x');
  for (const other of ['plain text', '[info] not json', '[info] {"nothing":1}', '[info] {broken']) expect(formatLogLine(other), other).toBe(other);
});
