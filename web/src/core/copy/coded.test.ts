import { readFileSync } from 'node:fs';
import { expect, test } from 'vitest';
import { codedWords } from './coded.ts';

const golden = JSON.parse(readFileSync(new URL('../../../../apple/Tests/Fixtures/text-codes.json', import.meta.url), 'utf8')) as Record<string, { params: Record<string, string | number> }>;

test('every text code the services send has its words in both languages', () => {
  for (const [code, { params }] of Object.entries(golden)) {
    for (const locale of ['en-US', 'es-AR']) expect(codedWords(locale, '', code, params), `${code} in ${locale}`).toMatch(/^(?!.*(undefined|NaN)).+/s);
  }
});

test('a code is said in the language of the person, and what is not known keeps its words', () => {
  expect(codedWords('es', 'The folder…', 'workspace.dirty', { count: 2, branch: 'main' })).toContain('2 archivos sin confirmar');
  expect([codedWords('es', 'Old words', undefined), codedWords('es', 'New words', 'not.known'), codedWords('es', 'No params', 'workspace.dirty', {}), codedWords('es', 'Not a code', 'constructor')]).toEqual(['Old words', 'New words', 'No params', 'Not a code']);
});
