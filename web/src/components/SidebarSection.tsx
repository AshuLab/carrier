import { cn } from 'cn';
import { SearchIcon, XIcon } from '@/components/icons';
import type { ReactNode } from 'react';
import { Badge } from '@/components/ui/badge';
import { Button } from '@/components/ui/button';
import { InputGroup, InputGroupAddon, InputGroupButton, InputGroupInput } from '@/components/ui/input-group';
import { SidebarMenuButton } from '@/components/ui/sidebar';

type Search = { /** Undefined while its field is closed. */ query?: string; setQuery(query?: string): void; label: string; closeLabel: string; /** Nothing to search. */ disabled?: boolean };
type Props = {
  icon: ReactNode;
  title: string;
  /** How many it has, at the end of its row; none is not said. */
  count?: number;
  /** Its state, or a button, always in sight at the end of its row. */
  end?: ReactNode;
  /** Its page is on screen. */
  isCurrent?: boolean;
  isOpen: boolean;
  press(): void;
  search?: Search;
  /** More buttons of its row, seen when it is pointed at. */
  tools?: ReactNode;
  /** Under its row, open or not. */
  below?: ReactNode;
  className?: string;
  /** What it lists while it is open. */
  children: ReactNode;
};

/** A section of the sidebar: its row and, while it is open, its list. */
export function SidebarSection({ icon, title, count = 0, end, isCurrent, isOpen, press, search, tools, below, className, children }: Props) {
  const isSearching = isOpen && search?.query !== undefined;
  return (
    <section aria-label={title} className={cn('flex min-h-0 flex-col', isOpen ? 'flex-1' : 'shrink-0', className)}>
      <div className="shrink-0 px-2">
        <div className={cn('group/section relative rounded-md hover:bg-sidebar-accent', isCurrent && 'bg-sidebar-accent')}>
          <div className="flex h-10 items-center gap-2 pr-3">
            <SidebarMenuButton aria-expanded={isOpen} aria-current={isCurrent ? 'page' : undefined} className="h-full min-w-0 flex-1 px-3 text-base font-medium after:absolute after:inset-0 after:rounded-md hover:bg-transparent focus-visible:ring-0 focus-visible:after:ring-2 focus-visible:after:ring-sidebar-ring active:bg-transparent [&_svg]:size-4.5 [&_svg]:text-muted-foreground" onClick={press}>
              {icon}<span className="truncate">{title}</span>
            </SidebarMenuButton>
            <div className="relative z-10 flex opacity-0 transition-opacity group-focus-within/section:opacity-100 group-hover/section:opacity-100 has-aria-pressed:opacity-100 has-data-popup-open:opacity-100 pointer-coarse:opacity-100">
              {search && (
                <Button id={isOpen && isSearching === false ? 'search' : undefined} variant="ghost" size="icon-xs" aria-label={search.label} title={search.label} aria-pressed={isSearching || undefined} disabled={search.disabled} onClick={() => {
                  if (isOpen === false) press();
                  search.setQuery(isSearching ? undefined : '');
                }}><SearchIcon /></Button>
              )}
              {tools}
            </div>
            {count > 0 && <Badge variant="secondary" className="h-4.5 min-w-5 px-1.5 text-[0.6875rem] text-muted-foreground tabular-nums">{count}</Badge>}
            {end}
          </div>
          {below && <div className="px-3 pb-2">{below}</div>}
        </div>
        {isSearching && (
          <InputGroup className="my-1 bg-background">
            <InputGroupInput id="search" autoFocus type="search" aria-label={search.label} placeholder={search.label} value={search.query} onChange={({ target }) => search.setQuery(target.value)} onKeyDown={({ key }) => key === 'Escape' && search.setQuery(undefined)} />
            <InputGroupAddon align="inline-end"><InputGroupButton size="icon-xs" aria-label={search.closeLabel} title={search.closeLabel} onClick={() => search.setQuery(undefined)}><XIcon /></InputGroupButton></InputGroupAddon>
          </InputGroup>
        )}
      </div>
      {isOpen && <div className="min-h-0 flex-1 overflow-y-auto pb-2">{children}</div>}
    </section>
  );
}
