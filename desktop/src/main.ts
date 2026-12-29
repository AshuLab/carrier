import { randomBytes } from 'node:crypto';
import { join } from 'node:path';
import { setTimeout } from 'node:timers/promises';
import { app, dialog, session } from 'electron';
import { version } from '../../package.json';
import { carrierHome, desktopPathsOf } from '../../src/config/places.ts';
import { openBridge } from './bridge/bridge.ts';
import { keepCarrier } from './carrier/keep.ts';
import { portOf } from './carrier/port.ts';
import { cloneCarrier, installedCarrier } from './carrier/program.ts';
import { runCarrier } from './carrier/run.ts';
import { setFirstMenu } from './menu.ts';
import { systemParts } from './system/system.ts';
import { floatingWindow } from './window/floating.ts';
import { guardSession } from './window/guard.ts';
import { mainWindow, type MainWindow } from './window/main-window.ts';

// The desktop app: a window on the page of a `carrier web` of its own. What it shows and does is in `web/`; here is only what a page cannot do.

const paths = desktopPathsOf(carrierHome());
/** How long a page may take to keep what is written before the app quits. Chromium alone gives one that closes half a second. */
const SAVE_MS = 5000;
const hidden = process.env.CARRIER_DESKTOP_HIDDEN === '1';
app.setName(app.isPackaged ? 'Carrier' : 'Carrier Dev Electron');
app.setAboutPanelOptions({ applicationName: app.name, applicationVersion: version, version: '' });
app.setPath('userData', paths.browser); // before the lock, which is by this folder: one app for each Carrier folder
app.enableSandbox();

function run(): void {
  const token = randomBytes(32).toString('hex');
  const program = () => (app.isPackaged ? installedCarrier(join(process.resourcesPath, 'carrier'), join(paths.programs, version)) : cloneCarrier(app.getAppPath()));
  let window: MainWindow | undefined;
  let askToSave: (() => void) | undefined;
  let system: Awaited<ReturnType<typeof systemParts>> | undefined;
  let quitting = false;
  const saved = Promise.withResolvers<void>();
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
  const carrier = keepCarrier(async () => runCarrier(await program(), await portOf(paths.port), token), failed);
  const open = async () => {
    try {
      const { url } = await carrier.start();
      if (window === undefined) {
        const page = new URL(url).origin;
        const floating = floatingWindow({ hidden, moved: () => bridge.pick('floating') });
        system = await systemParts({ floating, show: () => window?.show(), setTranslucent: (on) => window?.setTranslucent(on), setCards: (on) => window?.setCards(on), pick: (id) => bridge.pick(id), hidden });
        const bridge = openBridge(page, { ...system.commands, saved: () => saved.resolve() }, system.answers);
        guardSession(session.defaultSession, page);
        window = mainWindow({
          url, hidden, failed, floating,
          preload: join(import.meta.dirname, 'preload.cjs'),
          ready: carrier.start,
          staysOpen: system.canReopen,
          quitting: () => quitting,
          pageGone: system.release,
        });
        bridge.listenTo(window.contents);
        askToSave = () => bridge.pick('quitting');
      }
    } catch (error) {
      await failed(error as Error);
    }
  };

  app.on('second-instance', () => window?.show());
  app.on('activate', () => window?.show());
  app.on('window-all-closed', () => app.quit());
  let mayQuit = false;
  app.on('before-quit', (event) => {
    if (mayQuit || askToSave === undefined) return void (quitting = true);
    event.preventDefault();
    if (quitting) return;
    quitting = true;
    askToSave();
    void Promise.race([saved.promise, setTimeout(SAVE_MS)]).then(() => {
      mayQuit = true;
      app.quit();
    });
  });
  let stopped = false;
  app.on('will-quit', (event) => {
    if (stopped) return;
    event.preventDefault(); // the windows are closed and the page said its last: Carrier goes after it
    void carrier.stop().then(() => system?.quitting()).finally(() => {
      stopped = true;
      app.quit();
    });
  });
  for (const signal of ['SIGINT', 'SIGTERM'] as const) process.on(signal, () => app.quit());

  void app.whenReady().then(() => {
    if (hidden) app.setActivationPolicy?.('accessory');
    setFirstMenu();
    return open();
  });
}

if (app.requestSingleInstanceLock()) run();
else app.quit();
