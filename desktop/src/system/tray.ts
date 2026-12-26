import { app, Menu, Tray, type MenuItemConstructorOptions } from 'electron';
import type { DesktopItem } from '../../../web/src/platform/desktop-bridge.ts';

type Actions = { open: () => void; pick: (id: string) => void };

export function menuOf(items: DesktopItem[], actions: Actions, mac = process.platform === 'darwin'): MenuItemConstructorOptions[] {
  return items.map((item): MenuItemConstructorOptions => {
    if (item === 'line') return { type: 'separator' };
    if ('heading' in item) return mac ? { type: 'header', label: item.heading } : { label: item.heading, enabled: false };
    const { label, detail, checked, items: under, id, role } = item;
    const click = role === 'open' ? actions.open : role === 'quit' ? () => app.quit() : id !== undefined ? () => actions.pick(id) : undefined;
    return {
      label: mac || detail === undefined ? label : `${label} · ${detail}`, // only a Mac draws a second line
      ...(mac && detail !== undefined && { sublabel: detail }),
      ...(checked && { type: 'checkbox', checked }),
      ...(under ? { submenu: menuOf(under, actions, mac) } : { click, enabled: click !== undefined }),
    };
  });
}

/** The item of the tray, or of the Mac's menu bar. */
export function trayItem(icon: string, actions: Actions) {
  const tray = new Tray(icon);
  let menu = Menu.buildFromTemplate([]);
  const mac = process.platform === 'darwin';
  if (mac) for (const press of ['click', 'right-click'] as const) tray.on(press as 'click', () => tray.popUpContextMenu(menu)); // drawn when it opens, so a change never moves an open one
  return ({ title, tip, items }: { title: string; tip: string; items: DesktopItem[] }) => {
    menu = Menu.buildFromTemplate(menuOf(items, actions));
    if (mac) tray.setTitle(title);
    else tray.setContextMenu(menu);
    tray.setToolTip(tip);
  };
}
