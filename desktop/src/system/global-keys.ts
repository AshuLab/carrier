import { globalShortcut } from 'electron';
import type { GlobalKey } from '../../../web/src/platform/desktop-bridge.ts';
import { acceleratorOf } from './accelerator.ts';
import { keysUp } from './key-up.ts';

/** The keys that work in any app. The system gives them to one app only, so some can be refused. */
export function globalKeys(pressed: (key: GlobalKey) => void, letGo: (key: GlobalKey) => void) {
  let refused: GlobalKey[] = [];
  let isHeld = false;
  const press = (key: GlobalKey, combo: string, saysUp: boolean) => {
    if (isHeld) return;
    pressed(key);
    if (saysUp === false) return;
    isHeld = true;
    void keysUp(combo).then(() => {
      isHeld = false;
      letGo(key);
    });
  };
  return {
    refused: () => refused,
    /** Of `heldKey`, when its keys are let go is said too. */
    set: (keys: Partial<Record<GlobalKey, string>>, heldKey?: GlobalKey) => {
      globalShortcut.unregisterAll();
      refused = (Object.entries(keys) as [GlobalKey, string][]).flatMap(([key, combo]) => (globalShortcut.register(acceleratorOf(combo), () => press(key, combo, key === heldKey)) ? [] : [key]));
    },
  };
}
