import { cn } from 'cn';
import type { ReactNode } from 'react';
import { Card } from '@/components/ui/card';
import { Item, ItemActions, ItemContent, ItemDescription, ItemFooter, ItemMedia, ItemTitle } from '@/components/ui/item';
import { Label } from '@/components/ui/label';
import type { Tone } from './Dot.tsx';
import { InfoTip } from './InfoTip.tsx';
import { CornerDot, Tile } from './Tile.tsx';

/** A card of rows with its title over it and a note under it. */
export function RowGroup({ title, action, note, below, className, children }: { title?: ReactNode; /** At the end of the title. */ action?: ReactNode; note?: ReactNode; /** Under the card, at the right of its note: what adds a row to it or reads it again. */ below?: ReactNode; className?: string; children: ReactNode }) {
  return (
    <section className="flex flex-col gap-2">
      {(title || action) && <div className="flex min-h-7 items-center gap-2 px-1 *:data-[slot=button]:rounded-full"><h2 className="flex-1 text-sm font-medium">{title}</h2>{action}</div>}
      <Card className={cn('gap-0 bg-foreground/5! py-0 ring-0 *:relative *:not-first:before:absolute *:not-first:before:inset-x-4 *:not-first:before:top-0 *:not-first:before:h-px *:not-first:before:bg-border', className)}>{children}</Card>
      {(note || below) && <div className="flex items-start gap-4 px-1 *:data-[slot=button]:rounded-full"><p className="flex-1 text-xs text-muted-foreground">{note}</p>{below}</div>}
    </section>
  );
}

/** What every row of a `RowGroup` has at its left: an icon, a title and the line that explains it. */
export const RowWords = ({ icon, avatar, tone, title, isOff, info, detail, note, problem }: { icon?: ReactNode; /** How it stands, at the corner of its icon. */ tone?: Tone; title: ReactNode; /** In the place of the icon, what has a fill of its own: a picture, letters on a color. */ avatar?: ReactNode; /** It does nothing as the rest is now. */ isOff?: boolean; /** More about it, for who wants it. */ info?: string; detail?: ReactNode; /** What it is and not what it says: a path, a login. */ note?: string; problem?: string }) => (
  <>
    {icon && <Tile tone={tone}>{icon}</Tile>}
    {avatar && <ItemMedia aria-hidden className="relative **:data-[slot=avatar]:size-9">{avatar}{tone && <CornerDot tone={tone} />}</ItemMedia>}
    <ItemContent className="min-w-0 gap-0.5">
      <ItemTitle className={cn('max-w-full gap-1.5', isOff && 'text-muted-foreground')}>{title}{info && <InfoTip>{info}</InfoTip>}</ItemTitle>
      {detail && <ItemDescription className="line-clamp-none text-xs wrap-anywhere">{detail}</ItemDescription>}
      {note && <ItemDescription title={note} className="line-clamp-none truncate font-mono text-[0.6875rem]">{note}</ItemDescription>}
      {problem && <ItemDescription role="alert" className="line-clamp-none text-xs text-amber-700 dark:text-amber-400">{problem}</ItemDescription>}
    </ItemContent>
  </>
);

/** What a row is, the line that explains it, and its control at the end. With `htmlFor` its words are the control's label. */
export const Row = ({ title, htmlFor, children, below, ...words }: Parameters<typeof RowWords>[0] & { htmlFor?: string; children?: ReactNode; below?: ReactNode }) => (
  <Item className="min-h-13 rounded-none px-4">
    <RowWords {...words} title={htmlFor ? <Label htmlFor={htmlFor}>{title}</Label> : title} />
    {children && <ItemActions className="max-w-[60%] flex-wrap justify-end **:data-[slot=button]:rounded-full">{children}</ItemActions>}
    {below && <ItemFooter className="block">{below}</ItemFooter>}
  </Item>
);
