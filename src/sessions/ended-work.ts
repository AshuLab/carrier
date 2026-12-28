import { and, asc, eq, or, sql } from 'drizzle-orm';
import type { SessionsDb } from './db.ts';
import { chatEvents } from './schema.ts';

/** What Clear can hide of one session; the oldest go first. */
const MOST_CLEARED = 2_000;

/** The processes that ended in a session and the start and end of each subagent, oldest first: what a client that holds only the end of a transcript cannot count. The progress of a subagent is left out, which is almost all of its events. */
export const endedWorkEvents = (db: SessionsDb, sessionId: string) =>
  db.select({ id: chatEvents.id, at: chatEvents.at, kind: chatEvents.kind, data: chatEvents.data }).from(chatEvents)
    .where(and(eq(chatEvents.sessionId, sessionId), or(eq(chatEvents.kind, 'process'), and(eq(chatEvents.kind, 'task'), sql`json_extract(${chatEvents.data}, '$.state') <> 'progress'`))))
    .orderBy(asc(chatEvents.id)).all()
    .map(({ id, at, kind, data }) => ({ id, at, kind, ...data }));

export const withCleared = (cleared: string[] | null, ids: string[]) => [...new Set([...(cleared ?? []), ...ids])].slice(-MOST_CLEARED);
