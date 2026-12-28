import { expect, test } from 'vitest';
import { levelMeter, SILENT } from '../audio/levels.ts';
import { haloMotion } from './halo.ts';

const tone = (hertz: number, loud: number) => Float32Array.from({ length: 1600 }, (_, at) => loud * Math.sin((2 * Math.PI * hertz * at) / 16_000));

test('a voice is told from silence, and its vowels from its consonants', () => {
  const read = (sound: Float32Array) => levelMeter(16_000)(sound);
  expect(read(new Float32Array(1600))).toEqual(SILENT);
  expect(read(tone(800, 0.3)).overall).toBe(1);
  expect(read(tone(800, 0.02)).mid).toBeGreaterThan(read(tone(100, 0.02)).mid);
  expect(read(tone(6000, 0.005)).high).toBeGreaterThan(read(tone(800, 0.005)).high);
});

test('the line goes round slowly in silence, and thick and fast with a voice', () => {
  const after = (level: number, moves = true) => {
    const frame = haloMotion();
    let now = 0;
    for (; now < 1000; now += 33) frame({ overall: level, mid: 0, high: 0 }, now, moves);
    return frame({ overall: level, mid: 0, high: 0 }, now, moves);
  };
  expect(after(0).turn).toBeCloseTo(6, 0);
  expect(after(1).turn).toBeGreaterThan(120);
  expect(after(1).line).toBeGreaterThan(after(0).line + 1);
  expect(after(1, false)).toMatchObject({ turn: 200, line: expect.closeTo(1.3, 1) });
});
