import { cpSync, mkdtempSync, readFileSync, rmSync, writeFileSync } from 'node:fs';
import { tmpdir } from 'node:os';
import { join } from 'node:path';
import Database from 'better-sqlite3';
import { drizzle } from 'drizzle-orm/better-sqlite3';
import { migrate } from 'drizzle-orm/better-sqlite3/migrator';
import { afterEach, beforeEach, expect, test } from 'vitest';
import { openSessionsDatabase } from './db.ts';

let dir: string;
beforeEach(() => void (dir = mkdtempSync(join(tmpdir(), 'db-'))));
afterEach(() => rmSync(dir, { recursive: true, force: true }));

test('the worktree migration leaves every existing session a folder session', () => {
  // the database as it was before the worktree columns: only the first three migrations applied
  const before = join(dir, 'migrations');
  cpSync(join(import.meta.dirname, 'migrations'), before, { recursive: true });
  const journalPath = join(before, 'meta', '_journal.json');
  const journal = JSON.parse(readFileSync(journalPath, 'utf8')) as { entries: { tag: string }[] };
  expect(journal.entries.length).toBeGreaterThan(3);
  journal.entries = journal.entries.slice(0, 3);
  writeFileSync(journalPath, JSON.stringify(journal));
  const file = join(dir, 'sessions.db');
  const old = new Database(file);
  migrate(drizzle(old), { migrationsFolder: before });
  old.prepare("insert into sessions (id, agent, harness, folder, createdAt, lastActiveAt) values ('s1', 'claude', 'claude', '/work', 1, 2)").run();
  old.close();

  const db = openSessionsDatabase(file);
  const row = db.$client.prepare('select * from sessions').get();
  expect(row).toMatchObject({ id: 's1', folder: '/work', workspaceKind: 'folder', worktreeBranch: null, worktreeFrom: null, worktreeBase: null, worktreePath: null });
  db.$client.close();
});

test('the sessions database is opened in WAL', () => {
  const db = openSessionsDatabase(join(dir, 'sessions.db'));
  expect(db.$client.pragma('journal_mode', { simple: true })).toBe('wal');
  db.$client.close();
});

test('the turn migration gives every existing turn its session\'s harness, agent and native id', () => {
  // the database as it was before the turns kept them: every migration before theirs applied
  const before = join(dir, 'migrations');
  cpSync(join(import.meta.dirname, 'migrations'), before, { recursive: true });
  const journalPath = join(before, 'meta', '_journal.json');
  const journal = JSON.parse(readFileSync(journalPath, 'utf8')) as { entries: { tag: string }[] };
  const turnMigration = journal.entries.findIndex((entry) => entry.tag.startsWith('0007_'));
  expect(turnMigration).toBeGreaterThan(0);
  journal.entries = journal.entries.slice(0, turnMigration);
  writeFileSync(journalPath, JSON.stringify(journal));
  const file = join(dir, 'sessions.db');
  const old = new Database(file);
  migrate(drizzle(old), { migrationsFolder: before });
  old.prepare("insert into sessions (id, agent, harness, folder, nativeId, createdAt, lastActiveAt) values ('s1', 'coder', 'codex', '/work', 'N1', 1, 2), ('s2', 'claude', 'claude', '/work', null, 1, 2)").run();
  old.prepare("insert into chat_turns (sessionId, startedAt, outcome, durationMs, toolCalls) values ('s1', 5, 'ok', 1, 0), ('s1', 6, 'ok', 1, 0), ('s2', 7, 'ok', 1, 0)").run();
  old.close();

  const db = openSessionsDatabase(file);
  const rows = db.$client.prepare('select sessionId, harness, agent, nativeId from chat_turns order by id').all();
  expect(rows).toEqual([
    { sessionId: 's1', harness: 'codex', agent: 'coder', nativeId: 'N1' },
    { sessionId: 's1', harness: 'codex', agent: 'coder', nativeId: 'N1' },
    { sessionId: 's2', harness: 'claude', agent: 'claude', nativeId: null },
  ]);
  db.$client.close();
});

test('the delegation migration adds the parent and the request id to the sessions, which a parent\'s children share only once per request id', () => {
  const db = openSessionsDatabase(join(dir, 'sessions.db'));
  const insert = db.$client.prepare('insert into sessions (id, agent, harness, folder, createdAt, lastActiveAt, parentSessionId, delegationRequestId) values (?, \'a\', \'claude\', \'/w\', 1, 1, ?, ?)');
  insert.run('p', null, null);
  insert.run('p2', null, null);
  insert.run('c1', 'p', 'r1');
  insert.run('c2', 'p', 'r2');
  insert.run('c3', 'p', null); // no request id, as many as it likes
  insert.run('c4', 'p', null);
  insert.run('c5', 'p2', 'r1'); // another parent's request
  expect(() => insert.run('c6', 'p', 'r1')).toThrow(/UNIQUE/);
  expect(() => insert.run('c7', 'ghost', null)).toThrow(/FOREIGN KEY/);
  db.$client.close();
});

test('the project size cache is a table of the sessions database, one row a project, and it is made again in a database that lost it', () => {
  const file = join(dir, 'sessions.db');
  const first = openSessionsDatabase(file);
  const upsert = first.$client.prepare('insert into project_sizes (folder, bytes, parts, measuredAt) values (?, ?, ?, ?) on conflict(folder) do update set bytes = excluded.bytes, parts = excluded.parts, measuredAt = excluded.measuredAt');
  upsert.run('/p/app', 10_000_000_000, '{"/p/app":10000000000}', 1);
  upsert.run('/p/app', 12_000_000_000, '{"/p/app":12000000000}', 2);
  expect(first.$client.prepare('select * from project_sizes').all()).toEqual([{ folder: '/p/app', bytes: 12_000_000_000, parts: '{"/p/app":12000000000}', measuredAt: 2 }]);
  first.$client.close();
  rmSync(file);
  const again = openSessionsDatabase(file);
  expect(again.$client.prepare('select count(*) as n from project_sizes').get()).toEqual({ n: 0 });
  again.$client.close();
});

test('the database has one identity, kept when it is opened again, different for another file, and a database from before it gets one', () => {
  const read = (file: string) => {
    const db = openSessionsDatabase(file);
    const ids = db.$client.prepare('select id from database_identity').all() as { id: string }[];
    db.$client.close();
    return ids;
  };
  const [first] = read(join(dir, 'sessions.db'));
  expect(first!.id).toMatch(/^[0-9a-f]{32}$/);
  expect(read(join(dir, 'sessions.db'))).toEqual([first]);
  expect(read(join(dir, 'other.db'))).not.toEqual([first]);

  // the database as it was before the identity: every migration before its own applied
  const before = join(dir, 'migrations');
  cpSync(join(import.meta.dirname, 'migrations'), before, { recursive: true });
  const journalPath = join(before, 'meta', '_journal.json');
  const journal = JSON.parse(readFileSync(journalPath, 'utf8')) as { entries: { tag: string }[] };
  journal.entries = journal.entries.filter((entry) => entry.tag.includes('square_ultimatum') === false);
  writeFileSync(journalPath, JSON.stringify(journal));
  const old = new Database(join(dir, 'old.db'));
  migrate(drizzle(old), { migrationsFolder: before });
  old.close();
  expect(read(join(dir, 'old.db'))).toHaveLength(1);
});
