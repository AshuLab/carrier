import { describe, expect, test } from 'vitest';
import { cutSound, spreadWords, wordsOfTokens } from './words.ts';

describe('the words of a transducer', () => {
  test('a space begins a word and punctuation belongs to the one before', () => {
    const tokens = [' ¿', 'Qu', 'é', '▁tal', ' ?', ' ', 'bien', '.'];
    expect(wordsOfTokens(tokens, [0, 0.1, 0.2, 0.5, 0.7, 0.8, 0.9, 1.2], undefined, 2)).toEqual([
      { text: '¿Qué', start: 0, end: 0.5 },
      { text: 'tal?', start: 0.5, end: 0.9 },
      { text: 'bien.', start: 0.9, end: 1.28 },
    ]);
  });

  test('a duration ends a word, never past the sound', () => {
    expect(wordsOfTokens(['hola', ' mundo'], [0.1, 0.6], [0.2, 9], 1).map((word) => word.end)).toEqual([expect.closeTo(0.3), 1]);
  });

  test('words with no times lie evenly over their piece', () => {
    expect(spreadWords(' uno dos ', 10, 2)).toEqual([
      { text: 'uno', start: 10, end: 11 },
      { text: 'dos', start: 11, end: 12 },
    ]);
    expect(spreadWords('  ', 0, 1)).toEqual([]);
  });
});

describe('long sound', () => {
  test('is cut at the quietest place near the limit, losing nothing', () => {
    const sound = new Float32Array(250).fill(0.5);
    sound.fill(0, 80, 90);
    const pieces = cutSound(sound, 100, 40, 10);
    expect(pieces[0]!.length).toBe(85);
    expect(pieces.every((piece) => piece.length <= 100)).toBe(true);
    expect(pieces.reduce((sum, piece) => sum + piece.length, 0)).toBe(250);
  });

  test('short sound is one piece', () => {
    expect(cutSound(new Float32Array(50), 100, 40, 10)).toHaveLength(1);
  });
});
