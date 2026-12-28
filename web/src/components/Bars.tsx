import { cn } from 'cn';
import type { ReactNode } from 'react';
import { SectionLabel } from './Rows.tsx';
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

/** From nothing to over the highest, in up to five steps of 1, 2 or 5 and its zeros. */
export function roundSteps(highest: number): number[] {
  if (highest <= 0) return [];
  const rough = highest / 4, zeros = 10 ** Math.floor(Math.log10(rough));
  const step = ([1, 2, 5].find((one) => one * zeros >= rough) ?? 10) * zeros;
  return Array.from({ length: Math.ceil(highest / step) + 1 }, (_, at) => at * step);
}

/** Columns side by side, each as high as its share of the highest one. A reader hears each one's words. `scale` says what an amount is, at the lines behind them. */

export function Bars({ label, bars, scale, className = 'h-28' }: { label: string; bars: Bar[]; scale?(amount: number): string; className?: string }) {
  const highest = Math.max(...bars.map(({ value }) => value), 0);
  const lines = scale ? roundSteps(highest) : [];
  const most = lines.at(-1) ?? highest;
  return (
    <div className={cn('relative', scale && 'pr-13.5', className)}>
      {scale && lines.map((amount) => <span key={amount} aria-hidden className="absolute inset-x-0 flex h-0 items-center gap-1.5 text-[0.625rem] text-muted-foreground tabular-nums" style={{ bottom: `${(amount / most) * 100}%` }}><span className="h-px flex-1 bg-border" /><span className="w-12">{scale(amount)}</span></span>)}
      <ul aria-label={label} className="relative flex h-full items-end">
        {bars.map((bar) => (
          <li key={bar.key} title={bar.detail === undefined ? bar.words : undefined} aria-label={bar.detail === undefined ? bar.words : undefined} className={cn('group/bar relative flex h-full min-w-0 flex-1 flex-col justify-end', bar.isBanded && 'bg-muted/60')}>
            <Column bar={bar} height={most === 0 ? 0 : (bar.value / most) * 100} />
            {bar.detail !== undefined && (
              <Popover>
                <PopoverTrigger openOnHover delay={0} tabIndex={-1} aria-label={bar.words} className="absolute inset-0" />
                <PopoverContent side="right" align="start" className="w-52 p-3">{bar.detail}</PopoverContent>
              </Popover>
            )}
            {bar.name && <span aria-hidden className="absolute top-full left-1/2 mt-1.5 -translate-x-1/2 text-[0.625rem] whitespace-nowrap text-muted-foreground">{bar.name}</span>}
          </li>
        ))}
      </ul>
    </div>
  );
}

const Column = ({ bar: { value, parts, isMarked }, height }: { bar: Bar; height: number }) => (
  <span className={cn('flex min-h-0.5 flex-col-reverse mx-[15%] overflow-hidden rounded-t-[2px] group-hover/bar:opacity-70', value === 0 ? 'bg-foreground/16' : parts === undefined && (isMarked === false ? 'bg-primary/40' : 'bg-primary'))} style={{ height: `${height}%` }}>
    {parts?.map((part, at) => <span key={at} style={{ flexGrow: part.value, flexBasis: 0, backgroundColor: part.color }} />)}
  </span>
);

/** The figures of a page, four in a row where they fit. */
export const Figures = ({ children }: { children: ReactNode }) => <div className="@container"><div className="grid grid-cols-2 gap-2.5 @xl:grid-cols-4">{children}</div></div>;

/** A figure with its name. */
export const Figure = ({ name, value, note, warns, isMain }: { name: string; value: string; note?: string; /** Its note is a warning. */ warns?: boolean; /** The one that matters most. */ isMain?: boolean }) => (
  <Card size="sm" className={cn('min-w-0 ring-0', isMain ? 'bg-primary/15!' : 'bg-foreground/5!')}>
    <CardHeader className="gap-0.5 px-3.5">
      <SectionLabel>{name}</SectionLabel>
      <CardTitle title={value} className={cn('truncate leading-7.5 font-bold tabular-nums', value.length > 11 ? 'text-base!' : 'text-2xl!')}>{value}</CardTitle>
      {note && <CardDescription className={cn('truncate text-[0.625rem] leading-4', warns && 'text-amber-600 dark:text-amber-500')} title={note}>{note}</CardDescription>}
    </CardHeader>
  </Card>
);
