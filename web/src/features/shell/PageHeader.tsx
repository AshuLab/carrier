import { cn } from 'cn';
import type { ReactNode } from 'react';
import { useSidebar } from '@/components/ui/sidebar';
import type { Navigation } from '../../core/app/navigation.ts';
import { HistoryButtons } from './HistoryButtons.tsx';
import { ToggleRoom } from './SidebarToggle.tsx';

type Props = { where: Navigation; title: string; /** What it belongs to, before the title. */ of?: { icon: ReactNode; name: string }; /** Quiet, after the title. */ subtitle?: string; /** In the place of back and forward. */ leading?: ReactNode; children?: ReactNode };

/** The top of every page, in one line: what is on screen and what can be done with it. */
export function PageHeader({ where, title, of, subtitle, leading, children }: Props) {
  const { state, isMobile } = useSidebar();
  const isAlone = isMobile || state === 'collapsed'; // the window's buttons are over it, and not over the sidebar
  return (
    <header className={cn('window-bar flex h-(--bar,2.75rem) pt-(--bar-top,0px) shrink-0 items-center gap-2 pr-2', isAlone || 'pl-2')}>
      {isAlone && <ToggleRoom />}
      {leading ?? <HistoryButtons where={where} />}
      {of && <span className="ml-1 flex shrink-0">{of.icon}</span>}
      <div className="flex min-w-0 flex-1 items-baseline gap-1.5 text-sm not-has-[span]:ml-1">
        {of && <span className="flex max-w-48 shrink-0 gap-1.5 text-muted-foreground max-md:hidden"><span className="truncate">{of.name}</span><span aria-hidden className="opacity-50">/</span></span>}
        <h1 className="truncate font-medium">{title}</h1>
        {subtitle && <p className="ml-1 min-w-0 shrink-99 truncate text-xs text-muted-foreground max-md:hidden">{subtitle}</p>}
      </div>
      <div className="flex shrink-0 items-center gap-2">{children}</div>
    </header>
  );
}
