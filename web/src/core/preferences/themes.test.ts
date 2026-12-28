import { readFileSync } from 'node:fs';
import { join } from 'node:path';
import { expect, test } from 'vitest';
import { preferenceShapes } from '../../../../src/client/preferences/preferences.generated.ts';
import palettes from './theme-palettes.json' with { type: 'json' };
import { accentOf, inkOn, lookVariables, themes, tileColors } from './themes.ts';

test('every theme of the preferences has its colors', () => expect(themes).toEqual(preferenceShapes['appearance.theme']));

test("Carrier's own theme changes nothing but the accent, which is the system's until the person chooses one", () => {
  expect(lookVariables({ 'appearance.theme': 'carrier', 'appearance.tint': 'off' }, 'dark')).toEqual({ '--primary': '#0a84ff', '--primary-foreground': '#ffffff', '--ring': '#0a84ff' });
  expect(lookVariables({ 'appearance.theme': 'carrier', 'appearance.tint': 'off' }, 'dark', '#ff9f0a')).toMatchObject({ '--primary': '#ff9f0a' });
  expect(lookVariables({ 'appearance.theme': 'carrier', 'appearance.accent': 'orange', 'appearance.tint': 'off' }, 'dark')).toEqual({ '--primary': '#ff9f0a', '--primary-foreground': '#000000', '--ring': '#ff9f0a' });
  expect(lookVariables({ 'appearance.theme': 'nord', 'appearance.accent': undefined, 'appearance.tint': 'off' }, 'dark')).toMatchObject({ '--background': '#2e3440', '--primary': '#88c0d0', '--border': 'color-mix(in oklab, transparent, #ffffff 12%)' });
});

test('an accent is one of ours or a whole color, and what is written on it is read', () => {
  expect([accentOf('red'), accentOf('#123456'), accentOf('url(x)'), accentOf('constructor')]).toEqual(['#ff453a', '#123456', undefined, undefined]);
  expect([inkOn('#ffffff'), inkOn('#000000'), inkOn('#0a7fc0')]).toEqual(['#000000', '#ffffff', '#ffffff']);
});

test('the tint is a touch of the color of the theme, never of the accent that was chosen', () => {
  expect(lookVariables({ 'appearance.theme': 'nord', 'appearance.accent': 'red', 'appearance.tint': 'strong' }, 'dark')).toMatchObject({ '--background': '#3b4854', '--primary': '#ff453a' });
  expect(lookVariables({ 'appearance.theme': 'carrier', 'appearance.tint': 'subtle' }, 'light')).toMatchObject({ '--background': '#f0f7ff' });
});

test('the picture of a theme has the colors its terminal has in the Mac app', () => {
  const swift = readFileSync(join(import.meta.dirname, '../../../../apple/Sources/CarrierCore/Terminal/TerminalThemePalettes.swift'), 'utf8');
  const there = [...swift.matchAll(/case \(\.(\w+), \.(light|dark)\):\s*return hexPalette\(\[([^\]]*)\]/g)].map(([, theme, scheme, colors]) => [theme, scheme, colors!.match(/[\da-f]{6}/gi)!.map((color) => `#${color}`)]);
  expect(there).toHaveLength(themes.length * 2);
  for (const [theme, scheme, colors] of there) expect(palettes[theme as 'nord'][scheme as 'dark']).toEqual(colors);
  expect(tileColors('nord', 'dark')).toMatchObject({ window: '#2e3440', ink: '#ffffff', accent: '#88c0d0' });
});
