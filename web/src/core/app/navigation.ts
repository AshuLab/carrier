import type { EpicKey } from '../fleet/epics/rows.ts';
import { store } from '../base/store.ts';
import { hostForNewSession, LOCAL, type Hosts } from './hosts.ts';

/** The session on screen; `message` and `typedSince` are of one that was just sent. */
export type OpenSession = { sessionId: string; message?: string; typedSince?: string };
export type Place = { hostId: string; /** None while a new one is written. */ session?: OpenSession; /** The epic that is looked at. */ epic?: EpicKey };
const LAST_HOST = 'carrier.lastHost';

/** Where the person is: the host that is looked at and its session. It begins with a new session on the host of the last one. */
export function navigation(hosts: Pick<Hosts, 'state'>, memory: Pick<Storage, 'getItem' | 'setItem'>) {
  const { state, set, subscribe } = store<Place>({ hostId: memory.getItem(LAST_HOST) ?? LOCAL });
  const open = (hostId: string, session: OpenSession) => set({ hostId, session, epic: undefined });
  return {
    state,
    subscribe,
    chooseHost: (hostId: string) => set({ hostId, session: undefined, epic: undefined }),
    open,
    /** Fleet is this machine's; with no epic, its list. */
    openEpic: (epic?: EpicKey) => set({ hostId: LOCAL, session: undefined, epic }),
    /** Opens a session that was just started, whose host is the one the next begins on. */
    started: (hostId: string, session: OpenSession) => {
      open(hostId, session);
      memory.setItem(LAST_HOST, hostId);
    },
    /** A new session, on the host that is looked at while it answers. */
    write: () => set({ hostId: hostForNewSession(hosts.state().hosts, state().hostId) ?? state().hostId, session: undefined, epic: undefined }),
  };
}
export type Navigation = ReturnType<typeof navigation>;
