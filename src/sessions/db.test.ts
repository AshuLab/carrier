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

test('the scratch migration is additive: a database from before opens and its sessions read as not scratch', () => {
  const before = join(dir, 'migrations');
  cpSync(join(import.meta.dirname, 'migrations'), before, { recursive: true });
  const journalPath = join(before, 'meta', '_journal.json');
  const journal = JSON.parse(readFileSync(journalPath, 'utf8')) as { entries: { tag: string }[] };
  const last = journal.entries.findIndex((entry) => entry.tag.includes('scratch'));
  expect(last).toBeGreaterThan(0);
  journal.entries = journal.entries.slice(0, last);
  writeFileSync(journalPath, JSON.stringify(journal));
  const file = join(dir, 'sessions.db');
  const old = new Database(file);
  migrate(drizzle(old), { migrationsFolder: before });
  expect(old.prepare('select name from pragma_table_info(\'sessions\')').all()).not.toContainEqual({ name: 'scratch' });
  old.prepare("insert into sessions (id, agent, harness, folder, createdAt, lastActiveAt) values ('s1', 'claude', 'claude', '/work', 1, 2)").run();
  old.close();

  const db = openSessionsDatabase(file);
  expect(db.$client.prepare('select id, folder, scratch from sessions').get()).toEqual({ id: 's1', folder: '/work', scratch: 0 });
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
  const ultimatum = journal.entries.findIndex((entry) => entry.tag.includes('square_ultimatum'));
  expect(ultimatum).toBeGreaterThan(-1);
  journal.entries = journal.entries.slice(0, ultimatum); // it and every later one: a migration applies only when it is newer than the last applied
  writeFileSync(journalPath, JSON.stringify(journal));
  const old = new Database(join(dir, 'old.db'));
  migrate(drizzle(old), { migrationsFolder: before });
  old.close();
  expect(read(join(dir, 'old.db'))).toHaveLength(1);
});

test('the creator mark migration marks every session created before it as told, and leaves the others unmarked', () => {
  const before = join(dir, 'migrations');
  cpSync(join(import.meta.dirname, 'migrations'), before, { recursive: true });
  const journalPath = join(before, 'meta', '_journal.json');
  const journal = JSON.parse(readFileSync(journalPath, 'utf8')) as { entries: { tag: string }[] };
  const markMigration = journal.entries.findIndex((entry) => entry.tag.endsWith('_creator_told'));
  expect(markMigration).toBeGreaterThan(0);
  journal.entries = journal.entries.slice(0, markMigration);
  writeFileSync(journalPath, JSON.stringify(journal));
  const file = join(dir, 'sessions.db');
  const old = new Database(file);
  migrate(drizzle(old), { migrationsFolder: before });
  old.prepare("insert into sessions (id, agent, harness, folder, createdAt, lastActiveAt, createdBySessionId) values ('plain', 'claude', 'claude', '/w', 1, 2, null), ('made', 'claude', 'claude', '/w', 1, 2, 'plain')").run();
  old.close();

  const db = openSessionsDatabase(file);
  expect(db.$client.prepare('select id, creatorTold from sessions order by id').all()).toEqual([{ id: 'made', creatorTold: 1 }, { id: 'plain', creatorTold: 0 }]);
  db.$client.close();
});

test('a database from before sessions went across hosts opens with its sessions as they were, none from elsewhere and none created there', () => {
  const before = join(dir, 'migrations');
  cpSync(join(import.meta.dirname, 'migrations'), before, { recursive: true });
  const journalPath = join(before, 'meta', '_journal.json');
  const journal = JSON.parse(readFileSync(journalPath, 'utf8')) as { entries: { tag: string }[] };
  const added = journal.entries.findIndex((entry) => readFileSync(join(before, `${entry.tag}.sql`), 'utf8').includes('created_elsewhere'));
  expect(added).toBeGreaterThan(0);
  journal.entries = journal.entries.slice(0, added);
  writeFileSync(journalPath, JSON.stringify(journal));
  const file = join(dir, 'sessions.db');
  const old = new Database(file);
  migrate(drizzle(old), { migrationsFolder: before });
  old.prepare("insert into sessions (id, agent, harness, folder, title, createdAt, lastActiveAt, createdBySessionId) values ('made', 'claude', 'claude', '/w', 'Docs', 1, 2, 'plain')").run();
  const was = old.prepare('select * from sessions').get() as object;
  old.close();

  const db = openSessionsDatabase(file);
  expect(db.$client.prepare('select * from sessions').all()).toEqual([{ ...was, originServerId: null, originSessionId: null, originRequestId: null, originEnd: null, isPersonAway: 0 }]);
  expect(db.$client.prepare('select * from created_elsewhere').all()).toEqual([]);
  db.$client.close();
});
