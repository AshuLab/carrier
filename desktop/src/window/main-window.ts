import { setTimeout } from 'node:timers/promises';
import { app, BrowserWindow } from 'electron';
import { attempts } from '../attempts.ts';
import { guardContents } from './guard.ts';

/** Chromium's code for a navigation that another one replaced or that was refused. */
const ABORTED = -3;

/** The one window. `ready` waits for a Carrier that serves; `hidden` is for the checks, which must not come in front of what the person does. */
export function mainWindow({ url, hidden, ready, quitting, failed }: { url: string; hidden: boolean; ready: () => Promise<unknown>; quitting: () => boolean; failed: (error: Error) => void }) {
  const window = new BrowserWindow({
    name: 'main',
    windowStatePersistence: true,
    width: 1280,
    height: 820,
    minWidth: 480,
    minHeight: 400,
    show: false,
    title: 'Carrier',
    autoHideMenuBar: true,
    webPreferences: { sandbox: true, contextIsolation: true, nodeIntegration: false, devTools: app.isPackaged === false },
  });
  const { webContents } = window;
  const show = () => {
    if (hidden) return;
    if (window.isMinimized()) window.restore();
    window.show();
  };
  guardContents(webContents, new URL(url).origin);
  window.once('ready-to-show', show);

  // on a Mac closing the window is not leaving: the page goes on and tells what happens
  window.on('close', (event) => {
    if (process.platform !== 'darwin' || quitting()) return;
    event.preventDefault();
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
  webContents.on('render-process-gone', (_event, { reason }) => {
    if (reason !== 'clean-exit') loadAgain(reason).catch(failed);
  });
  webContents.on('did-fail-load', (_event, code, why, _address, isMainFrame) => {
    if (isMainFrame && code !== ABORTED) loadAgain(why).catch(failed);
  });
  window.loadURL(url).catch(() => {}); // `did-fail-load` tells
  return { show, reload: () => webContents.reload() };
}
export type MainWindow = ReturnType<typeof mainWindow>;
