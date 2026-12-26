import { randomBytes } from 'node:crypto';
import { app, dialog, session } from 'electron';
import { carrierHome, desktopPathsOf } from '../../src/config/places.ts';
import { keepCarrier } from './carrier/keep.ts';
import { portOf } from './carrier/port.ts';
import { carrierProgram } from './carrier/program.ts';
import { runCarrier } from './carrier/run.ts';
import { setMenu } from './menu.ts';
import { guardSession } from './window/guard.ts';
import { mainWindow, type MainWindow } from './window/main-window.ts';

// The desktop app: a window on the page of a `carrier web` of its own. What it shows and does is in `web/`; here is only what a page cannot do.

const paths = desktopPathsOf(carrierHome());
const hidden = process.env.CARRIER_DESKTOP_HIDDEN === '1';
app.setName('Carrier');
app.setPath('userData', paths.browser); // before the lock, which is by this folder: one app for each Carrier folder
app.enableSandbox();

function run(): void {
  const token = randomBytes(32).toString('hex');
  const program = carrierProgram(app.getAppPath());
  let window: MainWindow | undefined;
  let quitting = false;
  let asking = false;

  const failed = async (error: Error) => {
    if (quitting || asking) return;
    if (hidden) {
      process.stderr.write(`${error.message}\n`); // nobody is there to answer
      return app.exit(1);
    }
    asking = true;
    const { response } = await dialog.showMessageBox({ type: 'error', message: 'Carrier could not go on', detail: `${error.message}\n\nLog: ${paths.log}`, buttons: ['Try again', 'Quit'], defaultId: 0, cancelId: 1 });
    asking = false;
    if (response === 1) return app.quit();
    await open();
    window?.reload();
  };
  const carrier = keepCarrier(async () => runCarrier(program, await portOf(paths.port), token), failed);
  const open = async () => {
    try {
      const { url } = await carrier.start();
      if (window === undefined) {
        guardSession(session.defaultSession, new URL(url).origin);
        window = mainWindow({ url, hidden, ready: carrier.start, quitting: () => quitting, failed });
      }
    } catch (error) {
      await failed(error as Error);
    }
  };

  app.on('second-instance', () => window?.show());
  app.on('activate', () => window?.show());
  app.on('window-all-closed', () => app.quit());
  app.on('before-quit', () => (quitting = true));
  let stopped = false;
  app.on('will-quit', (event) => {
    if (stopped) return;
    event.preventDefault(); // the windows are closed and the page said its last: Carrier goes after it
    void carrier.stop().finally(() => {
      stopped = true;
      app.quit();
    });
  });
  for (const signal of ['SIGINT', 'SIGTERM'] as const) process.on(signal, () => app.quit());

  void app.whenReady().then(() => {
    if (hidden) app.setActivationPolicy?.('accessory');
    setMenu();
    return open();
  });
}

if (app.requestSingleInstanceLock()) run();
else app.quit();
