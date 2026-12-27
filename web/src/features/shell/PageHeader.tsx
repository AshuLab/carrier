import { ChevronLeftIcon, ChevronRightIcon } from 'lucide-react';
import { useSyncExternalStore, type ReactNode } from 'react';
import { Button } from '@/components/ui/button';
import { SidebarTrigger } from '@/components/ui/sidebar';
import type { Navigation } from '../../core/app/navigation.ts';
import * as copy from '../../core/copy/copy.generated.ts';

const locale = navigator.language;

/** The top of every page: the sidebar's button, back and forward, what is on screen and what can be done with it. */
export function PageHeader({ where, title, subtitle, children }: { where: Navigation; title: string; subtitle?: string; children?: ReactNode }) {
  useSyncExternalStore(where.subscribe, where.state);
  return (
    <header className="flex h-13 shrink-0 items-center gap-1 border-b px-3">
      <SidebarTrigger />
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
