import { chmodSync, mkdirSync } from 'node:fs';
import { join } from 'node:path';
import Database from 'better-sqlite3';
import { sqliteBinding } from './native.ts';

export type Lock = { ok: true; release: () => void } | { ok: false };

// The lock is an exclusive SQLite transaction on a file in the engine's state folder, held for the life of
// the process. The OS drops it when the process dies, so a crash never leaves it stuck.
export function acquireLock(stateDir: string): Lock {
  mkdirSync(stateDir, { recursive: true });
  chmodSync(stateDir, 0o700); // the database, the control socket and the lock in here are for the user only, also when the folder already existed with a looser mode
  // timeout 0: no waiting, a held lock fails immediately with SQLITE_BUSY.
  const db = new Database(join(stateDir, 'carrier.lock'), { timeout: 0, ...sqliteBinding });
  try {
    db.exec('BEGIN EXCLUSIVE');
  } catch (error) {
    db.close();
    if (error instanceof Error && 'code' in error && error.code === 'SQLITE_BUSY') return { ok: false };
    throw error;
  }
  return { ok: true, release: () => db.close() };
}
