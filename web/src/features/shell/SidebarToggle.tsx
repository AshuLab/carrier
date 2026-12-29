import { cn } from 'cn';
import { SidebarTrigger } from '@/components/ui/sidebar';
import * as copy from '../../../../src/client/copy/copy.generated.ts';

const locale = navigator.language;

/** The sidebar's button, right after the window's own: over the sidebar or over the page, it never moves. */
export const SidebarToggle = ({ isOnCards }: { isOnCards: boolean }) => (
  <div className={cn('pointer-events-none absolute top-0 left-2.5 z-20 flex h-(--bar,2.75rem) pt-(--bar-top,0px) items-center inset-window:left-21.5', isOnCards && 'md:top-2')}>
    <SidebarTrigger className="pointer-events-auto" aria-label={copy.epicsToolbarSidebarHelp(locale)} title={copy.epicsToolbarSidebarHelp(locale)} />
  </div>
);

/** The place under that button and the window's, at the start of the bar they are over. */
export const ToggleRoom = () => <span aria-hidden className="toggle-room w-11 shrink-0 self-stretch inset-window:w-[calc(7.25rem-var(--card-gap,0px))]" />;
