import { connectService, Disconnected, type Ask, type Service } from '../connection/service.ts';
import type { Ended, OpenTransport } from '../connection/transport.ts';
import { store } from './store.ts';

const RETRY_MS = 2000;

/** What changes on a host and is not one session. */
export type Topic = 'sessions' | 'offers' | 'projects';
export type HostStatus = 'connecting' | 'connected' | Ended | 'otherVersion';

/**
 * The one connection to a host's sessions service, shared by everything on screen. It connects again by itself, unless trying again cannot help, and tells each follower to read:
 * when it begins, at each change the service announces, and after each reconnection, since what happened meanwhile was not announced.
 */
export function hostConnection(open: OpenTransport, retryMs = RETRY_MS) {
  const { state, set, subscribe } = store<{ status: HostStatus }>({ status: 'connecting' });
  const topics: Record<Topic, Set<() => void>> = { sessions: new Set(), offers: new Set(), projects: new Set() };
  const sessions = new Map<string, Set<() => void>>();
  let service: Service | undefined;
  let retry: ReturnType<typeof setTimeout> | undefined;

  const connected = () => state().status === 'connected';
  const ask: Ask = (cmd, fields) => (service !== undefined && connected() ? service.ask(cmd, fields) : Promise.reject(new Disconnected('not connected')));
  /** Says the whole set of what is followed, which replaces the one the service had. */
  const announce = () => {
    if (connected()) ask('subscribe', { sessions: topics.sessions.size > 0, offers: topics.offers.size > 0, projects: topics.projects.size > 0, sessionIds: [...sessions.keys()] }).catch(() => {}); // a connection that ended says so by itself
  };

  const connect = () => {
    set({ status: 'connecting' });
    service = connectService(open, {
      ready: () => {
        set({ status: 'connected' });
        announce();
        for (const read of [...Object.values(topics), ...sessions.values()].flatMap((readers) => [...readers])) read();
      },
      changed: (notice) => {
        const readers = notice.topic === 'session' ? sessions.get(notice.sessionId) : notice.topic in topics ? topics[notice.topic as Topic] : undefined;
        for (const read of [...(readers ?? [])]) read();
      },
      ended: (why) => {
        service = undefined;
        set({ status: why });
        if (why === 'lost' || why === 'noService') retry = setTimeout(connect, retryMs);
      },
    });
  };

  return {
    state,
    subscribe,
    ask,
    start: connect,
    stop: () => {
      clearTimeout(retry);
      service?.close();
      service = undefined;
    },
    follow: (topic: Topic, read: () => void) => {
      topics[topic].add(read);
      announce();
      if (connected()) read();
      return () => {
        topics[topic].delete(read);
        announce();
      };
    },
    followSession: (sessionId: string, read: () => void) => {
      const readers = sessions.get(sessionId) ?? new Set();
      sessions.set(sessionId, readers.add(read));
      announce();
      if (connected()) read();
      return () => {
        readers.delete(read);
        if (readers.size === 0 && sessions.get(sessionId) === readers) sessions.delete(sessionId);
        announce();
      };
    },
  };
}
export type HostConnection = ReturnType<typeof hostConnection>;
