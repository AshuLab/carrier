import { existsSync } from 'node:fs';
import { homedir } from 'node:os';
import { join } from 'node:path';
import Database from 'better-sqlite3';
import { createScopedLogger } from '@ashulab/universal-logger';
import { sqliteBinding } from '../storage/native.ts';
import { protoFields } from '../usage/agy.ts';
import type { ChatEvent } from './runner.ts';

const log = createScopedLogger('sessions');

/** agy's type of a step that is an error, in the `steps` table of a conversation. */
const ERROR_STEP = 17;

/** The last step of a conversation: its place, and what it holds when it is an error. */
export type AgyStep = { index: number; error?: Uint8Array };

/** The last step agy saved of a conversation, read from its own database; undefined when it cannot be read. Never throws: a turn does not depend on it. */
export function lastAgyStep(nativeId: string, home = homedir()): AgyStep | undefined {
  if (!/^[\w-]+$/.test(nativeId)) return undefined;
  const file = join(home, '.gemini', 'antigravity-cli', 'conversations', `${nativeId}.db`);
  if (!existsSync(file)) return undefined;
  try {
    const db = new Database(file, { readonly: true, fileMustExist: true, ...sqliteBinding });
    try {
      db.pragma('busy_timeout = 100');
      const row = db.prepare(`select idx, case when step_type = ${ERROR_STEP} then step_payload end as payload from steps order by idx desc limit 1`).get() as { idx: number; payload: Uint8Array | null } | undefined;
      return row === undefined ? undefined : { index: row.idx, ...(row.payload !== null && { error: row.payload }) };
    } finally {
      db.close();
    }
  } catch (error) {
    log.warn('the last step of an agy conversation could not be read', { error: String(error) });
    return undefined;
  }
}

/** What an error step says: agy's sentence for the person, else the technical one, and whether the account ran out (a rate limit agy retries is not that). */
export function agyErrorOf(payload: Uint8Array): Extract<ChatEvent, { kind: 'error' }> {
  let said: string | undefined;
  try {
    const nested = (bytes: Uint8Array, key: number) => protoFields(bytes).get(key)?.find((value): value is Uint8Array => value instanceof Uint8Array && value.length > 0);
    const outer = nested(payload, 24);
    const inner = outer && nested(outer, 3);
    const words = inner && (nested(inner, 1) ?? nested(inner, 2));
    said = words && new TextDecoder().decode(words).trim();
  } catch {
    // a newer agy may store it in another shape: the error is told without its words
  }
  const all = new TextDecoder().decode(payload);
  const text = said || 'Antigravity ended the turn with an error';
  if (!/\b(QUOTA_EXHAUSTED|INSUFFICIENT_G1_CREDITS_BALANCE)\b/.test(all)) return { kind: 'error', text };
  const resetsAt = Date.parse(/\bquotaResetTimeStamp"?\s*:\s*"?([^\s\]",}]+)/.exec(all)?.[1] ?? '');
  const resetText = /\bResets in (?:\d+(?:\.\d+)?[hms])+/.exec(all)?.[0];
  return { kind: 'error', text, reason: 'usage_limit', ...(Number.isFinite(resetsAt) ? { resetsAt } : resetText !== undefined && { resetText }) };
}
