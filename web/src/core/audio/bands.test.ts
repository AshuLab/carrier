import { expect, test } from 'vitest';
import { BANDS, voiceBands } from './bands.ts';

const spectrum = (loudAt?: number, level = -10) => new Float32Array(1024).fill(-100).map((quiet, bin) => (bin === loudAt ? level : quiet));

test('the band of what sounds is full and the others are not, and silence shows none', () => {
  const read = voiceBands(48_000);
  const bands = read(spectrum(10), 0); // some 230 Hz
  expect(bands).toHaveLength(BANDS);
  expect(bands.indexOf(1)).toBe(1);
  expect(bands.filter((level) => level > 0)).toHaveLength(1);
  expect(voiceBands(48_000)(spectrum(), 0).every((level) => level === 0)).toBe(true);
});

test('a room with little noise stays low, and what was loud is forgotten with time', () => {
  expect(Math.max(...voiceBands(48_000)(spectrum(10, -50), 0))).toBeLessThan(0.4);
  const read = voiceBands(48_000);
  read(spectrum(10, 0), 0);
  const [soon, later] = [read(spectrum(10, -20), 100), read(spectrum(10, -20), 8000)];
  expect(later[1]!).toBeGreaterThan(soon[1]!);
});
