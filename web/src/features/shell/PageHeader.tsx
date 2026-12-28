import { cn } from 'cn';
import { ChevronLeftIcon, ChevronRightIcon } from '@/components/icons';
import { useSyncExternalStore, type ReactNode } from 'react';
import { Capsule } from '@/components/Capsule';
import { Button } from '@/components/ui/button';
import { useSidebar } from '@/components/ui/sidebar';
import type { Navigation } from '../../core/app/navigation.ts';
import * as copy from '../../core/copy/copy.generated.ts';
import { ToggleRoom } from './SidebarToggle.tsx';

const locale = navigator.language;

/** The top of every page: back and forward, what is on screen and what can be done with it. */
export function PageHeader({ where, title, subtitle, children }: { where: Navigation; title: string; subtitle?: string; children?: ReactNode }) {
  useSyncExternalStore(where.subscribe, where.state);
  const { state, isMobile } = useSidebar();
  const isAlone = isMobile || state === 'collapsed'; // the window's buttons are over it, and not over the sidebar
  return (
    <header className={cn('window-bar flex h-(--bar,3.75rem) pt-(--bar-top,0.5rem) shrink-0 items-center gap-2 pr-2', isAlone || 'pl-2')}>
      {isAlone && <ToggleRoom />}
      <Capsule>
        <Button variant="ghost" size="icon-sm" aria-label={copy.shortcutBack(locale)} title={copy.shortcutBack(locale)} disabled={where.hasBack() === false} onClick={where.back}><ChevronLeftIcon /></Button>
        <Button variant="ghost" size="icon-sm" aria-label={copy.shortcutForward(locale)} title={copy.shortcutForward(locale)} disabled={where.hasForward() === false} onClick={where.forward}><ChevronRightIcon /></Button>
      </Capsule>
      <div className="ml-1.5 flex min-w-0 flex-1 flex-col">
        <h1 className="truncate text-sm font-medium">{title}</h1>
        {subtitle && <p className="truncate text-xs text-muted-foreground">{subtitle}</p>}
      </div>
      <div className="flex shrink-0 items-center gap-2">{children}</div>
    </header>
  );
}
