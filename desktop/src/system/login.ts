import { existsSync, mkdirSync, rmSync, writeFileSync } from 'node:fs';
import { homedir } from 'node:os';
import { dirname, join } from 'node:path';

const quoted = (path: string) => `"${path.replace(/["`$\\]/g, '\\$&').replaceAll('%', '%%')}"`;

/** Opening at login on Linux, where Electron does nothing: a file in the person's autostart folder. */
export function autostart(program: string, folder = process.env.XDG_CONFIG_HOME || join(homedir(), '.config')) {
  const path = join(folder, 'autostart', 'carrier.desktop');
  return {
    read: () => existsSync(path),
    set: (on: boolean) => {
      if (on === false) return rmSync(path, { force: true });
      mkdirSync(dirname(path), { recursive: true });
      writeFileSync(path, `[Desktop Entry]\nType=Application\nName=Carrier\nExec=${quoted(program)}\n`);
    },
  };
}
