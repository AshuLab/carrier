import { expect, test } from 'vitest';
import { colorIndexOf, initialsOf } from './tile.ts';

test('a project has the letters and the color the other apps give it', () => {
  expect(['carrier', 'ashu-lab', 'my_cool project', 'fury_invest-returns-cross', 'x', 'dev/carrier', ''].map(initialsOf)).toEqual(['CA', 'AL', 'MCP', 'FIR', 'X', 'CA', '?']);
  // FNV-1a of 64 bits: "a" is af63dc4c8601ec8c
  expect(colorIndexOf('/w/A/', 24)).toBe(Number(0xaf63dc4c8601ec8cn % 24n));
  expect(colorIndexOf('/one/carrier', 24)).toBe(colorIndexOf('/other/Carrier', 24));
});
