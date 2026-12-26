import { join } from 'node:path';
import { app } from 'electron';
import type { Answers, Commands } from '../bridge/bridge.ts';
import { holdAwake } from './hold.ts';
import { autostart } from './login.ts';
import { agentPermissions, openPane } from './permissions.ts';
import { hasTray } from './tray-host.ts';
import { trayItem } from './tray.ts';

type Outside = { show: () => void; pick: (id: string) => void; /** With nobody looking, nothing is put on the screen. */ hidden: boolean };

/** What the page's requests do to the system. */
export async function systemParts({ show, pick, hidden }: Outside) {
  const mac = process.platform === 'darwin';
  const icon = join(app.getAppPath(), 'assets', mac ? 'trayTemplate.png' : 'tray.png');
  const canDraw = hidden === false && (await hasTray());
  const file = autostart(process.env.APPIMAGE ?? process.execPath);
  const hold = holdAwake();
  let draw: ReturnType<typeof trayItem> | undefined;
  const commands: Commands = {
    show,
    badge: ({ count }) => void app.setBadgeCount(count),
    hold,
    tray: (menu) => {
      if (canDraw === false) return;
      draw ??= trayItem(icon, { open: show, pick });
      draw(menu);
    },
    openAtLogin: ({ on }) => (mac ? app.setLoginItemSettings({ openAtLogin: on }) : file.set(on)),
    openSettings: ({ pane }) => mac && openPane(pane),
  };
  const answers: Answers = { openAtLogin: () => (mac ? app.getLoginItemSettings().openAtLogin : file.read()), agentPermissions };
  return {
    commands,
    answers,
    /** Whether something is left to open the window again once it is hidden: the Dock, or the tray. */
    canReopen: () => mac || draw !== undefined,
    /** The page is gone, and what it asked for with it. */
    release: () => hold({ system: false, screen: false }),
  };
}
