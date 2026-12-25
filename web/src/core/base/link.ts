import type { ChangeNotice } from '../../connection/protocol.ts';
import { connectService, Disconnected, type AskOf, type Service, type ServiceName } from '../../connection/service.ts';
import type { Ended, OpenTransport } from '../../connection/transport.ts';
import { store } from './store.ts';

export type HostStatus = 'connecting' | 'connected' | Ended | 'otherVersion';

/** The one connection to a service, shared by everything on screen. It connects again by itself, unless trying again cannot help. */
export function serviceLink<Name extends ServiceName>(name: Name, open: OpenTransport, { retryMs, ready, changed }: { retryMs: number; ready(): void; changed?(notice: ChangeNotice): void }) {
  const { state, set, subscribe } = store<{ status: HostStatus }>({ status: 'connecting' });
  let service: Service<Name> | undefined;
  let retry: ReturnType<typeof setTimeout> | undefined;

  const ask: AskOf<Name> = (cmd, fields) => (service !== undefined && state().status === 'connected' ? service.ask(cmd, fields) : Promise.reject(new Disconnected('not connected')));
  const connect = () => {
    set({ status: 'connecting' });
    service = connectService(name, open, {
      ready: () => {
        set({ status: 'connected' });
        ready();
      },
      changed,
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
  };
}
