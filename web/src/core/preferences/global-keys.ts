// The keys that work in any app, as they are kept: the Mac app's form, `modifiers:keyCode:key`, which the defaults have, or this client's, `mod+alt+k`.
import type { Platform } from './capabilities.ts';
import { comboOf, type KeyPress } from './shortcuts.ts';

/** The Mac app's `ShortcutModifiers`, in the order this client writes them. */
const modifiers = [['mod', 1], ['ctrl', 8], ['alt', 4], ['shift', 2]] as const;
const symbols: Record<string, string> = { ctrl: '⌃', alt: '⌥', shift: '⇧', mod: '⌘' };

/** As the desktop app takes them; undefined for none. */
export function globalComboOf(stored: string): string | undefined {
  const [bits, , ...rest] = stored.split(':');
  const key = rest.join(':').toLowerCase();
  if (key === '') return stored || undefined;
  return [...modifiers.filter(([, bit]) => Number(bits) & bit).map(([name]) => name), key].join('+');
}

/** The combination of a press for any app: it needs a modifier that is not ⇧, or it would stop that key from typing everywhere. */
export function globalPress(press: KeyPress, platform: Pick<Platform, 'mac'>): string | undefined {
  const combo = press.code === 'Space' ? comboOf({ ...press, key: 'a', code: 'KeyA' }, platform)?.replace(/a$/, 'space') : comboOf(press, platform);
  return combo !== undefined && /(^|\+)(mod|ctrl|alt)\+/.test(combo) ? combo : undefined;
}

const arrows: Record<string, string> = { arrowup: '↑', arrowdown: '↓' };
/** As a menu writes them: ⌥⇧ M on a Mac, Alt+Shift+M elsewhere. */
export function comboWords(combo: string, mac: boolean): string {
  const parts = combo.split('+');
  const key = parts.pop()!;
  const named = arrows[key] ?? key.charAt(0).toUpperCase() + key.slice(1);
  if (mac) return `${['ctrl', 'alt', 'shift', 'mod'].filter((one) => parts.includes(one)).map((one) => symbols[one]).join('')} ${named}`;
  return [...parts.map((one) => (one === 'mod' ? 'Ctrl' : one.charAt(0).toUpperCase() + one.slice(1))), named].join('+');
}
