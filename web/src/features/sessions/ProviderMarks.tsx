import { useSyncExternalStore } from 'react';
import { AccountMark } from '@/components/AccountMark';
import type { Host } from '../../core/app/hosts.ts';

/** The accounts a session used, three at most. */
export function ProviderMarks({ names, host: { catalog } }: { names: string[]; host: Host }) {
  const { offers } = useSyncExternalStore(catalog.subscribe, catalog.state);
  if (names.length === 0) return null;
  const accounts = names.map((name) => {
    const account = offers?.agents.find((agent) => agent.name === name)?.account ?? name;
    return offers?.accounts.find((one) => one.name === account) ?? { name, harness: name };
  });
  const words = accounts.map((account) => ('displayName' in account && account.displayName) || account.name).join(', ');
  return (
    <span role="img" aria-label={words} title={words} className="ml-auto flex shrink-0 items-center gap-0.5 pl-1">
      {accounts.slice(0, 3).map((account) => <span key={account.name} className="flex size-4 items-center justify-center rounded-full bg-foreground/10 text-muted-foreground"><AccountMark account={account} className="size-2.5!" /></span>)}
    </span>
  );
}
