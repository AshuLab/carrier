import { cn } from 'cn';
import { SearchIcon, XIcon } from 'lucide-react';
import type { ReactNode } from 'react';
import { Button } from '@/components/ui/button';
import { InputGroup, InputGroupAddon, InputGroupButton, InputGroupInput } from '@/components/ui/input-group';

type Search = { /** Undefined while its field is closed. */ query?: string; setQuery(query?: string): void; label: string; closeLabel: string; /** Nothing to search. */ disabled?: boolean };
type Props = {
  icon: ReactNode;
  title: string;
  /** A count or a state, beside the title. */
  badge?: ReactNode;
  /** Its page is on screen. */
  isCurrent?: boolean;
  isOpen: boolean;
  press(): void;
  search?: Search;
  /** More buttons of its row. */
  tools?: ReactNode;
  /** Under its row, open or not. */
  below?: ReactNode;
  className?: string;
  /** What it lists while it is open. */
  children: ReactNode;
};

/** A section of the sidebar: its row and, while it is open, its list. */
export function SidebarSection({ icon, title, badge, isCurrent, isOpen, press, search, tools, below, className, children }: Props) {
  const isSearching = isOpen && search?.query !== undefined;
  return (
    <section aria-label={title} className={cn('flex min-h-0 flex-col', isOpen ? 'flex-1' : 'shrink-0', className)}>
      <div className="shrink-0 px-2">
        <div className={cn('group/section relative rounded-md hover:bg-sidebar-accent', isCurrent && 'bg-sidebar-accent')}>
          <button aria-expanded={isOpen} aria-current={isCurrent ? 'page' : undefined} className="flex h-9 w-full items-center gap-2 rounded-md px-2 text-sm font-medium ring-sidebar-ring outline-hidden focus-visible:ring-2 [&_svg]:size-4" onClick={press}>
            {icon}<span className="truncate">{title}</span>{badge}
          </button>
          {below && <div className="px-2 pb-2">{below}</div>}
          <div className="absolute top-1 right-1 flex opacity-0 group-focus-within/section:opacity-100 group-hover/section:opacity-100 has-aria-pressed:opacity-100 has-data-popup-open:opacity-100 pointer-coarse:opacity-100">
            {search && (
              <Button id={isOpen && isSearching === false ? 'search' : undefined} variant="ghost" size="icon-sm" aria-label={search.label} title={search.label} aria-pressed={isSearching || undefined} disabled={search.disabled} onClick={() => {
                if (isOpen === false) press();
                search.setQuery(isSearching ? undefined : '');
              }}><SearchIcon /></Button>
            )}
            {tools}
          </div>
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
