import type { EngineRequest } from '../../../../src/client/connection/protocol.ts';
import type { OpenTransport } from '../../../../src/client/connection/transport.ts';
import { serviceLink } from '../../../../src/client/base/link.ts';
import { resource } from '../base/resource.ts';
import type { Memory } from '../base/memory.ts';
import { store } from '../../../../src/client/base/store.ts';
import { keptSnapshot, type Shown } from './kept.ts';

/** How often Fleet is read while the page is looked at, and while it is not: it does not say when something changes. */
export const LOOKING_MS = 2000;
export const AWAY_MS = 5000;
/** How long after the person stopped it a stop is theirs. */
const STOP_MS = 30_000;

/** What Fleet answers at once; the rest waits for git or GitHub and would hold back a pause or a stop. */
const quick: ReadonlySet<string> = new Set<EngineRequest['cmd']>(['snapshot', 'sessions', 'events', 'tail', 'pause', 'resume', 'checkNow', 'stop', 'dismissEpic', 'refreshEpic', 'stopWhenFinished', 'keepRunning']);

/** Fleet on this machine. Its status is `noService` while it does not run; `start` starts it, and it goes on when the page closes. `memory` keeps what it last said, to show its epics while it does not run. */
export function fleetConnection(open: OpenTransport, startIt: () => Promise<unknown>, memory: Memory) {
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
  const kept = keptSnapshot(memory);
  snapshot.subscribe(() => {
    const { value } = snapshot.state();
    if (value !== undefined) kept.hear(value);
  });

  return {
    state: link.state,
    subscribe: link.subscribe,
    ask: link.ask,
    follow,
    snapshot,
    /** What is drawn of it: what it says now or, while it does not run, what it said last. Nothing before it answered. */
    shown: (): Shown | undefined => {
      const { value } = snapshot.state();
      if (link.state().status === 'connected') return value && { snapshot: value, isOff: false };
      return link.state().status === 'noService' ? kept.off() : undefined;
    },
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
    /** Stops it, for every client of this machine: now, or when its agents finish. */
    stopFleet: (when: 'now' | 'whenFinished' = 'now') => {
      stoppedAt = Date.now();
      return link.ask(when === 'now' ? 'stop' : 'stopWhenFinished', {});
    },
    /** It was going to stop, and does not. */
    keepRunning: async () => {
      stoppedAt = -Infinity;
      await link.ask('keepRunning', {});
      await snapshot.refresh();
    },
    /** Whether the person asked for it to stop, so that it did is no news. */
    stopAsked: () => Date.now() - stoppedAt < STOP_MS || snapshot.state().value?.stopping === true,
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
