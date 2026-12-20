import Database from 'better-sqlite3';
import { drizzle } from 'drizzle-orm/better-sqlite3';
import { migrate } from 'drizzle-orm/better-sqlite3/migrator';
import { sqliteBinding } from '../storage/native.ts';

/** `sessions.db`: the sessions service's own file with its own migrations, so no other process migrates or writes the engine's database. */
export function openSessionsDatabase(file: string) {
  const db = drizzle(new Database(file, sqliteBinding));
  // persistent in the file, and before `migrate`: the pragma cannot run inside a transaction, and `migrate` opens one
  db.$client.pragma('journal_mode = WAL');
  migrate(db, { migrationsFolder: `${import.meta.dirname}/migrations` });
  return db;
}

export type SessionsDb = ReturnType<typeof openSessionsDatabase>;
