import { globalShortcut } from 'electron';
import type { GlobalKey } from '../../../web/src/platform/desktop-bridge.ts';
import { acceleratorOf } from './accelerator.ts';

/** The keys that work in any app. The system gives them to one app only, so some can be refused. */
export function globalKeys(pressed: (key: GlobalKey) => void) {
  let refused: GlobalKey[] = [];
  return {
    refused: () => refused,
    set: (keys: Partial<Record<GlobalKey, string>>) => {
      globalShortcut.unregisterAll();
      refused = (Object.entries(keys) as [GlobalKey, string][]).flatMap(([key, combo]) => (globalShortcut.register(acceleratorOf(combo), () => pressed(key)) ? [] : [key]));
    },
  };
}
