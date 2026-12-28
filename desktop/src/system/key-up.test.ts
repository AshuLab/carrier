import { expect, test } from 'vitest';
import { modifierMask } from './key-up.ts';

test('the modifiers of a combination, as macOS numbers them', () => {
  expect(modifierMask('alt+shift+space')).toBe((1 << 19) | (1 << 17));
  expect(modifierMask('mod+ctrl+k')).toBe((1 << 20) | (1 << 18));
});
