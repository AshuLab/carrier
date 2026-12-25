import type { SessionsReplies } from '../../connection/protocol.ts';
import { Refused } from '../../connection/service.ts';
import type { HostConnection } from '../host/host.ts';
import { oneAtATime, store } from '../base/store.ts';

/** A session as the list has it. */
export type ListedSession = SessionsReplies['list']['sessions'][number];
/** `refused` is why the last read was not answered with the list; what was read before stays. */
export type SessionsState = { loaded: boolean; sessions: ListedSession[]; drafts: NewSessionDraft[]; refused?: Refused };
/** A new session that was written and not sent, kept on the host. */
export type NewSessionDraft = SessionsReplies['list']['newDrafts'][number];

/** The sessions list as the host last said it, read again each time it says that it changed. */
export function sessionsStore(host: HostConnection) {
  const { state, set, subscribe } = store<SessionsState>({ loaded: false, sessions: [], drafts: [] });
  let unfollow: (() => void) | undefined;
  const read = oneAtATime(async () => {
    try {
      const { sessions, newDrafts } = await host.ask('list', {});
      set({ loaded: true, sessions, drafts: newDrafts, refused: undefined });
    } catch (error) {
      if (error instanceof Refused) set({ refused: error }); // without a connection the host says it, and reads again when it is back
    }
  });
  return {
    state,
    subscribe,
    start: () => void (unfollow ??= host.follow('sessions', read)),
    stop: () => {
      unfollow?.();
      unfollow = undefined;
    },
  };
}
export type SessionsStore = ReturnType<typeof sessionsStore>;
