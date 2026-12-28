import { createContext, useContext, useSyncExternalStore } from 'react';
import type { Host } from '../../core/app/hosts.ts';
import { agentName } from './epic-words.ts';

/** Fleet runs on this machine, and so do the accounts of its agents. */
export const FleetHost = createContext<Host>(undefined!);

/** An account of Fleet's by its name, as the person drew and called it; the tool's own mark and name with none. */
export function useAccounts() {
  const { catalog } = useContext(FleetHost);
  const { offers } = useSyncExternalStore(catalog.subscribe, catalog.state);
  const find = (name: string | undefined, harness = '') => offers?.accounts.find((one) => one.name === name) ?? { name: name ?? harness, harness };
  const nameOf = (name: string | undefined, harness = '') => {
    const account = find(name, harness);
    return ('displayName' in account && account.displayName) || (name === undefined ? agentName(harness) : name);
  };
  return { find, nameOf };
}
