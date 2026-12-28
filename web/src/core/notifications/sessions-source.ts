import type { ListedSession } from '../../../../src/client/sessions/sessions.ts';
import { pendingWork } from '../../../../src/client/sessions/activity.ts';
import { isSnoozed } from '../sessions/snooze.ts';
import type { Notice, Reading, SessionRef, Waiting } from './notices.ts';

type Session = Pick<ListedSession, 'id' | 'title' | 'state' | 'live' | 'archived' | 'snoozedUntil' | 'preparation' | 'lastOutcome' | 'children' | 'turn' | 'background'>;
/** A host as it stands now: its list, whether it answers and whether the person muted it. */
export type HostSessions = { hostId: string; answers: boolean; muted: boolean; sessions?: Session[] };

/** More than this of a kind from one host at once are said as one. */
const ONE_BY_ONE = 3;

function stateOf(session: Session): 'working' | 'waiting' | 'idle' {
  const pending = pendingWork(session);
  return pending === 'waiting' ? 'waiting' : pending === undefined ? 'idle' : 'working';
}
const failureOf = (session: Session) => (stateOf(session) !== 'idle' ? undefined : session.preparation === 'failed' ? 'preparation' : session.lastOutcome === 'error' ? 'turn' : undefined);
const childrenWaiting = ({ children }: Session) => children.filter(({ needsPerson }) => needsPerson).length;

function newsOf(session: Session, was: Session, ref: SessionRef): Notice | undefined {
  const { title } = session;
  const why = failureOf(session);
  if (why !== undefined) return failureOf(was) === undefined ? { kind: 'chatFailed', session: ref, title, why } : undefined;
  if (stateOf(was) === 'working' && stateOf(session) === 'waiting') return { kind: 'chatNeedsAttention', session: ref, title, child: false };
  if (stateOf(was) === 'working' && stateOf(session) === 'idle') return { kind: 'chatDone', session: ref, title };
  return childrenWaiting(session) > childrenWaiting(was) ? { kind: 'chatNeedsAttention', session: ref, title, child: true } : undefined;
}
/** Puts together the ones of a kind and a host that are too many. */
export function grouped(notices: Notice[]): Notice[] {
  const groupOf = (notice: Notice) => ('session' in notice && notice.kind !== 'chatFailed' ? `${notice.kind} ${notice.session.hostId}` : undefined);
  return notices.flatMap((notice): Notice[] => {
    const all = notices.filter((other) => groupOf(other) === groupOf(notice));
    if (groupOf(notice) === undefined || all.length <= ONE_BY_ONE || 'session' in notice === false || notice.kind === 'chatFailed') return [notice];
    return all[0] === notice ? [{ kind: notice.kind, several: all.length, hostId: notice.session.hostId }] : [];
  });
}

/**
 * What the sessions of every host say. The first list of a host is only where to start from.
 * Each has its own memory: one that does not answer keeps its last list and counts nothing meanwhile, and its next list is compared with that one. A muted one is followed and says nothing.
 */
export function sessionsSource() {
  let memory = new Map<string, Session[]>();
  return (hosts: HostSessions[], now = Date.now()): Reading => {
    const news: Notice[] = [];
    const waiting: Waiting[] = [];
    const next = new Map<string, Session[]>();
    for (const { hostId, answers, muted, sessions } of hosts) {
      const before = memory.get(hostId);
      const listed = answers ? (sessions ?? before) : before;
      if (listed === undefined) continue;
      next.set(hostId, listed);
      if (answers === false || muted) continue;
      const ref = (session: Session): SessionRef => ({ hostId, sessionId: session.id });
      const was = new Map(before?.map((session) => [session.id, session]));
      news.push(...listed.flatMap((session) => (session.archived || was.has(session.id) === false ? [] : (newsOf(session, was.get(session.id)!, ref(session)) ?? []))));
      for (const session of listed) {
        if (session.archived || isSnoozed(session, now)) continue;
        const { title } = session;
        const asks = stateOf(session) === 'waiting';
        const children = childrenWaiting(session);
        if (asks) waiting.push({ key: `session ${hostId}/${session.id}`, weight: 1, notice: { kind: 'chatNeedsAttention', session: ref(session), title, child: false } });
        // one that waits and has children that wait is said once
        if (children > 0) waiting.push({ key: `children ${hostId}/${session.id}`, weight: children, ...(asks === false && { notice: { kind: 'chatNeedsAttention', session: ref(session), title, child: true } }) });
      }
    }
    memory = next;
    return { news: grouped(news), waiting, keeping: hosts.flatMap(({ hostId, answers, muted }) => (answers || muted ? [] : [`session ${hostId}/`, `children ${hostId}/`])) };
  };
}
