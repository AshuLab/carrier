import { randomBytes, randomUUID } from 'node:crypto';
import { closeSync, openSync, readFileSync, renameSync, rmSync, writeFileSync, writeSync } from 'node:fs';

const tokenPattern = /^[0-9a-f]{64}$/;
const idPattern = /^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$/;

/**
 * The value in `file`, created there (mode 0600, never overwritten) when it is not. A file that holds something else is an error and is left alone:
 * replacing a token someone is using, or a server's id, in silence would be worse than refusing to start.
 */
function readOrCreate(file: string, make: () => string, valid: RegExp): string {
  const read = () => {
    try {
      const value = readFileSync(file, 'utf8').trim();
      if (valid.test(value) === false) throw new Error(`${file} does not hold a valid value; delete it to have a new one made`);
      return value;
    } catch (error) {
      if ((error as NodeJS.ErrnoException).code === 'ENOENT') return null;
      throw error;
    }
  };
  const existing = read();
  if (existing !== null) return existing;
  const value = make();
  try {
    const fd = openSync(file, 'wx', 0o600);
    try {
      writeSync(fd, `${value}\n`);
    } finally {
      closeSync(fd);
    }
    return value;
  } catch (error) {
    if ((error as NodeJS.ErrnoException).code !== 'EEXIST') throw error;
    return read() ?? value; // another process made it first
  }
}

/** The token a client presents to the front door: 256 random bits. */
export const serverToken = (file: string) => readOrCreate(file, () => randomBytes(32).toString('hex'), tokenPattern);

/**
 * Puts a new token in the file, on the person's word: every device that used the old one is out. The file is replaced whole, so a server that reads it finds one token or the other.
 * This is also the way out of a file that holds something else.
 */
export function renewServerToken(file: string): void {
  const temporary = `${file}.${process.pid}.tmp`;
  try {
    writeFileSync(temporary, `${randomBytes(32).toString('hex')}\n`, { mode: 0o600 });
    renameSync(temporary, file);
  } finally {
    rmSync(temporary, { force: true });
  }
}

/** The server's own id: stable across restarts, so a client can tell servers apart and keep what it read from each one apart. */
export const serverId = (file: string) => readOrCreate(file, randomUUID, idPattern);

/** The server's id as `file` has it, or null when the server never ran here (nothing is created): what a client of the sessions service reads to tell that two hosts are one server. */
export function readServerId(file: string): string | null {
  try {
    const value = readFileSync(file, 'utf8').trim();
    return idPattern.test(value) ? value : null;
  } catch (error) {
    if ((error as NodeJS.ErrnoException).code === 'ENOENT') return null;
    throw error;
  }
}
