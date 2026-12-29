import { setTimeout } from 'node:timers/promises';
import { app, BrowserWindow } from 'electron';
import { attempts } from '../attempts.ts';
import { INSTALLED } from '../bridge/channels.ts';
import { iconPath } from '../icon.ts';
import { floatingOptions, type FloatingWindow } from './floating.ts';
import { guardContents } from './guard.ts';

/** Chromium's code for a navigation that another one replaced or that was refused. */
const ABORTED = -3;

type Parts = {
  url: string;
  preload: string;
  floating: FloatingWindow;
  hidden: boolean;
  /** Waits for a Carrier that serves. */
  ready: () => Promise<unknown>;
  /** Whether closing the window only hides it: something is left to open it again. */
  staysOpen: () => boolean;
  quitting: () => boolean;
  /** The page is gone, and what it asked for with it. */
  pageGone: () => void;
  failed: (error: Error) => void;
};

/** The Mac's three buttons, in the middle of the page's bar: `window-layout.ts` of the page has a margin over it with cards. */
const buttonsAt = (cards: boolean) => ({ x: 16, y: cards ? 23 : 15 });

/** The one window. `hidden` is for the checks, which must not come in front of what the person does. */
export function mainWindow({ url, preload, floating, hidden, ready, staysOpen, quitting, pageGone, failed }: Parts) {
  const window = new BrowserWindow({
    name: 'main',
    windowStatePersistence: true,
    width: 1280,
    height: 820,
    minWidth: 480,
    minHeight: 400,
    show: false,
    title: 'Carrier',
    icon: iconPath(), // Linux's; a Mac takes it from the bundle
    autoHideMenuBar: true,
    // the page draws the bar, and leaves the room of the Mac's three buttons (`window-bar` of its index.css)
    // a window that turns see-through later keeps on screen what the page moved or took away, so it is born so
    ...(process.platform === 'darwin' && { vibrancy: 'under-window' as const, backgroundColor: '#00000000', titleBarStyle: 'hiddenInset' as const, trafficLightPosition: buttonsAt(true) }),
    webPreferences: { preload, additionalArguments: app.isPackaged ? [INSTALLED] : [], sandbox: true, contextIsolation: true, nodeIntegration: false, autoplayPolicy: 'no-user-gesture-required', devTools: app.isPackaged === false },
  });
  const { webContents } = window;
  const show = () => {
    if (hidden) return;
    if (window.isMinimized()) window.restore();
    window.show();
  };
  guardContents(webContents, new URL(url).origin, { options: floatingOptions, take: floating.take });
  window.once('ready-to-show', show);
  window.once('closed', floating.close); // the app ends with its last window

  // the page goes on, and tells what happens
  window.on('close', (event) => {
    if (quitting()) return;
    event.preventDefault();
    if (staysOpen() === false) return app.quit(); // the page keeps what is written first
    if (window.isFullScreen() === false) return window.hide();
    window.once('leave-full-screen', () => window.hide()); // hidden in full screen it leaves a black one
    window.setFullScreen(false);
  });

  // a page that died, or that found no Carrier because it was starting again, is loaded once there is one
  const mayReload = attempts();
  const loadAgain = async (why: string) => {
    if (quitting()) return;
    if (mayReload() === false) return failed(new Error(`The page keeps ending (${why}).`));
    await setTimeout(500);
    await ready();
    if (window.isDestroyed() === false) webContents.reload();
  };
  webContents.on('did-navigate', pageGone);
  webContents.on('render-process-gone', (_event, { reason }) => {
    pageGone();
    if (reason !== 'clean-exit') loadAgain(reason).catch(failed);
  });
  webContents.on('did-fail-load', (_event, code, why, _address, isMainFrame) => {
    if (isMainFrame && code !== ABORTED) loadAgain(why).catch(failed);
  });
  window.loadURL(url).catch(() => {}); // `did-fail-load` tells
  /** Only a Mac has it. */
  const setTranslucent = (on: boolean) => {
    if (process.platform === 'darwin' && window.isDestroyed() === false) window.setVibrancy(on ? 'under-window' : null);
  };
  /** Only a Mac has them. */
  const setCards = (on: boolean) => {
    if (process.platform === 'darwin' && window.isDestroyed() === false) window.setWindowButtonPosition(buttonsAt(on));
  };
  return { contents: webContents, setTranslucent, setCards, show, reload: () => webContents.reload() };
}
export type MainWindow = ReturnType<typeof mainWindow>;
