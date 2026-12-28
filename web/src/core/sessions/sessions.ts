import type { SessionsReplies } from '../../connection/protocol.ts';
import { Refused } from '../../connection/service.ts';
import type { HostConnection } from '../host/host.ts';
import type { HostCopies } from '../base/copies.ts';
import { oneAtATime, store } from '../base/store.ts';

/** A session as the list has it. */
export type ListedSession = SessionsReplies['list']['sessions'][number];
/** `sessions` are the ones in use and `archived` the others. `calls` are the voice calls, archived or not: they are in no list, count, notice or picker. `refused` is why the last read was not answered with the lists; what was read before stays. */
export type SessionsState = { loaded: boolean; sessions: ListedSession[]; archived: ListedSession[]; calls: ListedSession[]; drafts: NewSessionDraft[]; refused?: Refused };
/** A new session that was written and not sent, kept on the host. */
export type NewSessionDraft = SessionsReplies['list']['newDrafts'][number];
/** What the person changes of a session, shown before the host says it. */
export type SessionMark = Partial<Pick<ListedSession, 'archived' | 'pinned' | 'snoozedUntil' | 'seenAt' | 'title' | 'draft'>>;

/** The name of the copy of the lists, which no session has. */
const LISTS = 'lists';

/** The sessions lists as the host last said them, or as they were kept from the last time, read again each time it says that they changed, with what the person did meanwhile on top. */
export function sessionsStore(host: HostConnection, copies?: HostCopies) {
  const { state, set, subscribe } = store<SessionsState>({ loaded: false, sessions: [], archived: [], calls: [], drafts: [] });
  let said: Pick<SessionsState, 'sessions' | 'archived'> = { sessions: [], archived: [] };
  let marks: { sessionId: string; mark: SessionMark; kept: boolean }[] = [];
  let unfollow: (() => void) | undefined;

  const shown = () => {
    const marked = (session: ListedSession) => marks.filter(({ sessionId }) => sessionId === session.id).reduce((all, { mark }) => ({ ...all, ...mark }), session);
    const listed = (all: ListedSession[]) => all.filter(({ call }) => call !== true).map(marked);
    return { sessions: listed(said.sessions), archived: listed(said.archived), calls: [...said.sessions, ...said.archived].filter(({ call }) => call).map(marked) };
  };
  const read = oneAtATime(async () => {
    const before = marks.filter(({ kept }) => kept); // the lists that are read now have these
    try {
      const [{ sessions, newDrafts }, { sessions: archived }] = await Promise.all([host.ask('list', {}), host.ask('list', { archived: true })]);
      said = { sessions, archived };
      marks = marks.filter((mark) => before.includes(mark) === false);
      set({ loaded: true, ...shown(), drafts: newDrafts, refused: undefined });
      copies?.write(LISTS, said);
      copies?.keepOnly(new Set([LISTS, ...[...sessions, ...archived].map(({ id }) => id)]));
    } catch (error) {
      if (error instanceof Refused) set({ refused: error }); // without a connection the host says it, and reads again when it is back
    }
  });

  return {
    state,
    subscribe,
    read,
    start: () => {
      if (unfollow !== undefined) return;
      unfollow = host.follow('sessions', read);
      void copies?.read<typeof said>(LISTS).then((kept) => {
        if (kept === undefined || state().loaded) return;
        said = kept;
        set(shown()); // not `loaded`: nobody is told of what these say
      });
    },
    stop: () => {
      unfollow?.();
      unfollow = undefined;
    },
    find: (sessionId: string) => [...state().sessions, ...state().archived, ...state().calls].find(({ id }) => id === sessionId),
    /** Shows a change at once while the host is asked for it, and as it was if the host does not do it. */
    mark: async <Reply>(sessionId: string, mark: SessionMark, ask: () => Promise<Reply>): Promise<Reply> => {
      const mine = { sessionId, mark, kept: false };
      marks.push(mine);
      set(shown());
      try {
        const reply = await ask();
        mine.kept = true;
        void read();
        return reply;
      } catch (error) {
        marks = marks.filter((other) => other !== mine);
        set(shown());
        throw error;
      }
    },
  };
}
export type SessionsStore = ReturnType<typeof sessionsStore>;
