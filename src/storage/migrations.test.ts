import { cpSync, mkdtempSync, readFileSync, rmSync, writeFileSync } from 'node:fs';
import { tmpdir } from 'node:os';
import { join } from 'node:path';
import Database from 'better-sqlite3';
import { drizzle } from 'drizzle-orm/better-sqlite3';
import { migrate } from 'drizzle-orm/better-sqlite3/migrator';
import { afterEach, beforeEach, expect, test } from 'vitest';
import { openDatabase } from './db.ts';
import { executions } from './executions.ts';
import { epics } from './schema.ts';

let dir: string;
beforeEach(() => {
  dir = mkdtempSync(join(tmpdir(), 'carrier-'));
});
afterEach(() => {
  rmSync(dir, { recursive: true, force: true });
});

test('the engine database is opened in WAL, so a reader never waits on a commit or is refused by it', () => {
  const db = openDatabase(join(dir, 'carrier.db'));
  expect(db.$client.pragma('journal_mode', { simple: true })).toBe('wal');
  db.$client.close();
});

test('applies the Drizzle Kit migration to a temp SQLite file and reads a row back', () => {
  const sqlite = new Database(join(dir, 'test.db'));
  const db = drizzle(sqlite);
  migrate(db, { migrationsFolder: join(import.meta.dirname, 'migrations') });

  db.insert(epics).values({ repo: 'AshuLab/carrier', issue: 3 }).run();

  expect(db.select().from(epics).all()).toEqual([{ id: 1, repo: 'AshuLab/carrier', issue: 3, status: 'queued', queuedAt: 0, startedAt: null, config: null, cancelReason: null, cancelKind: null, labelPending: false, stage: null, stageStartedAt: null, workspace: null, lastActivityAt: null, lastError: null, round: null, prNumber: null, prHeadSha: null, pr: null, reviewedSha: null, leadRound: null, approvedSha: null, verification: null, observationsPassAt: null, needsHumanReason: null, needsHumanKind: null, needsHumanCode: null, needsHumanParams: null, needsHumanOptions: null, title: null, labels: null, branch: null, removedFrom: null, removedReason: null, finishedAt: null, cleanedAt: null, authorOption: null, reviewerOption: null, recoveries: 0, resumeStage: null, roundLimit: null, resumeAt: null, quotaBackAt: null, waitAsked: false, autoResumes: 0, headRepeats: 0, unansweredObservations: null, unansweredReason: null, retryAt: null, dismissedAt: null }]);
  sqlite.close();
});

test('the executions migration applies to a database that already holds executions: their new columns are null', () => {
  // The migrations up to the one before the agent columns, as a database of an older version has them.
  const full = join(import.meta.dirname, 'migrations');
  const old = join(dir, 'old');
  cpSync(full, old, { recursive: true });
  const journal = JSON.parse(readFileSync(join(full, 'meta', '_journal.json'), 'utf8')) as { entries: { tag: string }[] };
  const index = journal.entries.findIndex((e) => e.tag.startsWith('0009_'));
  writeFileSync(join(old, 'meta', '_journal.json'), JSON.stringify({ ...journal, entries: journal.entries.slice(0, index) }));

  const sqlite = new Database(join(dir, 'old.db'));
  const db = drizzle(sqlite);
  migrate(db, { migrationsFolder: old });
  sqlite.exec(`INSERT INTO epics (repo, issue) VALUES ('AshuLab/carrier', 3);
    INSERT INTO executions (executionId, epicId, stage, status, sessionId, resultPath, startedAt) VALUES ('e1', 1, 'ship', 'finished', 's1', '/r.json', 5)`);

  migrate(db, { migrationsFolder: full });
  expect(db.select().from(executions).all()).toEqual([
    { executionId: 'e1', epicId: 1, stage: 'ship', status: 'finished', sessionId: 's1', error: null, harness: null, model: null, provider: null, option: null, configDir: null, workspace: null, reviewer: null, round: null, headSha: null, resultPath: '/r.json', startedAt: 5, finishedAt: null, failureKind: null, failureDetail: null, exitCode: null, signal: null, hostFreeMemMb: null, hostLoad: null, usage: null },
  ]);
  sqlite.close();
});

test('the review threads migration clears the cached pull request block of finished epics only', () => {
  const sqlite = new Database(join(dir, 'threads-clear.db'));
  const db = drizzle(sqlite);
  const sql = readFileSync(join(import.meta.dirname, 'migrations', '0014_perfect_marten_broadcloak.sql'), 'utf8');
  migrate(db, { migrationsFolder: join(import.meta.dirname, 'migrations') });
  sqlite.exec("DELETE FROM `epic_review_threads`");
  sqlite.exec("INSERT INTO `epics` (`repo`, `issue`, `status`, `pr`) VALUES ('o/r', 1, 'merged', '{}'), ('o/r', 2, 'running', '{}'), ('o/r', 3, 'ready_for_test', '{}')");
  sqlite.exec(sql.slice(sql.indexOf('UPDATE')));
  expect(sqlite.prepare('SELECT issue, pr FROM epics ORDER BY issue').all()).toEqual([{ issue: 1, pr: null }, { issue: 2, pr: '{}' }, { issue: 3, pr: '{}' }]);
  sqlite.close();
});
