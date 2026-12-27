import { cn } from 'cn';
import type { ReactNode } from 'react';
import { Card } from '@/components/ui/card';
import { Item, ItemActions, ItemContent, ItemDescription, ItemFooter, ItemTitle } from '@/components/ui/item';
import { Label } from '@/components/ui/label';
import { Tile } from './Tile.tsx';

/** A card of rows with its title over it and a note under it. */
export function RowGroup({ title, action, note, className, children }: { title?: ReactNode; /** At the end of the title. */ action?: ReactNode; note?: ReactNode; className?: string; children: ReactNode }) {
  return (
    <section className="flex flex-col gap-2">
      {(title || action) && <div className="flex min-h-7 items-center gap-2 px-1"><h2 className="flex-1 text-sm font-medium">{title}</h2>{action}</div>}
      <Card className={cn('gap-0 divide-y py-0 *:not-last:border-b-border', className)}>{children}</Card>
      {note && <p className="px-1 text-xs text-muted-foreground">{note}</p>}
    </section>
  );
}

/** What every row of a `RowGroup` has at its left: an icon, a title and the line that explains it. */
export const RowWords = ({ icon, title, detail, problem }: { icon?: ReactNode; title: ReactNode; detail?: ReactNode; problem?: string }) => (
  <>
    {icon && <Tile>{icon}</Tile>}
    <ItemContent className="min-w-0 gap-0.5">
      <ItemTitle className="max-w-full">{title}</ItemTitle>
      {detail && <ItemDescription className="line-clamp-none text-xs wrap-anywhere">{detail}</ItemDescription>}
      {problem && <ItemDescription role="alert" className="line-clamp-none text-xs text-destructive">{problem}</ItemDescription>}
    </ItemContent>
  </>
);

/** What a row is, the line that explains it, and its control at the end. With `htmlFor` its words are the control's label. */
export const Row = ({ title, htmlFor, children, below, ...words }: Parameters<typeof RowWords>[0] & { htmlFor?: string; children?: ReactNode; below?: ReactNode }) => (
  <Item className="min-h-13 rounded-none px-4">
    <RowWords {...words} title={htmlFor ? <Label htmlFor={htmlFor}>{title}</Label> : title} />
    {children && <ItemActions className="max-w-[60%] flex-wrap justify-end">{children}</ItemActions>}
    {below && <ItemFooter className="block">{below}</ItemFooter>}
  </Item>
);
