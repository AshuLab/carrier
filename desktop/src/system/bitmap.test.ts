import { expect, test } from 'vitest';
import { layered, tinted } from './bitmap.ts';

const pixels = (...opaque: number[]) => ({ data: Buffer.from(opaque.flatMap((alpha) => [0, 0, 0, alpha])), width: opaque.length, height: 1 });

test('a tint keeps what is opaque, in blue, green and red', () => {
  expect([...tinted(pixels(255, 0), '#FF8000FF').data]).toEqual([0, 128, 255, 255, 0, 0, 0, 0]);
});

test('layers go in the middle of the height, each as opaque as it is told', () => {
  const { data } = layered(2, 3, [{ image: pixels(200) }, { image: pixels(100), x: 1, opacity: 0.5 }]);
  expect([...data].filter((_, at) => at % 4 === 3)).toEqual([0, 0, 200, 50, 0, 0]);
});
