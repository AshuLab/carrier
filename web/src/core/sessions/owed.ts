import { Refused } from '../../../../src/client/connection/service.ts';
import type { HostConnection } from '../../../../src/client/host/host.ts';
import type { ListedSession, SessionsStore } from '../../../../src/client/sessions/sessions.ts';
import { pendingWork } from '../../../../src/client/sessions/activity.ts';

type Owed = { sessionId: string; at: number };

/**
 * What was read and the host does not know: the session that is looked at once its turn ended, the one that is left whatever it does, and one that works and was never marked, so that its
 * answer is new when it ends.
 */
export function seenToSend(sessions: ListedSession[], { looking, leaving }: { looking?: string; leaving?: string }, sent: ReadonlyMap<string, number>): Owed[] {
  return sessions.flatMap((session) => {
    const { id, seenAt, lastActiveAt: at } = session;
    if ((sent.get(id) ?? -1) >= at) return [];
    const behind = seenAt === null || seenAt < at;
    const resting = pendingWork(session) === undefined;
    const owes = id === leaving ? behind : id === looking ? behind && resting : seenAt === null && resting === false;
    return owes ? [{ sessionId: id, at }] : [];
  });
}

/** Tells the host what it is owed with nobody asking: what was seen, and the snoozes that ended before their time because their session works, waits or was archived. One request at a time. */
export function owedMarks(host: HostConnection, store: SessionsStore) {
  const sent = new Map<string, number>();
  const woken = new Map<string, number>();
  let looking: string | undefined;
  let sending = Promise.resolve();
  let unsubscribe: (() => void) | undefined;

  const send = (memory: Map<string, number>, { sessionId, at }: Owed, ask: () => Promise<unknown>) => {
    memory.set(sessionId, at);
    sending = sending.then(ask).then(() => {}, (error: unknown) => {
      if (error instanceof Refused === false && memory.get(sessionId) === at) memory.delete(sessionId); // it was not reached: asked again with its next list
    });
  };
  const settle = (leaving?: string) => {
    const { sessions, archived } = store.state();
    for (const { sessionId, at } of seenToSend(sessions, { looking, leaving }, sent)) {
      send(sent, { sessionId, at }, () => store.mark(sessionId, { seenAt: at }, () => host.ask('seen', { sessionId, at })));
    }
    for (const { id: sessionId, snoozedUntil: at } of [...sessions.filter((session) => pendingWork(session) !== undefined), ...archived]) {
      if (at !== null && at > Date.now() && woken.get(sessionId) !== at) send(woken, { sessionId, at }, () => store.mark(sessionId, { snoozedUntil: null }, () => host.ask('snooze', { sessionId, until: null })));
    }
  };
  return {
    start: () => void (unsubscribe ??= store.subscribe(() => settle())),
    stop: () => {
      unsubscribe?.();
      unsubscribe = undefined;
    },
    /** The person marked it as unread: it is owed again when it is looked at. */
    forget: (sessionId: string) => void sent.delete(sessionId),
    /** The session on screen; undefined when none is, or nobody looks at the page. */
    look: (sessionId?: string) => {
      if (sessionId === looking) return;
      const leaving = looking;
      looking = sessionId;
      settle(leaving);
    },
  };
}
export type OwedMarks = ReturnType<typeof owedMarks>;
