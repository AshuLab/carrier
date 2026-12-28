import { execFile } from 'node:child_process';
import { promisify } from 'node:util';

const WATCHER = 'org.kde.StatusNotifierWatcher';
const question = ['call', '--session', '--dest', 'org.freedesktop.DBus', '--object-path', '/org/freedesktop/DBus', '--method', 'org.freedesktop.DBus.NameHasOwner', WATCHER];

/** Whether this desktop shows a tray. A Linux one can have none, and a window hidden there could not be brought back. */
export async function hasTray(platform = process.platform, run = promisify(execFile)): Promise<boolean> {
  if (platform !== 'linux') return true;
  return run('gdbus', question, { timeout: 2000 }).then(({ stdout }) => stdout.includes('true'), () => false);
}
