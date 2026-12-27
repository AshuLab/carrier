import { screen, type BrowserWindow, type BrowserWindowConstructorOptions } from 'electron';
import type { DesktopCommand } from '../../../web/src/platform/desktop-bridge.ts';
import { placeIn, spotText, type Area } from './place.ts';

const DRAG_MS = 300;

/** Over every other app and in none's way: it takes the pointer and never the keyboard. */
export const floatingOptions: BrowserWindowConstructorOptions = {
  show: false, frame: false, transparent: true, hasShadow: false, resizable: false, minimizable: false, maximizable: false, fullscreenable: false,
  skipTaskbar: true, alwaysOnTop: true, focusable: false, minWidth: 0, minHeight: 0, title: 'Carrier',
  ...(process.platform === 'darwin' && { type: 'panel' }),
};

/** The window the page opens to be seen over the other apps, and draws. Here is only where it is. */
export function floatingWindow({ hidden, moved }: { hidden: boolean; /** The person dragged it. */ moved: () => void }) {
  let window: BrowserWindow | undefined;
  let placed: Area | undefined;
  let timer: ReturnType<typeof setTimeout> | undefined;
  const isPlaced = ({ x, y }: Area) => placed !== undefined && Math.abs(placed.x - x) <= 1 && Math.abs(placed.y - y) <= 1; // Linux can be off by one

  const close = () => {
    clearTimeout(timer);
    if (window?.isDestroyed() === false) window.destroy();
    window = undefined;
    placed = undefined;
  };
  return {
    close,
    take: (opened: BrowserWindow) => {
      close();
      window = opened;
      window.setAlwaysOnTop(true, 'floating');
      window.setVisibleOnAllWorkspaces(true, { visibleOnFullScreen: true, skipTransformProcessType: true });
      window.on('move', () => {
        clearTimeout(timer);
        timer = setTimeout(() => {
          if (window === undefined || isPlaced(window.getBounds())) return;
          placed = window.getBounds();
          moved();
        }, DRAG_MS);
      });
      window.once('closed', () => {
        if (window === opened) close();
      });
    },
    /** On the display it is on, or the one the person is at when it opens. */
    place: ({ at, spot, width, height }: Extract<DesktopCommand, { do: 'float' }>) => {
      if (window === undefined) return;
      const display = placed ? screen.getDisplayMatching(placed) : screen.getDisplayNearestPoint(screen.getCursorScreenPoint());
      placed = placeIn(display.workArea, { width, height }, at, spot);
      window.setBounds(placed);
      if (hidden === false && window.isVisible() === false) window.showInactive();
    },
    spot: () => (window && placed ? spotText(placed, screen.getDisplayMatching(placed).workArea) : ''),
  };
}
export type FloatingWindow = ReturnType<typeof floatingWindow>;
