// The keys that work in any app, as they are kept: the Mac app's form, `modifiers:keyCode:key`, which the defaults have, or this client's, `mod+alt+k`.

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

/** As a menu writes them: ⌥⇧ M on a Mac, Alt+Shift+M elsewhere. */
export function comboWords(combo: string, mac: boolean): string {
  const parts = combo.split('+');
  const key = parts.pop()!;
  const named = key.charAt(0).toUpperCase() + key.slice(1);
  if (mac) return `${['ctrl', 'alt', 'shift', 'mod'].filter((one) => parts.includes(one)).map((one) => symbols[one]).join('')} ${named}`;
  return [...parts.map((one) => (one === 'mod' ? 'Ctrl' : one.charAt(0).toUpperCase() + one.slice(1))), named].join('+');
}
