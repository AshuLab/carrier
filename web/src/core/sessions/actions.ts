import { saver } from '../../../../src/client/base/saver.ts';
import type { HostConnection } from '../../../../src/client/host/host.ts';
import { processesStopped } from './archive.ts';
import type { OwedMarks } from './owed.ts';
import type { ListedSession, SessionsStore } from '../../../../src/client/sessions/sessions.ts';
import { pendingWork } from '../../../../src/client/sessions/activity.ts';

/** What deleting sessions loses: the worktrees that go, and in them the files with changes and the commits that are nowhere else. `processes` end with it. */
export type Losses = { sessions: number; worktrees: number; losing: number; files: number; commits: number; processes: ListedSession['background'] };

/** What the person does to the sessions of a host. Each is shown at once and under the session's id in `changes`, which has why the host refused it. */
export function sessionActions(host: HostConnection, store: SessionsStore, owed: Pick<OwedMarks, 'forget'>) {
  const changes = saver();
  const save = <Reply>(sessionId: string, ask: () => Promise<Reply>) => changes.save(sessionId, ask);
  const seen = (sessionId: string, at: number) => save(sessionId, () => store.mark(sessionId, { seenAt: at }, () => host.ask('seen', { sessionId, at })));

  const archive = (sessionId: string) => save(sessionId, () => store.mark(sessionId, { archived: true }, () => host.ask('archive', { sessionId, archived: true })));

  return {
    changes,
    pin: (sessionId: string, pinned: boolean) => save(sessionId, () => store.mark(sessionId, { pinned }, () => host.ask('pin', { sessionId, pinned }))),
    /** Null brings it back. A time that passed is not sent: it would never leave the list. */
    snooze: async (sessionId: string, until: number | null) => {
      const session = store.find(sessionId);
      if (until !== null && (until <= Date.now() || session === undefined || pendingWork(session) !== undefined)) return undefined;
      return save(sessionId, () => store.mark(sessionId, { snoozedUntil: until }, () => host.ask('snooze', { sessionId, until })));
    },
    markRead: (session: ListedSession) => seen(session.id, session.lastActiveAt),
    markUnread: (sessionId: string) => {
      owed.forget(sessionId);
      return seen(sessionId, 0);
    },
    /** Archives one that has nothing left to do, once the person agrees to stop its processes. Whether it was archived. */
    archive: async (session: ListedSession, confirm: (stops: string[]) => Promise<boolean>): Promise<boolean> => {
      if (session.archived || pendingWork(session) !== undefined) return false;
      const stops = processesStopped(session).map(({ description }) => description);
      return (stops.length === 0 || (await confirm(stops))) && (await archive(session.id)) !== undefined;
    },
    restore: (sessionId: string) => save(sessionId, () => store.mark(sessionId, { archived: false }, () => host.ask('archive', { sessionId, archived: false }))),
    rename: (sessionId: string, title: string) => save(sessionId, () => store.mark(sessionId, { title: title.trim() || null }, () => host.ask('rename', { sessionId, title }))),
    /** What is written in it and not sent; null throws it away. */
    setDraft: (sessionId: string, draft: ListedSession['draft']) => save(sessionId, () => store.mark(sessionId, { draft }, () => host.ask('setDraft', { sessionId, draft: draft ?? null }))),
    regenerateTitle: (sessionId: string) => save(sessionId, () => host.ask('regenerateTitle', { sessionId })),
    /** Ends the turn in progress. */
    stop: (sessionId: string) => save(sessionId, () => host.ask('interrupt', { sessionId })),
    /** Closes its agent; a message wakes it. */
    sleep: (sessionId: string) => save(sessionId, () => host.ask('close', { sessionId })),

    /**
     * What to ask before these are deleted; undefined when nothing has to be asked: a scratch session goes with its folder, and who chose not to be asked is told only of what stops.
     * Rejects when the host cannot say what is lost, and then nothing is deleted.
     */
    losses: async (sessions: ListedSession[], isAsked = true): Promise<Losses | undefined> => {
      const asked = sessions.filter(({ scratch }) => scratch === false);
      if (asked.length === 0 || (isAsked === false && asked.flatMap(processesStopped).length === 0)) return undefined;
      const { sessions: previews } = await host.ask('deletePreview', { sessionIds: asked.map(({ id }) => id) });
      const worktrees = previews.flatMap(({ worktree }) => worktree ?? []);
      const sum = (values: number[]) => values.reduce((all, value) => all + value, 0);
      return {
        sessions: sessions.length, worktrees: worktrees.length, losing: worktrees.filter(({ dirty, unpushed }) => dirty + unpushed > 0).length,
        files: sum(worktrees.map(({ dirty }) => dirty)), commits: sum(worktrees.map(({ unpushed }) => unpushed)), processes: asked.flatMap(processesStopped),
      };
    },
    /** Deletes each; one that is refused does not stop the rest. Answers the ones deleted. */
    remove: async (sessionIds: string[]): Promise<string[]> => {
      const deleted: string[] = [];
      for (const sessionId of sessionIds) if ((await save(sessionId, async () => (await host.ask('delete', { sessionId }), true))) === true) deleted.push(sessionId);
      await store.read();
      return deleted;
    },
  };
}
export type SessionActions = ReturnType<typeof sessionActions>;
