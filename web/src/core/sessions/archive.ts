import type { ListedSession } from '../../../../src/client/sessions/sessions.ts';
import { pendingWork } from '../../../../src/client/sessions/activity.ts';

const DAY = 86_400_000;

/** The processes that end if the session is archived or deleted, which the person is asked about. A scratch session never asks. */
export const processesStopped = (session: ListedSession) => (session.scratch || pendingWork(session) !== undefined ? [] : session.background.filter(({ agentWork }) => agentWork === false));

/** What the Archive says of a session: it is kept for its unsaved work, or the days until it is deleted (0 is soon); undefined when it stays for no reason. */
export function archiveNote(session: Pick<ListedSession, 'kept' | 'scratch' | 'deleteAt'>, now: number): { kept: true } | { deletedIn: number } | undefined {
  if (session.kept && session.scratch === false) return { kept: true };
  return typeof session.deleteAt === 'number' ? { deletedIn: Math.max(0, Math.ceil((session.deleteAt - now) / DAY)) } : undefined;
}
