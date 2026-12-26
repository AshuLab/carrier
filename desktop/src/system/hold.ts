import { powerSaveBlocker } from 'electron';

const kinds = { system: 'prevent-app-suspension', screen: 'prevent-display-sleep' } as const;

/** Holds the machine awake, and its screen. The system lets go by itself when the app ends. */
export function holdAwake() {
  const held = new Map<keyof typeof kinds, number>();
  const set = (kind: keyof typeof kinds, on: boolean) => {
    const id = held.get(kind);
    if (on === (id !== undefined)) return;
    if (id === undefined) return void held.set(kind, powerSaveBlocker.start(kinds[kind]));
    powerSaveBlocker.stop(id);
    held.delete(kind);
  };
  return ({ system, screen }: { system: boolean; screen: boolean }) => {
    set('system', system);
    set('screen', screen);
  };
}
