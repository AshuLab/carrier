import { expect, test } from 'vitest';
import { placeIn, spotText } from './place.ts';

const area = { x: 100, y: 50, width: 1000, height: 800 };
const size = { width: 200, height: 100 };

test('it opens in the place that was chosen', () => {
  const at = (place: Parameters<typeof placeIn>[2]) => [placeIn(area, size, place).x, placeIn(area, size, place).y];
  expect([at('topLeft'), at('bottomRight'), at('top'), at('bottom')]).toEqual([[124, 74], [876, 726], [500, 74], [500, 726]]);
});

test('where it was dragged to holds for another size and another display, and is never outside', () => {
  const spot = spotText({ x: 700, y: 700, ...size }, area);
  expect(spot).toBe('0.7000,bottom,50');
  expect(placeIn(area, { width: 200, height: 300 }, 'top', spot)).toMatchObject({ x: 700, y: 500 });
  expect(placeIn({ x: 0, y: 0, width: 300, height: 120 }, size, 'top', spot)).toMatchObject({ x: 100, y: 0 });
  expect(spotText({ x: -500, y: 40, ...size }, area)).toBe('0.0000,top,0');
  expect(placeIn(area, size, 'top', '9,top,x')).toEqual(placeIn(area, size, 'top'));
});
