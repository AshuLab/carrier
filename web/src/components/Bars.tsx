import { cn } from 'cn';
import type { ReactNode } from 'react';
import { Card, CardDescription, CardHeader, CardTitle } from '@/components/ui/card';
import { Popover, PopoverContent, PopoverTrigger } from '@/components/ui/popover';

export type Bar = {
  key: string;
  /** What it says when it is pointed at. */
  words: string;
  value: number;
  parts?: { value: number; color: string }[];
  isMarked?: boolean;
  /** What it opens when it is pointed at, instead of its words; a click keeps it open. */
  detail?: ReactNode;
  /** Written under it. */
  name?: string;
  /** Has a faint band behind. */
  isBanded?: boolean;
};

/** Columns side by side, each as high as its share of the highest one. A reader hears each one's words. `scale` is what the top and the middle are worth. */
export function Bars({ label, bars, scale, className = 'h-28' }: { label: string; bars: Bar[]; scale?: [top: string, middle: string]; className?: string }) {
  const most = Math.max(...bars.map(({ value }) => value), 0);
  return (
    <div className={cn('relative', scale && 'pr-14', className)}>
      {scale?.map((words, at) => <span key={at} aria-hidden className="absolute inset-x-0 border-t border-dashed text-right text-xs text-muted-foreground tabular-nums" style={{ top: `${at * 50}%` }}>{words}</span>)}
      <ul aria-label={label} className="relative flex h-full items-end gap-px">
        {bars.map((bar) => (
          <li key={bar.key} title={bar.detail === undefined ? bar.words : undefined} aria-label={bar.detail === undefined ? bar.words : undefined} className={cn('group/bar relative flex h-full min-w-0 flex-1 flex-col justify-end', bar.isBanded && 'bg-muted/60')}>
            <Column bar={bar} height={most === 0 ? 0 : (bar.value / most) * 100} />
            {bar.detail !== undefined && (
              <Popover>
                <PopoverTrigger openOnHover delay={0} tabIndex={-1} aria-label={bar.words} className="absolute inset-0" />
                <PopoverContent side="right" align="start" className="w-52 p-3">{bar.detail}</PopoverContent>
              </Popover>
            )}
            {bar.name && <span aria-hidden className="absolute top-full left-0 mt-1 text-xs whitespace-nowrap text-muted-foreground">{bar.name}</span>}
          </li>
        ))}
      </ul>
    </div>
  );
}

const Column = ({ bar: { value, parts, isMarked }, height }: { bar: Bar; height: number }) => (
  <span className={cn('flex min-h-px flex-col-reverse overflow-hidden rounded-t-sm group-hover/bar:opacity-70', value === 0 ? 'bg-border' : parts === undefined && (isMarked === false ? 'bg-primary/40' : 'bg-primary'))} style={{ height: `${height}%` }}>
    {parts?.map((part, at) => <span key={at} style={{ flexGrow: part.value, flexBasis: 0, backgroundColor: part.color }} />)}
  </span>
);

/** A figure with its name. */
export const Figure = ({ name, value, note, warns, isMain }: { name: string; value: string; note?: string; /** Its note is a warning. */ warns?: boolean; /** The one that matters most. */ isMain?: boolean }) => (
  <Card size="sm" className={cn('min-w-0 ring-0', isMain ? 'bg-primary/15!' : 'bg-foreground/5!')}>
    <CardHeader>
      <CardDescription className="truncate text-[0.625rem] font-semibold tracking-wide uppercase">{name}</CardDescription>
      <CardTitle className="truncate text-2xl leading-tight font-semibold tabular-nums">{value}</CardTitle>
      {note && <CardDescription className={cn('truncate text-xs', warns && 'text-amber-600 dark:text-amber-500')} title={note}>{note}</CardDescription>}
    </CardHeader>
  </Card>
);
