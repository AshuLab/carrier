import { expect, test } from 'vitest';
import { preferenceShapes } from './preferences.generated.ts';
import { accentOf, inkOn, lookVariables, themes } from './themes.ts';

test('every theme of the preferences has its colors', () => expect(themes).toEqual(preferenceShapes['appearance.theme']));

test("Carrier's own theme changes nothing but the accent, and only when there is one", () => {
  expect(lookVariables({ 'appearance.theme': 'carrier' }, 'dark')).toEqual({});
  expect(lookVariables({ 'appearance.theme': 'carrier', 'appearance.accent': 'orange' }, 'dark')).toEqual({ '--primary': '#ff9f0a', '--primary-foreground': '#000000', '--ring': '#ff9f0a' });
  expect(lookVariables({ 'appearance.theme': 'nord', 'appearance.accent': undefined }, 'dark')).toMatchObject({ '--background': '#2e3440', '--primary': '#88c0d0' });
});

test('an accent is one of ours or a whole color, and what is written on it is read', () => {
  expect([accentOf('red'), accentOf('#123456'), accentOf('url(x)'), accentOf('constructor')]).toEqual(['#ff453a', '#123456', undefined, undefined]);
  expect([inkOn('#ffffff'), inkOn('#000000'), inkOn('#0a7fc0')]).toEqual(['#000000', '#ffffff', '#ffffff']);
});
