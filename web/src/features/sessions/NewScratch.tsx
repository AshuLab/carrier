import { useSyncExternalStore } from 'react';
import { PencilIcon } from '@/components/icons';
import { Button } from '@/components/ui/button';
import { hostForNewSession, LOCAL } from '../../core/app/hosts.ts';
import * as copy from '../../core/copy/copy.generated.ts';
import type { App } from './useSessionDeeds.ts';

const locale = navigator.language;

/** Begins a session of no project, where the host has them. */
export function NewScratch({ hosts, where, isWide = false }: Pick<App, 'hosts' | 'where'> & { /** In a page's header: a capsule. */ isWide?: boolean }) {
  const { hostId } = useSyncExternalStore(where.subscribe, where.state);
  const host = hosts.find(hostForNewSession(hosts.state().hosts, hostId) ?? LOCAL)!;
  const { offers } = useSyncExternalStore(host.catalog.subscribe, host.catalog.state);
  if (offers?.scratch !== true) return null;
  const words = copy.sessionsNewScratch(locale);
  const begin = () => {
    where.chooseHost(host.id);
    host.newSession.chooseScratch();
  };
  return <Button {...(isWide ? { variant: 'secondary', size: 'icon', className: 'rounded-full' } as const : { variant: 'ghost', size: 'icon-xs' } as const)} aria-label={words} title={words} onClick={begin}><PencilIcon /></Button>;
}
