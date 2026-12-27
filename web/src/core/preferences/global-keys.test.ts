import { expect, test } from 'vitest';
import { comboWords, globalComboOf, globalPress } from './global-keys.ts';

test('the keys of the Mac app are read as this client gives them, and its own are left as they are', () => {
  expect(['6:49:Space', '6:4:H', '9:46:M', 'mod+alt+k', ''].map(globalComboOf)).toEqual(['alt+shift+space', 'alt+shift+h', 'mod+ctrl+m', 'mod+alt+k', undefined]);
  expect([comboWords('mod+alt+k', true), comboWords('alt+shift+space', false)]).toEqual(['⌥⌘ K', 'Alt+Shift+Space']);
});

test('keys for any app need a modifier that is not Shift', () => {
  const press = (key: string, code: string, more = {}) => globalPress({ key, code, metaKey: false, ctrlKey: false, altKey: false, shiftKey: false, ...more }, { mac: true });
  expect([press(' ', 'Space', { altKey: true }), press('M', 'KeyM', { shiftKey: true }), press('m', 'KeyM', { metaKey: true, shiftKey: true })]).toEqual(['alt+space', undefined, 'mod+shift+m']);
});
