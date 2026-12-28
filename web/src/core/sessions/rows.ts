import type { ListedProject } from '../../../../src/client/connection/protocol.ts';
import { expand } from '../projects/workspace.ts';
import type { ListedSession } from '../../../../src/client/sessions/sessions.ts';
import { pendingWork } from '../../../../src/client/sessions/activity.ts';
import { isSnoozed } from './snooze.ts';

/** What a session is for the person: it asks for something, answered and was not opened since, was seen, had its agent closed, or works. */
export const sessionStatuses = ['needsYou', 'unread', 'idle', 'asleep', 'working'] as const;
export type SessionStatus = (typeof sessionStatuses)[number];

/** A host with what a list needs of it. */
export type RowsHost = { id: string; name: string; /** What it says is old when it does not. */ answers: boolean; sessions: ListedSession[]; projects: ListedProject[]; home?: string };
/** A session as a list shows it. */
export type SessionRow = {
  hostId: string;
  answers: boolean;
  session: ListedSession;
  status: SessionStatus;
  snoozed: boolean;
  /** The folder it is grouped under, and its name; the name is empty for a scratch session, which has no project. */
  base: string;
  project: string;
  /** The project itself, when its folder is one. */
  listed?: ListedProject;
  /** What it is ordered by. */
  sortedAt: number;
};
export const keyOf = ({ hostId, session }: Pick<SessionRow, 'hostId' | 'session'>) => `${hostId}/${session.id}`;
/** In the list: not archived and not put off. */
export const isListed = ({ session, snoozed }: SessionRow) => session.archived === false && snoozed === false;
export const needsPerson = (row: SessionRow) => row.status === 'needsYou' && isListed(row) && row.answers;

export function statusOf(session: ListedSession): SessionStatus {
  const pending = pendingWork(session);
  if (pending !== undefined) return pending === 'waiting' ? 'needsYou' : 'working';
  if (session.seenAt !== null && session.lastActiveAt > session.seenAt) return 'unread';
  return session.live ? 'idle' : 'asleep';
}

const folderName = (path: string) => path.split('/').filter(Boolean).at(-1) ?? path;
export const baseOf = ({ workspace, folder }: ListedSession) => (workspace.kind === 'worktree' ? workspace.base : folder);

/** The name of each folder: its project's, or its own, with the folder above when two would have the same. */
function projectNames(bases: Set<string>, listed: Map<string, ListedProject>): Map<string, string> {
  const nameOf = (base: string) => listed.get(base)?.name ?? folderName(base);
  const names = [...bases].map(nameOf);
  const repeats = (name: string) => names.filter((other) => other === name).length > 1;
  return new Map([...bases].map((base) => [base, repeats(nameOf(base)) ? `${folderName(base.split('/').slice(0, -1).join('/'))}/${nameOf(base)}` : nameOf(base)]));
}

/**
 * The sessions of every host as rows. One that works keeps the place it had when its turn began, or two that work at once would swap places with each event; a new turn begins again.
 */
export function sessionRows() {
  let began = new Map<string, { at: number; working: boolean }>();
  return (hosts: RowsHost[], now: number): SessionRow[] => {
    const next: typeof began = new Map();
    const placeOf = (hostId: string, session: ListedSession, status: SessionStatus): number => {
      const key = `${hostId}/${session.id}`;
      const before = began.get(key);
      if (session.archived || (status !== 'working' && (status !== 'needsYou' || before === undefined))) return session.lastActiveAt;
      const turn = pendingWork(session) === 'working';
      const at = turn && before?.working !== true ? session.lastActiveAt : (before?.at ?? session.lastActiveAt);
      next.set(key, { at, working: turn || (before?.working === true && status === 'needsYou') });
      return at;
    };
    const rows = hosts.flatMap((host) => {
      const projects = new Map(host.projects.map((project) => [expand(project.path, host.home ?? ''), project]));
      const names = projectNames(new Set(host.sessions.filter(({ scratch }) => scratch === false).map(baseOf)), projects);
      return host.sessions.map((session): SessionRow => {
        const status = statusOf(session);
        const base = baseOf(session);
        return { hostId: host.id, answers: host.answers, session, status, snoozed: isSnoozed(session, now), base, project: session.scratch ? '' : names.get(base)!, listed: session.scratch ? undefined : projects.get(base), sortedAt: placeOf(host.id, session, status) };
      });
    });
    began = next;
    return rows;
  };
}
