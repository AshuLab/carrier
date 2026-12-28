import type { Platform } from './capabilities.ts';
import type { PreferencesStore } from '../../../../src/client/preferences/preferences.ts';

// The shortcuts as one table, the actions and the keys of the Mac app's (`Shell/Shortcuts.swift`). `mod` is ⌘ on a Mac and Ctrl elsewhere.

const defaults = {
  sessions: 'mod+2', carrier: 'mod+4', archive: 'mod+5', back: 'mod+[', forward: 'mod+]', palette: 'mod+p', quickOpen: 'mod+shift+o',
  newSession: 'mod+n', newScratch: 'mod+alt+n', search: 'mod+f', nextSession: 'mod+alt+arrowdown', previousSession: 'mod+alt+arrowup', archiveSession: 'mod+shift+a',
  focusBox: 'mod+l', stopAgent: 'mod+.', latestMessage: 'mod+arrowdown', foldTools: 'mod+alt+e', copyAnswer: 'mod+shift+c', takeSuggestion: 'tab', nextSuggestionTab: 'shift+tab',
  startOrStop: '', pauseOrResume: '', checkNow: '',
} as const;
export type ShortcutCommand = keyof typeof defaults;
/** The keys nobody changes, as in the Mac app. */
const fixed = { settings: 'mod+,', saveDraft: 'mod+s', sidebar: 'mod+ctrl+s', inspector: 'mod+alt+i' } as const;
export type FixedCommand = keyof typeof fixed;
const fixedCommands = Object.keys(fixed) as FixedCommand[];
export const shortcutCommands = Object.keys(defaults) as ShortcutCommand[];

/** The keys of a press, as the browser says them. */
export type KeyPress = { key: string; code: string; metaKey: boolean; ctrlKey: boolean; altKey: boolean; shiftKey: boolean; getModifierState?(key: string): boolean };

/** The key by what it writes, or by where it is when a modifier changes what it writes (⌥E, ⇧1). */
function keyOf({ key, code }: KeyPress): string | undefined {
  if (key === 'ArrowUp' || key === 'ArrowDown' || key === 'Tab') return key.toLowerCase();
  if (/^[a-z[\].,/;'\\=-]$/i.test(key)) return key.toLowerCase();
  const place = /^(?:Key|Digit)([A-Z0-9])$/.exec(code)?.[1];
  return place?.toLowerCase();
}

/** The combination of a press; undefined for one that is only typing: a key alone or with ⇧, but for Tab. */
export function comboOf(press: KeyPress, { mac }: Pick<Platform, 'mac'>): string | undefined {
  if (mac === false && press.getModifierState?.('AltGraph')) return undefined; // AltGr writes letters, and Windows says it as Ctrl+Alt
  const key = keyOf(press);
  const mod = mac ? press.metaKey : press.ctrlKey;
  const ctrl = mac && press.ctrlKey;
  if (key === undefined || (mac === false && press.metaKey) || (mod || ctrl || press.altKey || key === 'tab') === false) return undefined;
  return [mod && 'mod', ctrl && 'ctrl', press.altKey && 'alt', press.shiftKey && 'shift', key].filter(Boolean).join('+');
}

/** Cut, copy, paste, undo, close and the like: giving one to an action would break it. */
const system = new Set([...'xcvazqwmh,'].map((key) => `mod+${key}`).concat('mod+shift+z', Object.values(fixed)));
/** What a browser never lets a page have. */
const browsers = new Set(['mod+n', 'mod+t', 'mod+w', 'mod+shift+n', 'mod+shift+t', 'mod+shift+w']);

/** Tab moves the keyboard between controls everywhere but in the message box's list, whose keys act only while it is open. */
const takesTab = (command: ShortcutCommand) => command === 'takeSuggestion' || command === 'nextSuggestionTab';

/** The combination of each action: the person's own where they set one, the default where not. A cleared one is none. */
export function shortcutTable(preferences: Pick<PreferencesStore, 'state' | 'set'>, platform: Platform) {
  const comboFor = (command: ShortcutCommand | FixedCommand): string | undefined => (command in fixed ? fixed[command as FixedCommand] : preferences.state().keybindings[command as ShortcutCommand] ?? defaults[command as ShortcutCommand]) || undefined;
  const other = (combo: string, command?: ShortcutCommand) => shortcutCommands.find((one) => one !== command && comboFor(one) === combo);
  return {
    comboFor,
    /** False when the browser keeps the keys of this action: it has no shortcut until the person gives it another. */
    works: (command: ShortcutCommand) => platform.allKeys || browsers.has(comboFor(command) ?? '') === false,
    defaultFor: (command: ShortcutCommand): string | undefined => defaults[command] || undefined,
    isDefault: (command: ShortcutCommand) => comboFor(command) === (defaults[command] || undefined),
    commandOf: (press: KeyPress) => {
      const combo = comboOf(press, platform);
      return combo === undefined ? undefined : (other(combo) ?? fixedCommands.find((one) => fixed[one] === combo));
    },
    /** Why these keys cannot be given to an action; undefined when they can. */
    problemOf: (combo: string, command: ShortcutCommand): { why: 'system' | 'browser' } | { why: 'taken'; by: ShortcutCommand } | undefined => {
      if (system.has(combo) || (/(^|\+)tab$/.test(combo) && takesTab(command) === false)) return { why: 'system' };
      if (platform.allKeys === false && browsers.has(combo)) return { why: 'browser' };
      const by = other(combo, command);
      return by === undefined ? undefined : { why: 'taken', by };
    },
    /** Back to its default. */
    reset: (command: ShortcutCommand) => {
      const { [command]: _, ...others } = preferences.state().keybindings;
      preferences.set('keybindings', others);
    },
    /** Undefined clears it. */
    set: (command: ShortcutCommand, combo: string | undefined) => {
      const { [command]: _, ...others } = preferences.state().keybindings;
      preferences.set('keybindings', (combo ?? '') === defaults[command] ? others : { ...others, [command]: combo ?? '' });
    },
  };
}
