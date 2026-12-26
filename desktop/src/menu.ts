import { app, Menu, type MenuItemConstructorOptions } from 'electron';

const line: MenuItemConstructorOptions = { type: 'separator' };

/** The keys of the system and nothing more: the page has the rest, and a key given to the menu never reaches it. */
export function setMenu(): void {
  const mac = process.platform === 'darwin';
  const forDevelopers: MenuItemConstructorOptions[] = app.isPackaged ? [] : [{ role: 'reload' }, { role: 'toggleDevTools' }, line];
  Menu.setApplicationMenu(
    Menu.buildFromTemplate([
      mac ? { role: 'appMenu' } : { role: 'fileMenu' },
      { role: 'editMenu' },
      { label: 'View', submenu: [...forDevelopers, { role: 'resetZoom' }, { role: 'zoomIn' }, { role: 'zoomOut' }, line, { role: 'togglefullscreen' }] },
      { role: 'windowMenu' },
    ]),
  );
}
