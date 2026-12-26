import type { EngineRequest } from '../../connection/protocol.ts';
import type { OpenTransport } from '../../connection/transport.ts';
import { serviceLink } from '../base/link.ts';
import { resource } from '../base/resource.ts';
import { store } from '../base/store.ts';

/** How often Fleet is read while the page is looked at, and while it is not: it does not say when something changes. */
export const LOOKING_MS = 2000;
export const AWAY_MS = 5000;
/** How long after the person stopped it a stop is theirs. */
const STOP_MS = 30_000;

/** What Fleet answers at once; the rest waits for git or GitHub and would hold back a pause or a stop. */
const quick: ReadonlySet<string> = new Set<EngineRequest['cmd']>(['snapshot', 'sessions', 'events', 'tail', 'pause', 'resume', 'checkNow', 'stop', 'dismissEpic']);

/** Fleet on this machine. Its status is `noService` while it does not run; `start` starts it, and it goes on when the page closes. */
export function fleetConnection(open: OpenTransport, startIt: () => Promise<unknown>) {
  const readers = new Set<() => void>();
  const begun = store<{ starting: boolean; problem?: Error }>({ starting: false });
  const readAll = () => {
    if (link.state().status === 'connected') for (const read of [...readers]) read();
  };
  const link = serviceLink('engine', open, { retryMs: LOOKING_MS, quick, ready: readAll });
  let every: ReturnType<typeof setInterval> | undefined;
  let stoppedAt = -Infinity;
  const pace = (ms: number) => {
    clearInterval(every);
    every = setInterval(readAll, ms);
  };
  /** Reads now, at each turn and after each reconnection. */
  const follow = (read: () => void) => {
    readers.add(read);
    if (link.state().status === 'connected') read();
    return () => void readers.delete(read);
  };
  const snapshot = resource(follow, () => link.ask('snapshot', {}));

  return {
    state: link.state,
    subscribe: link.subscribe,
    ask: link.ask,
    follow,
    snapshot,
    /** Reads again what is on screen, after something the person asked for. */
    readAll,
    setLooking: (looking: boolean) => {
      pace(looking ? LOOKING_MS : AWAY_MS);
      if (looking) readAll();
    },
    start: () => {
      link.start();
      snapshot.start();
      pace(LOOKING_MS);
    },
    stop: () => {
      clearInterval(every);
      snapshot.stop();
      link.stop();
    },
    /** The start the person asks for, apart from the connection, which finds Fleet by itself once it answers. */
    starting: { state: begun.state, subscribe: begun.subscribe },
    /** Stops it, for every client of this machine. */
    stopFleet: () => {
      stoppedAt = Date.now();
      return link.ask('stop', {});
    },
    /** Whether the person just asked for it to stop, so that it did is no news. */
    stopAsked: () => Date.now() - stoppedAt < STOP_MS,
    startFleet: async () => {
      if (begun.state().starting) return;
      begun.set({ starting: true, problem: undefined });
      try {
        await startIt();
      } catch (error) {
        begun.set({ problem: error as Error });
      } finally {
        begun.set({ starting: false });
      }
    },
  };
}
export type Fleet = ReturnType<typeof fleetConnection>;
