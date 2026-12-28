import { expect, test, vi } from 'vitest';
import { store } from '../../../../src/client/base/store.ts';
import { backgroundLook, legibilityOf, MEASURED, presetIn, presetsOf } from './background.ts';
import { backgroundStore, PictureRefused, type Pictures } from './background-store.ts';
import { preferencesStore } from '../../../../src/client/preferences/preferences.ts';
import type { Scheme } from './themes.ts';

const points = (side: number, colorAt: (at: number) => number) => Array.from({ length: side ** 2 * 4 }, (_, at) => colorAt(Math.floor(at / 4)));
const flat = (level: number) => legibilityOf(points(MEASURED.coarse, () => level), points(MEASURED.fine, () => level));
const chosen = { 'appearance.theme': 'carrier', 'appearance.tint': 'off', 'appearance.background.blur': 3, 'appearance.background.veil': 0.1, 'appearance.background.saturation': 9 } as const;

test('a preset follows the color scheme with the one that goes with it', () => {
  for (const scheme of ['light', 'dark'] as const) for (const name of presetsOf(scheme)) expect([presetIn(name, scheme), presetIn(presetIn(name, scheme === 'dark' ? 'light' : 'dark'), scheme)]).toEqual([name, name]);
  expect([presetIn('dusk', 'light'), presetIn('gone', 'light'), presetIn(undefined, 'dark')]).toEqual(['rose', undefined, undefined]);
});

test('a picture the text cannot be read over gets more veil, and one with much detail more blur', () => {
  const easy = backgroundLook(chosen, flat(255), 'light');
  expect(easy).toMatchObject({ blur: 3, veil: 0.1, saturation: 1.6, least: { blur: 0, veil: 0 } });
  const hard = backgroundLook(chosen, flat(0), 'light');
  expect(hard.veil).toBe(hard.least.veil);
  expect(hard.veil).toBeGreaterThan(0.3);
  expect(backgroundLook(chosen, flat(0), 'dark').least.veil).toBe(0);
  const busy = legibilityOf(points(MEASURED.coarse, () => 255), points(MEASURED.fine, (at) => (at % 2) * 255));
  expect(backgroundLook(chosen, busy, 'light').blur).toBe(10);
  expect(backgroundLook(chosen, undefined, 'light').least).toEqual({ blur: 0, veil: 0 });
});

function scene() {
  let value: string | null = null;
  const preferences = preferencesStore({ getItem: () => value, setItem: (_, next) => void (value = next) });
  const scheme = store<{ scheme: Scheme }>({ scheme: 'dark' });
  const files = new Set<string>();
  const keep = vi.fn<Pictures['keep']>(async (file) => (files.add(file.name), file.name));
  const pictures: Pictures = { preset: (name) => `/${name}.jpg`, keep, read: async (name) => (files.has(name) ? `data:${name}` : undefined), remove: async (name) => void files.delete(name), measure: async () => undefined };
  const background = backgroundStore({ preferences, scheme, pictures });
  return { preferences, scheme, files, keep, background };
}
const until = (check: () => void) => vi.waitFor(check);

test('choosing keeps one copy, a preset takes its place and leaves none', async () => {
  const { background, files, preferences, scheme } = scene();
  await background.chooseFile(new File(['1'], 'one'));
  await until(() => expect(background.state().shown?.source).toBe('data:one'));
  await background.chooseFile(new File(['2'], 'two'));
  await until(() => expect([...files]).toEqual(['two']));
  background.choosePreset('dusk');
  await until(() => expect(background.state().shown?.source).toBe('/dusk.jpg'));
  expect(files.size).toBe(0);
  scheme.set({ scheme: 'light' });
  await until(() => expect(background.state().shown?.source).toBe('/rose.jpg'));
  expect(preferences.state()['appearance.background.preset']).toBe('dusk');
  background.remove();
  await until(() => expect(background.state().shown).toBeUndefined());
});

test('a picture that is refused says why and leaves the one there was', async () => {
  const { background, keep } = scene();
  background.choosePreset('moss');
  await until(() => expect(background.state().shown?.name).toBe('moss'));
  keep.mockRejectedValueOnce(new PictureRefused('notAnImage')).mockRejectedValueOnce(new Error('full'));
  await background.chooseFile(new File([], 'no'));
  expect(background.state()).toMatchObject({ refused: { why: 'notAnImage' }, shown: { name: 'moss' } });
  await background.chooseFile(new File([], 'no'));
  expect(background.state().refused).toMatchObject({ why: 'notSaved' });
});

test('the reset of the page takes the copy with it', async () => {
  const { background, files, preferences } = scene();
  await background.chooseFile(new File(['1'], 'one'));
  preferences.reset('appearance');
  await until(() => expect([files.size, background.state().shown]).toEqual([0, undefined]));
});
