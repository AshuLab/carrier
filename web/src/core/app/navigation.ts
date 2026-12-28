import type { EpicKey } from '../fleet/epics/rows.ts';
import { remember } from '../base/memory.ts';
import { store } from '../base/store.ts';
import { hostForNewSession, LOCAL, type Hosts } from './hosts.ts';

/** The session on screen; `message` and `typedSince` are of one that was just sent. */
export type OpenSession = { sessionId: string; message?: string; typedSince?: string };
/** The pages besides a session and the one being written. */
export const views = ['sessions', 'archive', 'fleet', 'usage', 'settings'] as const;
export type View = (typeof views)[number];
export type Place = { hostId: string; /** None while a new one is written. */ session?: OpenSession; view?: View; /** The epic that is looked at, in `fleet`. */ epic?: EpicKey; /** The agent of it whose session is open, by an execution. */ agent?: string; /** The page of `settings`, and what is open in it (`settingsPath`). */ page?: string };
const LAST_HOST = 'carrier.lastHost';
const PLACE = 'carrier.place';
const MOST = 50;

const isSamePlace = (one: Place, other: Place) => one.hostId === other.hostId && one.session?.sessionId === other.session?.sessionId && one.view === other.view && one.epic?.repo === other.epic?.repo && one.epic?.issue === other.epic?.issue && one.agent === other.agent && one.page === other.page;

type Memory = Pick<Storage, 'getItem' | 'setItem'>;

/** The place a tab was at before it was loaded again. */
function placeOf(tab: Memory): Place | undefined {
  try {
    const { hostId, sessionId, view, epic, agent, page } = JSON.parse(tab.getItem(PLACE) ?? '{}');
    if (typeof hostId !== 'string') return undefined;
    const isEpic = typeof epic?.repo === 'string' && typeof epic.issue === 'number';
    return { hostId, ...(typeof sessionId === 'string' && { session: { sessionId } }), ...(views.includes(view) && { view }), ...(isEpic && { epic: { repo: epic.repo, issue: epic.issue } }), ...(isEpic && typeof agent === 'string' && { agent }), ...(typeof page === 'string' && { page }) };
  } catch {
    return undefined;
  }
}

/** Where the person is: the host that is looked at and its session. A new tab begins with a new session on the host of the last one; `tab` lasts as long as the tab, which goes on where it was when it is loaded again. */
export function navigation(hosts: Pick<Hosts, 'state'>, memory: Memory, tab: Memory) {
  const { state, set, subscribe } = store<Place>(placeOf(tab) ?? { hostId: memory.getItem(LAST_HOST) ?? LOCAL });
  subscribe(() => {
    const { hostId, session, view, epic, agent, page } = state();
    remember(tab, PLACE, JSON.stringify({ hostId, sessionId: session?.sessionId, view, epic, agent, page }));
  });
  /** The places before this one and, after going back, the ones ahead: the nearest last. */
  let [behind, ahead]: [Place[], Place[]] = [[], []];
  const enter = ({ hostId, session, view, epic, agent, page }: Place) => set({ hostId, session, view, epic, agent, page });
  const go = (place: Place) => {
    const from = state();
    if (isSamePlace(from, place) === false) [behind, ahead] = [[...behind, from].slice(-MOST), []];
    enter(place);
  };
  const open = (hostId: string, session: OpenSession) => go({ hostId, session });
  const toWrite = (): Place => ({ hostId: hostForNewSession(hosts.state().hosts, state().hostId) ?? state().hostId });
  return {
    state,
    subscribe,
    chooseHost: (hostId: string) => go({ hostId }),
    open,
    /** Settings with no page opens the one it was on. */
    show: (view: View, page?: string) => go({ hostId: state().hostId, view, page: page ?? (view === 'settings' ? [...behind, state()].findLast((place) => place.view === view)?.page : undefined) }),
    /** Fleet is this machine's; with no epic, its list. `agent` is one of its agents, whose session is opened. */
    openEpic: (epic?: EpicKey, agent?: string) => go({ hostId: LOCAL, view: 'fleet', epic: epic && { repo: epic.repo, issue: epic.issue }, agent }),
    /** Opens a session that was just started, whose host is the one the next begins on. */
    started: (hostId: string, session: OpenSession) => {
      open(hostId, session);
      remember(memory, LAST_HOST, hostId);
    },
    /** A new session, on the host that is looked at while it answers. */
    write: () => go(toWrite()),
    /** One that was archived or deleted is not gone back to; on screen, a new one takes its place. */
    forget: (hostId: string, sessionId: string) => {
      const isOther = (place: Place) => place.hostId !== hostId || place.session?.sessionId !== sessionId;
      const without = (places: Place[]) => places.filter(isOther).filter((place, at, all) => at === 0 || isSamePlace(place, all[at - 1]!) === false);
      [behind, ahead] = [without(behind), without(ahead)];
      if (isOther(state()) === false) enter(toWrite());
    },
    hasBack: () => behind.length > 0,
    hasForward: () => ahead.length > 0,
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
