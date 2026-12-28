import { readFileSync } from 'node:fs';
import { join } from 'node:path';
import { app } from 'electron';
import updateKey from '../../../macos/update-key.pub?raw';
import { githubFeed } from './feed.ts';
import { appImage, debPackage, openAfter } from './install.ts';
import { appUpdates, type AppUpdates } from './updates.ts';

/** electron-builder leaves a file that says which package the app came in. */
const isDeb = () => {
  try {
    return readFileSync(join(process.resourcesPath, 'package-type'), 'utf8').trim() === 'deb';
  } catch {
    return false;
  }
};

/** The updates of this copy of the app; undefined for one that did not come from an installer that can be replaced. */
export function thisAppsUpdates(changed: () => void): AppUpdates | undefined {
  if (app.isPackaged === false || process.platform !== 'linux') return undefined;
  const image = process.env.APPIMAGE;
  const kind = image ? 'AppImage' : isDeb() ? 'deb' : undefined;
  if (kind === undefined) return undefined;
  const installer = image ? appImage(image) : debPackage(process.execPath);
  return appUpdates({
    feed: githubFeed(kind),
    installer,
    key: updateKey.trim(),
    changed,
    restart: () => {
      openAfter(process.pid, installer.program);
      app.quit();
    },
    log: (words) => void process.stderr.write(`carrier: update: ${words}\n`),
  });
}
