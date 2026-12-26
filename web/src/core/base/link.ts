import type { ChangeNotice } from '../../connection/protocol.ts';
import { connectService, Disconnected, type AskOf, type Service, type ServiceName } from '../../connection/service.ts';
import type { Ended, OpenTransport } from '../../connection/transport.ts';
import { store } from './store.ts';

export type HostStatus = 'connecting' | 'connected' | Ended | 'otherVersion';
/** `answers` names the requests Fleet's program takes: it can be older than this page. The sessions service names none and takes all of its own. */
export type LinkState = { status: HostStatus; answers: string[] };

/** How often a host that does not let this machine in is tried again: the person may be putting it right there. */
const REFUSED_MS = 30_000;
const waits = { lost: 'soon', noService: 'soon', unreachable: 'soon', needsToken: 'later', blocked: 'later' } as const;

type Options = {
  retryMs: number;
  ready(): void;
  changed?(notice: ChangeNotice): void;
  /** The requests that are answered at once. A service answers a connection one request at a time, so any other goes on a connection of its own. Absent, all of them share the one there is. */
  quick?: ReadonlySet<string>;
};

/** The connection to a service, shared by everything on screen. It connects again by itself, unless trying again cannot help. */
export function serviceLink<Name extends ServiceName>(name: Name, open: OpenTransport, { retryMs, ready, changed, quick }: Options) {
  const { state, set, subscribe } = store<LinkState>({ status: 'connecting', answers: [] });
  let service: Service<Name> | undefined;
  let retry: ReturnType<typeof setTimeout> | undefined;

  const slow = new Set<Service<Name>>();

  /** Asks on a connection that lasts as long as the answer takes. */
  const askApart: AskOf<Name> = (cmd, fields) => {
    const apart = connectService(name, open, { ready: () => {}, ended: () => void slow.delete(apart) });
    slow.add(apart);
    return apart.ask(cmd, fields).finally(() => {
      slow.delete(apart);
      apart.close();
    });
  };
  const ask: AskOf<Name> = (cmd, fields) => {
    if (service === undefined || state().status !== 'connected') return Promise.reject(new Disconnected('not connected'));
    return quick === undefined || quick.has(cmd) ? service.ask(cmd, fields) : askApart(cmd, fields);
  };
  const connect = () => {
    set({ status: 'connecting' });
    service = connectService(name, open, {
      ready: (hello) => {
        set({ status: 'connected', answers: 'capabilities' in hello ? hello.capabilities : [] });
        ready();
      },
      changed,
      ended: (why) => {
        service = undefined;
        set({ status: why });
        if (why in waits) retry = setTimeout(connect, waits[why as keyof typeof waits] === 'soon' ? retryMs : REFUSED_MS);
      },
    });
  };
  const stop = () => {
    clearTimeout(retry);
    service?.close();
    service = undefined;
    for (const one of slow) one.close();
    slow.clear();
  };
  return {
    state,
    subscribe,
    ask,
    start: connect,
    /** Tries now: the person asked, or what the host is reached with changed. */
    again: () => {
      stop();
      connect();
    },
    stop,
  };
}
