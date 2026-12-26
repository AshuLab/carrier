import { store } from '../base/store.ts';
import { LOCAL } from './hosts.ts';

/** The session on screen; `message` and `typedSince` are of one that was just sent. */
export type OpenSession = { sessionId: string; message?: string; typedSince?: string };
export type Place = { hostId: string; /** None while a new one is written. */ session?: OpenSession };

/** Where the person is: the host that is looked at and its session. */
export function navigation() {
  const { state, set, subscribe } = store<Place>({ hostId: LOCAL });
  return {
    state,
    subscribe,
    chooseHost: (hostId: string) => set({ hostId, session: undefined }),
    open: (hostId: string, session: OpenSession) => set({ hostId, session }),
    write: () => set({ session: undefined }),
  };
}
export type Navigation = ReturnType<typeof navigation>;
