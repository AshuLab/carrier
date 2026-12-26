import type { EpicKey } from '../fleet/epics/rows.ts';
import { store } from '../base/store.ts';
import { hostForNewSession, LOCAL, type Hosts } from './hosts.ts';

/** The session on screen; `message` and `typedSince` are of one that was just sent. */
export type OpenSession = { sessionId: string; message?: string; typedSince?: string };
export type Place = { hostId: string; /** None while a new one is written. */ session?: OpenSession; /** The epic that is looked at. */ epic?: EpicKey };
const LAST_HOST = 'carrier.lastHost';
const MOST = 50;

const isSamePlace = (one: Place, other: Place) => one.hostId === other.hostId && one.session?.sessionId === other.session?.sessionId && one.epic?.repo === other.epic?.repo && one.epic?.issue === other.epic?.issue;

/** Where the person is: the host that is looked at and its session. It begins with a new session on the host of the last one. */
export function navigation(hosts: Pick<Hosts, 'state'>, memory: Pick<Storage, 'getItem' | 'setItem'>) {
  const { state, set, subscribe } = store<Place>({ hostId: memory.getItem(LAST_HOST) ?? LOCAL });
  /** The places before this one and, after going back, the ones ahead: the nearest last. */
  let [behind, ahead]: [Place[], Place[]] = [[], []];
  const enter = ({ hostId, session, epic }: Place) => set({ hostId, session, epic });
  const go = (place: Place) => {
    const from = state();
    if (isSamePlace(from, place) === false) [behind, ahead] = [[...behind, from].slice(-MOST), []];
    enter(place);
  };
  const open = (hostId: string, session: OpenSession) => go({ hostId, session });
  return {
    state,
    subscribe,
    chooseHost: (hostId: string) => go({ hostId }),
    open,
    /** Fleet is this machine's; with no epic, its list. */
    openEpic: (epic?: EpicKey) => go({ hostId: LOCAL, epic }),
    /** Opens a session that was just started, whose host is the one the next begins on. */
    started: (hostId: string, session: OpenSession) => {
      open(hostId, session);
      memory.setItem(LAST_HOST, hostId);
    },
    /** A new session, on the host that is looked at while it answers. */
    write: () => go({ hostId: hostForNewSession(hosts.state().hosts, state().hostId) ?? state().hostId }),
    back: () => {
      const place = behind.pop();
      if (place === undefined) return;
      ahead.push(state());
      enter(place);
    },
    forward: () => {
      const place = ahead.pop();
      if (place === undefined) return;
      behind.push(state());
      enter(place);
    },
  };
}
export type Navigation = ReturnType<typeof navigation>;
