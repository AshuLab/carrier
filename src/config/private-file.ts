import { mkdirSync, renameSync, rmSync, writeFileSync } from 'node:fs';
import { dirname } from 'node:path';

export const privateFolder = (path: string) => void mkdirSync(dirname(path), { recursive: true, mode: 0o700 });

/** Writes a file only the user reads, whole or not at all. */
export function writePrivate(path: string, text: string): void {
  privateFolder(path);
  const temporary = `${path}.${process.pid}.tmp`;
  try {
    writeFileSync(temporary, text, { mode: 0o600 });
    renameSync(temporary, path);
  } finally {
    rmSync(temporary, { force: true });
  }
}
