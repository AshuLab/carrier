import { spawn } from 'node:child_process';
import { chmod, copyFile, rename, rm } from 'node:fs/promises';
import { withoutAppImage } from '../carrier/environment.ts';

/** How this copy of the app is replaced by a new one. */
export type Installer = {
  /** Puts the new one in the place of this one; false when the person said no. */
  install(file: string): Promise<boolean>;
  /** Whether it can be done with nobody there to answer. */
  isSilent: boolean;
  /** What opens the app. */
  program: string;
};

/** The file the person keeps where they want: the new one takes its place and its name, whole or not at all. */
export const appImage = (program: string): Installer => ({
  program,
  isSilent: true,
  install: async (file) => {
    const making = `${program}.${process.pid}.new`;
    try {
      await copyFile(file, making);
      await chmod(making, 0o755);
      await rename(making, program);
    } finally {
      await rm(making, { force: true });
    }
    return true;
  },
});

/** pkexec answers these when the person closes its window or may not do it. */
const refused = [126, 127];
/** The package of the system, which asks for the person's password. */
export const debPackage = (program: string, ask = 'pkexec'): Installer => ({
  program,
  isSilent: false,
  install: (file) =>
    new Promise((resolve, reject) => {
      const child = spawn(ask, ['apt-get', 'install', '-y', file], { stdio: ['ignore', 'ignore', 'pipe'] });
      let said = '';
      child.stderr.setEncoding('utf8').on('data', (text: string) => (said = (said + text).slice(-2000)));
      child.once('error', reject);
      child.once('close', (code) => {
        if (code === 0) resolve(true);
        else if (refused.includes(code ?? 0)) resolve(false);
        else reject(new Error(said.trim().split('\n').at(-1) || `the installer ended with ${code}`));
      });
    }),
});

/** Opens the app once this one has ended: one of them runs at a time, and an AppImage is there only while it does. */
export function openAfter(pid: number, program: string): void {
  const wait = 'while kill -0 "$1" 2>/dev/null; do sleep 0.2; done; exec "$0"';
  spawn('/bin/sh', ['-c', wait, program, String(pid)], { detached: true, stdio: 'ignore', cwd: '/', env: withoutAppImage(process.env) }).unref();
}
