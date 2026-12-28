import { cn } from 'cn';
import type { ReactNode } from 'react';
import { useSidebar } from '@/components/ui/sidebar';
import type { Navigation } from '../../core/app/navigation.ts';
import { HistoryButtons } from './HistoryButtons.tsx';
import { ToggleRoom } from './SidebarToggle.tsx';

type Props = { where: Navigation; title: string; /** What it belongs to, before the title. */ of?: { icon: ReactNode; name: string }; /** Quiet, after the title. */ subtitle?: string; children?: ReactNode };

/** The top of every page, in one line: what is on screen and what can be done with it. */
export function PageHeader({ where, title, of, subtitle, children }: Props) {
  const { state, isMobile } = useSidebar();
  const isAlone = isMobile || state === 'collapsed'; // the window's buttons are over it, and not over the sidebar
  return (
    <header className={cn('window-bar flex h-(--bar,3.25rem) pt-(--bar-top,0.5rem) shrink-0 items-center gap-2 pr-2', isAlone || 'pl-4')}>
      {isAlone && <><ToggleRoom /><HistoryButtons where={where} /></>}
      {of?.icon}
      <div className="flex min-w-0 flex-1 items-baseline gap-1.5 text-sm">
        {of && <span className="flex max-w-48 shrink-0 gap-1.5 text-muted-foreground max-md:hidden"><span className="truncate">{of.name}</span><span aria-hidden className="opacity-50">/</span></span>}
        <h1 className="truncate font-medium">{title}</h1>
        {subtitle && <p className="ml-1 min-w-0 shrink-99 truncate text-xs text-muted-foreground max-md:hidden">{subtitle}</p>}
      </div>
      <div className="flex shrink-0 items-center gap-1">{children}</div>
    </header>
  );
}
