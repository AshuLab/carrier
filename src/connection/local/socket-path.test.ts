import { expect, test } from 'vitest';
import { socketPathFits } from './socket-path.ts';

test('the path fits up to 103 bytes, counted in bytes and not in characters', () => {
  expect(socketPathFits('a'.repeat(103))).toEqual({ fits: true, bytes: 103 });
  expect(socketPathFits('a'.repeat(104))).toEqual({ fits: false, bytes: 104 });
  expect(socketPathFits('é'.repeat(52))).toEqual({ fits: false, bytes: 104 }); // 52 characters
});
