import { app, Menu, type MenuItemConstructorOptions } from 'electron';
import type { AppMenu, AppMenuRow } from '../../web/src/platform/desktop-bridge.ts';
import { acceleratorOf } from './system/accelerator.ts';

/** The menu until the page says its own: what a text needs and how to leave. */
export function setFirstMenu(): void {
  Menu.setApplicationMenu(Menu.buildFromTemplate([process.platform === 'darwin' ? { role: 'appMenu' } : { role: 'fileMenu' }, { role: 'editMenu' }, { role: 'windowMenu' }]));
}

/** The menu bar and the menu of the Dock icon, as the page says them. A key goes to the page first, and to the menu only when the page leaves it. */
export function setMenus({ menus, dock }: { menus: AppMenu[]; dock: AppMenuRow[] }, pick: (id: string) => void): void {
  const rowsOf = (rows: AppMenuRow[]) => rows.map((row): MenuItemConstructorOptions => {
    if (row === 'line') return { type: 'separator' };
    const { label, id, keys, role } = row;
    if (role) return { label, role };
    return { label, enabled: id !== undefined, click: () => pick(`menu/${id}`), ...(keys && { accelerator: acceleratorOf(keys) }) };
  });
  const forDevelopers: MenuItemConstructorOptions[] = app.isPackaged ? [] : [{ label: 'Develop', submenu: [{ role: 'reload' }, { role: 'toggleDevTools', accelerator: 'F12' }] }];
  Menu.setApplicationMenu(Menu.buildFromTemplate([...menus.map(({ label, role, items }) => ({ label, role, submenu: rowsOf(items) })), ...forDevelopers]));
  app.dock?.setMenu(Menu.buildFromTemplate(rowsOf(dock)));
}
