import { expect, it } from 'vitest';
import { marked } from './marked.ts';

it('marks what was looked for, whatever its accents and capitals', () => {
  expect(marked('Tamaño del tamano', 'TAMANO')).toEqual([{ text: 'Tamaño', isFound: true }, { text: ' del ', isFound: false }, { text: 'tamano', isFound: true }]);
  expect(marked('Theme', '')).toEqual([{ text: 'Theme', isFound: false }]);
  expect(marked('Theme', 'x')).toEqual([{ text: 'Theme', isFound: false }]);
});
