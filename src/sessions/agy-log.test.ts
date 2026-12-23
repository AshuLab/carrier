import { mkdirSync, mkdtempSync, rmSync } from 'node:fs';
import { tmpdir } from 'node:os';
import { join } from 'node:path';
import Database from 'better-sqlite3';
import { afterEach, beforeEach, expect, test } from 'vitest';
import { agyErrorOf, lastAgyStep } from './agy-log.ts';

let home: string;
beforeEach(() => void (home = mkdtempSync(join(tmpdir(), 'al-'))));
afterEach(() => rmSync(home, { recursive: true, force: true }));

/** One field of a protobuf message that holds bytes. */
const field = (key: number, value: Uint8Array | string): Buffer => {
  const bytes = Buffer.from(value);
  const varint = (n: number): number[] => (n < 128 ? [n] : [(n & 127) | 128, ...varint(n >> 7)]);
  return Buffer.concat([Buffer.from([...varint(key * 8 + 2), ...varint(bytes.length)]), bytes]);
};
/** An error step as agy 1.6.3 saves it: the sentence for the person, the technical one and the body of the answer. */
const step = (said: string, technical: string, body = '') => field(24, field(3, Buffer.concat([field(1, said), field(2, technical), field(5, body)])));

test('an account that ran out is a usage limit, with its reset when agy says one', () => {
  const said = 'Your AI credits balance is too low to continue.';
  expect(agyErrorOf(step(said, 'RESOURCE_EXHAUSTED (code 429)', '{"reason": "INSUFFICIENT_G1_CREDITS_BALANCE"}'))).toEqual({ kind: 'error', text: said, reason: 'usage_limit' });
  expect(agyErrorOf(step('Quota', 'x', '{"reason": "QUOTA_EXHAUSTED", "quotaResetTimeStamp": "2026-12-24T00:00:00Z"}'))).toMatchObject({ resetsAt: Date.UTC(2026, 11, 24) });
  expect(agyErrorOf(step('Quota', 'Resets in 4m42s.', '{"reason": "QUOTA_EXHAUSTED"}'))).toMatchObject({ resetText: 'Resets in 4m42s' });
});

test('any other error is told in its words and claims no limit, and one that cannot be read is still an error', () => {
  expect(agyErrorOf(step('There was a network issue.', 'unexpected EOF'))).toEqual({ kind: 'error', text: 'There was a network issue.' });
  expect(agyErrorOf(step('', 'RESOURCE_EXHAUSTED (code 429): slow down'))).toEqual({ kind: 'error', text: 'RESOURCE_EXHAUSTED (code 429): slow down' });
  expect(agyErrorOf(new Uint8Array([255]))).toEqual({ kind: 'error', text: 'Antigravity ended the turn with an error' });
});

test('the last step of a conversation is read from its database, and none is found for one that is not there', () => {
  const folder = join(home, '.gemini', 'antigravity-cli', 'conversations');
  mkdirSync(folder, { recursive: true });
  const db = new Database(join(folder, 'c-1.db'));
  db.exec('create table steps (idx integer primary key, step_type integer, step_payload blob)');
  const add = db.prepare('insert into steps values (?, ?, ?)');
  add.run(3, 17, Buffer.from('bad'));
  expect(lastAgyStep('c-1', home)).toEqual({ index: 3, error: Buffer.from('bad') });
  add.run(4, 15, Buffer.from('an answer'));
  expect(lastAgyStep('c-1', home)).toEqual({ index: 4 });
  db.close();
  expect(lastAgyStep('c-2', home)).toBeUndefined();
  expect(lastAgyStep('../c-1', home)).toBeUndefined();
});
