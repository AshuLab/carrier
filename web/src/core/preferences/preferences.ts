import { store } from '../base/store.ts';
import { preferenceDefaults, preferencePages, preferenceShapes, type Preferences } from './preferences.generated.ts';

export type { Preferences } from './preferences.generated.ts';
export type PreferenceName = keyof Preferences;
export type PreferencePage = (typeof preferencePages)[PreferenceName];

/** Where they are kept: this client's own, apart from the Mac app's. */
export type Memory = Pick<Storage, 'getItem' | 'setItem'>;
export const PREFERENCES_KEY = 'carrier.preferences';

function fits(name: string, value: unknown): boolean {
  if (Object.hasOwn(preferenceShapes, name) === false) return false;
  const shape: string | readonly string[] = preferenceShapes[name as PreferenceName];
  if (typeof shape !== 'string') return shape.includes(value as string);
  return typeof value === shape && value !== null && Array.isArray(value) === false && (shape !== 'number' || Number.isFinite(value));
}

/** What the person chose, over the defaults every client of Carrier has (`design/preferences.json`). Only what they chose is kept; what cannot be read is as if it were not there. */
export function preferencesStore(memory: Memory) {
  const saved = (): Partial<Preferences> => {
    try {
      const kept = JSON.parse(memory.getItem(PREFERENCES_KEY) ?? '{}') as object;
      return Object.fromEntries(Object.entries(kept ?? {}).filter(([name, value]) => fits(name, value)));
    } catch {
      return {};
    }
  };
  const all = (): Preferences => ({ ...(preferenceDefaults as Preferences), ...saved() });
  const { state, set, subscribe } = store<Preferences>(all());
  /** What is on screen changes even when it cannot be kept, as with a full storage. */
  const write = (next: Partial<Preferences>) => {
    const without = Object.fromEntries((Object.keys(preferenceShapes) as PreferenceName[]).map((name) => [name, undefined]));
    set({ ...without, ...preferenceDefaults, ...next } as Preferences);
    memory.setItem(PREFERENCES_KEY, JSON.stringify(next));
  };
  return {
    state,
    subscribe,
    /** Undefined puts one back as it comes. */
    set: <Name extends PreferenceName>(name: Name, value: Preferences[Name] | undefined) => {
      const { [name]: _, ...others } = saved(); // read again: another tab can have changed one
      write(value === undefined ? (others as Partial<Preferences>) : { ...others, [name]: value });
    },
    /** Puts back every one of a Settings page. */
    reset: (page: Exclude<PreferencePage, 'none'>) => write(Object.fromEntries(Object.entries(saved()).filter(([name]) => preferencePages[name as PreferenceName] !== page))),
    /** Another tab changed them. */
    refresh: () => set(all()),
  };
}
export type PreferencesStore = ReturnType<typeof preferencesStore>;
