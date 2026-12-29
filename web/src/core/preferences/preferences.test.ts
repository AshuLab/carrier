import { expect, test } from 'vitest';
import { browserPlatform, settingsPages } from './capabilities.ts';
import { PREFERENCES_KEY, preferencesStore } from '../../../../src/client/preferences/preferences.ts';
import { comboOf, shortcutTable, type KeyPress } from './shortcuts.ts';

const memory = (kept?: string) => {
  let value = kept ?? null;
  return { getItem: () => value, setItem: (_: string, next: string) => void (value = next), kept: () => JSON.parse(value ?? '{}') as unknown };
};
const press = (key: string, more: Partial<KeyPress> = {}): KeyPress => ({ key, code: '', metaKey: false, ctrlKey: false, altKey: false, shiftKey: false, ...more });

test('only what the person chose is kept, over the defaults, and a value that is not one of its key reads as the default', () => {
  const place = memory(JSON.stringify({ 'notify.sound': 'yes', 'notify.reminder': 900, 'gone.key': 1, toString: 'x' }));
  const preferences = preferencesStore(place);
  expect(preferences.state()).toMatchObject({ 'notify.sound': true, 'notify.reminder': 900 });
  expect(Object.keys(preferences.state())).not.toContain('gone.key');

  preferences.set('notify.sound', false);
  expect(place.kept()).toEqual({ 'notify.reminder': 900, 'notify.sound': false, 'gone.key': 1, toString: 'x' });
  preferences.set('notify.sound', undefined);
  expect(preferences.state()['notify.sound']).toBe(true);
  expect(preferencesStore(memory('not json')).state()['notify.sound']).toBe(true);
});

test('a write keeps what another tab wrote, and the Reset of a page puts back only its own', () => {
  const place = memory();
  const [one, other] = [preferencesStore(place), preferencesStore(place)];
  one.set('notify.sound', false);
  other.set('keybindings', { search: 'mod+shift+f' });
  expect(place.kept()).toEqual({ 'notify.sound': false, keybindings: { search: 'mod+shift+f' } });
  one.refresh();
  expect(one.state().keybindings).toEqual({ search: 'mod+shift+f' });
  one.reset('notifications');
  expect(place.kept()).toEqual({ keybindings: { search: 'mod+shift+f' } });
});

test('a press is a combination by its key, with ⌘ on a Mac and Ctrl elsewhere, and typing is none', () => {
  expect(comboOf(press('l', { metaKey: true }), { mac: true })).toBe('mod+l');
  expect(comboOf(press('l', { ctrlKey: true }), { mac: false })).toBe('mod+l');
  expect(comboOf(press('´', { code: 'KeyE', metaKey: true, altKey: true }), { mac: true })).toBe('mod+alt+e');
  expect(comboOf(press('L', { shiftKey: true }), { mac: true })).toBeUndefined();
  expect(comboOf(press('Shift', { metaKey: true, shiftKey: true }), { mac: true })).toBeUndefined();
});

test('the person changes and clears a shortcut, and is told why one cannot be', () => {
  const preferences = preferencesStore(memory());
  const table = shortcutTable(preferences, browserPlatform(true));
  expect(table.commandOf(press('f', { metaKey: true }))).toBe('search');
  expect(table.works('newSession')).toBe(false);
  expect(table.problemOf('mod+c', 'search')).toEqual({ why: 'system' });
  expect(table.problemOf('mod+n', 'search')).toEqual({ why: 'browser' });
  expect(table.problemOf('mod+l', 'search')).toEqual({ why: 'taken', by: 'focusBox' });
  expect(table.commandOf(press('Tab', { shiftKey: true }))).toBe('nextSuggestionTab');
  expect([table.problemOf('tab', 'search'), table.problemOf('mod+tab', 'search'), table.problemOf('tab', 'takeSuggestion')]).toEqual([{ why: 'system' }, { why: 'system' }, undefined]);
  table.set('search', undefined);
  expect(table.comboFor('search')).toBeUndefined();
  table.set('newSession', 'mod+alt+k');
  expect(table.commandOf(press('˚', { code: 'KeyK', metaKey: true, altKey: true }))).toBe('newSession');
  expect(shortcutTable(preferences, { ...browserPlatform(true), allKeys: true }).problemOf('mod+n', 'search')).toBeUndefined();
  table.reset('newSession');
  expect([table.comboFor('newSession'), table.comboFor('search')]).toEqual(['mod+n', undefined]);
});

test('a page of Settings that needs what the browser has not is there for the platform that has it', () => {
  const browser = browserPlatform(true);
  expect(settingsPages(browser)).not.toContain('keepAwake');
  expect(settingsPages({ ...browser, keepAwake: true })).toContain('keepAwake');
});

test('a few keys are the same for everybody, and no action can take them', () => {
  const table = shortcutTable(preferencesStore(memory()), browserPlatform(true));
  expect(table.commandOf(press(',', { metaKey: true }))).toBe('settings');
  expect(table.commandOf(press('s', { metaKey: true, ctrlKey: true }))).toBe('sidebar');
  expect(table.commandOf(press('ˆ', { code: 'KeyI', metaKey: true, altKey: true }))).toBe('inspector');
  expect(table.problemOf('mod+s', 'search')).toEqual({ why: 'system' });
});
