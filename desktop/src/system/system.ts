import { join } from 'node:path';
import { app, clipboard } from 'electron';
import type { Delivered } from '../../../web/src/platform/desktop-bridge.ts';
import type { Answers, Commands } from '../bridge/bridge.ts';
import { setMenus } from '../menu.ts';
import { thisAppsUpdates } from '../update/this-app.ts';
import type { FloatingWindow } from '../window/floating.ts';
import { globalKeys } from './global-keys.ts';
import { holdAwake } from './hold.ts';
import { autostart } from './login.ts';
import { pasteText } from './paste.ts';
import { followAccent, systemAccent } from './accent.ts';
import { askMicrophone, openPane, permissions, resetAccessibility } from './permissions.ts';
import { hasTray } from './tray-host.ts';
import { trayItem } from './tray.ts';

type Outside = { show: () => void; setTranslucent: (on: boolean) => void; setCards: (on: boolean) => void; floating: FloatingWindow; pick: (id: string) => void; /** With nobody looking, nothing is put on the screen. */ hidden: boolean };

/** What the page's requests do to the system. */
export async function systemParts({ show, setTranslucent, setCards, floating, pick, hidden }: Outside) {
  const mac = process.platform === 'darwin';
  const canDraw = hidden === false && (await hasTray());
  const file = autostart(process.env.APPIMAGE ?? process.execPath);
  const hold = holdAwake();
  const keys = globalKeys((key) => pick(`keys/${key}`), (key) => pick(`keys/${key}/up`));
  let pasted: Promise<Delivered> = Promise.resolve('copied');
  const updates = thisAppsUpdates(() => pick('update'));
  followAccent(() => pick('accent'));
  let draw: ReturnType<typeof trayItem> | undefined;
  const commands: Omit<Commands, 'saved'> = {
    show,
    copy: ({ text }) => clipboard.writeText(text),
    paste: ({ text }) => void (pasted = pasteText(text)),
    badge: ({ count }) => void app.setBadgeCount(count),
    hold,
    translucent: ({ on }) => setTranslucent(on),
    cards: ({ on }) => setCards(on),
    tray: ({ face, items }) => {
      if (canDraw === false) return;
      draw ??= trayItem(join(app.getAppPath(), 'assets'), { open: show, pick });
      draw(face, items);
    },
    menu: (wanted) => setMenus(wanted, pick),
    globalKeys: (wanted) => keys.set(hidden ? {} : wanted.keys, wanted.held),
    openAtLogin: ({ on }) => (mac ? app.setLoginItemSettings({ openAtLogin: on }) : file.set(on)),
    openSettings: ({ pane }) => mac && openPane(pane),
    resetAccessibility: () => mac && resetAccessibility(),
    float: floating.place,
    update: ({ step }) => void updates?.[step](),
  };
  const answers: Answers = { openAtLogin: () => (mac ? app.getLoginItemSettings().openAtLogin : file.read()), accent: systemAccent, refusedKeys: keys.refused, permissions, microphone: askMicrophone, pasted: () => pasted, floatingSpot: floating.spot, update: () => updates?.state() };
  return {
    commands,
    answers,
    /** Whether something is left to open the window again once it is hidden: the Dock, or the tray. */
    canReopen: () => mac || draw !== undefined,
    /** The last thing before the app ends. */
    quitting: async () => void (await updates?.atQuit()),
    /** The page is gone, and what it asked for with it. */
    release: () => {
      hold({ system: false, screen: false });
      keys.set({});
      floating.close();
    },
  };
}
