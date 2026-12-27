import { cn } from 'cn';
import { ChevronRightIcon } from 'lucide-react';
import type { ReactNode } from 'react';
import { Tile } from './Tile.tsx';

/** A row that opens a screen, with what that screen says now at its end. `action` is a button of its own, that opens something else. */
export function LinkRow({ icon, title, detail, value, action, open }: { icon?: ReactNode; title: ReactNode; detail?: ReactNode; value?: ReactNode; action?: ReactNode; open(): void }) {
  return (
    <div className={cn('group/link flex items-center rounded-none first:rounded-t-xl last:rounded-b-xl hover:bg-muted/50', action && 'pr-4')}>
      <button type="button" onClick={open} className="flex min-w-0 flex-1 items-center gap-3 px-4 py-3 text-left text-sm outline-none group-first/link:rounded-t-xl group-last/link:rounded-b-xl focus-visible:ring-3 focus-visible:ring-ring/50">
        {icon && <Tile>{icon}</Tile>}
        <span className="min-w-0 flex-1">
          <span className="block truncate font-medium">{title}</span>
          {detail && <span className="block text-xs wrap-anywhere text-muted-foreground">{detail}</span>}
        </span>
        {value && <span className="flex max-w-[50%] shrink-0 items-center gap-2 truncate text-xs text-muted-foreground">{value}</span>}
        {!action && <ChevronRightIcon aria-hidden className="size-4 shrink-0 text-muted-foreground" />}
      </button>
      {action}
    </div>
  );
}
