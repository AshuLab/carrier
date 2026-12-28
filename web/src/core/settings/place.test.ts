import { expect, test } from 'vitest';
import { settingsAt, settingsPath } from './place.ts';

const pages = ['server', 'watching'] as const;
const at = (path?: string) => settingsAt(path, [...pages]);

test('a place in Settings is one text and is read back, whatever it names', () => {
  expect(at(settingsPath('watching', 'AshuLab/carrier', 'author'))).toEqual({ page: 'watching', inside: ['AshuLab/carrier', 'author'] });
  expect(settingsPath('watching', 'AshuLab/carrier')).toBe('watching/AshuLab%2Fcarrier');
});

test('a page there is not here opens the first, and a text nobody wrote opens its page', () => {
  expect([at(), at('gone/x'), at('watching/%')]).toEqual([{ page: 'server', inside: [] }, { page: 'server', inside: [] }, { page: 'watching', inside: [] }]);
});
