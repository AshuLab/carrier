import { expect, test } from 'vitest';
import { diagramColors, type PageColors, type Rgb } from './diagram-colors.ts';

const light = (hex: string) => {
  const [red, green, blue] = [1, 3, 5].map((at) => parseInt(hex.slice(at, at + 2), 16) / 255).map((part) => (part <= 0.03928 ? part / 12.92 : ((part + 0.055) / 1.055) ** 2.4)) as Rgb;
  return 0.2126 * red + 0.7152 * green + 0.0722 * blue;
};
const contrast = (one: string, other: string) => {
  const [low, high] = [light(one), light(other)].sort((a, b) => a - b);
  return (high! + 0.05) / (low! + 0.05);
};
const pages: Record<string, PageColors> = {
  dark: { isDark: true, paper: [20, 24, 22], ink: [250, 250, 250], accent: [80, 200, 90] },
  light: { isDark: false, paper: [255, 255, 255], ink: [10, 10, 10], accent: [0, 122, 255] },
  'a yellow accent': { isDark: false, paper: [255, 255, 255], ink: [10, 10, 10], accent: [255, 204, 0] },
};

test.each(Object.entries(pages))('the words of a diagram are read on what is under them: %s', (_, page) => {
  const colors = diagramColors(page) as Record<string, string>;
  const pairs = [['primaryTextColor', 'primaryColor'], ['actorTextColor', 'actorBkg'], ['signalTextColor', 'background'], ['noteTextColor', 'noteBkgColor'], ['taskTextColor', 'taskBkgColor'], ['pieSectionTextColor', 'background'], ['cScaleLabel2', 'cScale2']];
  for (const [text, under] of pairs) expect(contrast(colors[text!]!, colors[under!]!), `${text} on ${under}`).toBeGreaterThan(4.5);
  expect(contrast(colors.lineColor!, colors.background!)).toBeGreaterThan(3);
});
