import { expect, test } from 'vitest';
import { acceleratorOf } from './accelerator.ts';

test('the keys of the page are written as Electron takes them', () => {
  expect(['mod+alt+k', 'ctrl+shift+arrowup', 'alt+['].map(acceleratorOf)).toEqual(['CommandOrControl+Alt+K', 'Control+Shift+Up', 'Alt+[']);
});
