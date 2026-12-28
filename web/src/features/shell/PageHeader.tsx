import { cn } from 'cn';
import { ChevronLeftIcon, ChevronRightIcon } from '@/components/icons';
import { useSyncExternalStore, type ReactNode } from 'react';
import { Button } from '@/components/ui/button';
import { SidebarTrigger, useSidebar } from '@/components/ui/sidebar';
import type { Navigation } from '../../core/app/navigation.ts';
import * as copy from '../../core/copy/copy.generated.ts';

const locale = navigator.language;

/** The top of every page: the sidebar's button, back and forward, what is on screen and what can be done with it. */
export function PageHeader({ where, title, subtitle, children }: { where: Navigation; title: string; subtitle?: string; children?: ReactNode }) {
  useSyncExternalStore(where.subscribe, where.state);
  const { state, isMobile } = useSidebar();
  const isAlone = isMobile || state === 'collapsed'; // the window's buttons are over it, and not over the sidebar
  return (
    <header className={cn('window-bar flex h-(--bar,3.25rem) shrink-0 items-center gap-1 border-b px-3', isAlone && 'inset-window:pl-22')}>
      <SidebarTrigger aria-label={copy.epicsToolbarSidebarHelp(locale)} title={copy.epicsToolbarSidebarHelp(locale)} />
      <Button variant="ghost" size="icon-sm" aria-label={copy.shortcutBack(locale)} title={copy.shortcutBack(locale)} disabled={where.hasBack() === false} onClick={where.back}><ChevronLeftIcon /></Button>
      <Button variant="ghost" size="icon-sm" aria-label={copy.shortcutForward(locale)} title={copy.shortcutForward(locale)} disabled={where.hasForward() === false} onClick={where.forward}><ChevronRightIcon /></Button>
      <div className="ml-1 flex min-w-0 flex-1 flex-col">
        <h1 className="truncate text-sm font-medium">{title}</h1>
        {subtitle && <p className="truncate text-xs text-muted-foreground">{subtitle}</p>}
      </div>
      <div className="flex shrink-0 items-center gap-1">{children}</div>
    </header>
  );
}
