import { expect, test } from 'vitest';
import { placeOf } from './links.ts';

const page = 'http://127.0.0.1:47781';

test.each([
  [`${page}/`, 'page'],
  ['https://github.com/a/b/pull/1', 'browser'],
  ['http://localhost:3000', 'browser'],
  ['http://127.0.0.1:47782/', 'browser'],
  ['http://127.0.0.1:47781@evil.example/', 'browser'],
  ['file:///etc/passwd', 'nowhere'],
  ['javascript:alert(1)', 'nowhere'],
  ['x-apple.systempreferences:', 'nowhere'],
  ['about:blank', 'nowhere'],
  ['', 'nowhere'],
] as const)('%s opens in: %s', (address, place) => expect(placeOf(address, page)).toBe(place));
