import { join } from 'node:path';
import { app, Menu, nativeImage, systemPreferences, Tray, type MenuItemConstructorOptions, type NativeImage } from 'electron';
import type { TrayFace } from '../../../web/src/core/tray/icon.ts';
import type { TrayIcon } from '../../../web/src/core/tray/item.ts';
import type { DesktopItem } from '../../../web/src/platform/desktop-bridge.ts';
import { tinted } from './bitmap.ts';
import { symbols } from './symbols.ts';
import { trayPictures } from './tray-icon.ts';

type Actions = { open: () => void; pick: (id: string) => void };
const mac = process.platform === 'darwin';

function symbolOf(icon: TrayIcon): NativeImage {
  const { name, color } = symbols[icon];
  const symbol = nativeImage.createMenuSymbol(name);
  if (color === undefined) return symbol;
  const { width, height } = symbol.getSize();
  const { data, ...size } = tinted({ data: symbol.toBitmap({ scaleFactor: 2 }), width: width * 2, height: height * 2 }, systemPreferences.getSystemColor(color));
  return nativeImage.createFromBitmap(data, { ...size, scaleFactor: 2 });
}

function menuOf(items: DesktopItem[], actions: Actions): MenuItemConstructorOptions[] {
  const roles = { open: actions.open, about: () => app.showAboutPanel(), quit: () => app.quit() };
  return items.map((item): MenuItemConstructorOptions => {
    if (item === 'line') return { type: 'separator' };
    if ('heading' in item) return mac ? { type: 'header', label: item.heading } : { label: item.heading, enabled: false };
    const { label, icon, beside, detail, checked, items: under, keys, id, role } = item;
    const click = role ? roles[role] : id !== undefined ? () => actions.pick(id) : undefined;
    return {
      label: mac ? label : [label, beside, detail].filter(Boolean).join(' · '), // only a Mac draws the rest apart
      ...(mac && { ...(icon && { icon: symbolOf(icon) }), ...(beside && { badge: { type: 'none', content: beside } }), sublabel: detail, accelerator: keys, registerAccelerator: false }),
      ...(checked && { type: 'checkbox', checked }),
      ...(under ? { submenu: menuOf(under, actions) } : { click, enabled: click !== undefined }),
    };
  });
}

/** The item of the Mac's menu bar. Its menu is made when it opens, so a change never moves an open one. */
function menuBarItem(assets: string, actions: Actions) {
  const pictures = trayPictures(assets);
  const tray = new Tray(pictures.plain.still);
  let shown: DesktopItem[] = [];
  let timer: ReturnType<typeof setInterval> | undefined;
  for (const press of ['click', 'right-click'] as const) tray.on(press as 'click', () => tray.popUpContextMenu(Menu.buildFromTemplate(menuOf(shown, actions))));
  return ({ count, dot, moves, awake, tip }: TrayFace, items: DesktopItem[]) => {
    shown = items;
    const { still, moving } = awake ? pictures.awake : pictures.plain;
    clearInterval(timer);
    tray.setImage(still);
    let step = 0;
    if (moves) timer = setInterval(() => tray.setImage(moving[step++ % moving.length]!), pictures.everyMs);
    // the text of the menu bar has no orange of its own, and a coloured image would lose the Mac's black or white
    tray.setTitle([count > 0 && String(count), dot && '🟠'].filter(Boolean).join(' '), { fontType: 'monospacedDigit' });
    tray.setToolTip(tip);
  };
}

/** The item of the tray elsewhere, which has only words to say it with. */
function plainItem(assets: string, actions: Actions) {
  const tray = new Tray(join(assets, 'tray.png'));
  return ({ tip }: TrayFace, items: DesktopItem[]) => {
    tray.setContextMenu(Menu.buildFromTemplate(menuOf(items, actions)));
    tray.setToolTip(tip || app.name);
  };
}

export const trayItem = mac ? menuBarItem : plainItem;
