import { useSyncExternalStore } from 'react';
import { hostForNewSession, LOCAL } from '../../core/app/hosts.ts';
import type { App } from './useSessionDeeds.ts';

/** Begins a session of no project on the host a new one goes to; undefined where the host has none. */
export function useScratch({ hosts, where }: Pick<App, 'hosts' | 'where'>): (() => void) | undefined {
  const { hostId } = useSyncExternalStore(where.subscribe, where.state);
  const host = hosts.find(hostForNewSession(hosts.state().hosts, hostId) ?? LOCAL)!;
  const { offers } = useSyncExternalStore(host.catalog.subscribe, host.catalog.state);
  if (offers?.scratch !== true) return undefined;
  return () => {
    where.chooseHost(host.id);
    host.newSession.chooseScratch();
  };
}
