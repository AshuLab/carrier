import { cn } from 'cn';
import { ChevronRightIcon } from '@/components/icons';
import type { ReactNode } from 'react';
import { Item, ItemActions } from '@/components/ui/item';
import { RowWords } from './Rows.tsx';

/** A row that opens a screen, with what that screen says now at its end. `action` is a button of its own, that opens something else. */
export const LinkRow = ({ value, action, open, ...words }: Parameters<typeof RowWords>[0] & { value?: ReactNode; action?: ReactNode; open(): void }) => (
  <div className={cn('flex items-center hover:bg-muted/50', action && 'pr-4')}>
    <Item render={<button type="button" onClick={open} />} className="min-w-0 flex-1 flex-nowrap rounded-none px-4 text-left focus-visible:ring-inset">
      <RowWords {...words} />
      {value && <ItemActions className="max-w-[60%] shrink-0 truncate text-xs text-muted-foreground">{value}</ItemActions>}
      {!action && <ChevronRightIcon aria-hidden className="size-4 shrink-0 text-muted-foreground" />}
    </Item>
    {action}
  </div>
);
