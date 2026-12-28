import { Disconnected } from '../../../../src/client/connection/service.ts';
import type { PreferencesStore } from '../../../../src/client/preferences/preferences.ts';
import type { HostConnection } from '../../../../src/client/host/host.ts';

/** Whether a connection of this page starts the sessions service of this machine: as the person last asked in it, or as they chose in Settings. */
export function serverSwitch(preferences: PreferencesStore, connection: () => HostConnection) {
  let asked: 'start' | 'stop' | undefined;
  return {
    starts: () => (asked === undefined ? preferences.state()['server.startOnOpen'] : asked === 'start'),
    start: () => {
      asked = 'start';
      connection().again();
    },
    /** Ends it, with the sessions that work. The page connects again without starting it, and so says that it is stopped. */
    stop: async () => {
      const before = asked;
      asked = 'stop';
      try {
        await connection().ask('stop', {});
      } catch (error) {
        if (error instanceof Disconnected) return; // it ended before it could say so
        asked = before;
        throw error;
      }
    },
  };
}
export type ServerSwitch = ReturnType<typeof serverSwitch>;
