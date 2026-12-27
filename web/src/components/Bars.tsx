import { cn } from 'cn';
import { Card, CardDescription, CardHeader, CardTitle } from '@/components/ui/card';

export type Bar = { key: string; /** What it says when it is pointed at. */ words: string; value: number; parts?: { value: number; color: string }[]; isMarked?: boolean };

/** Columns side by side, each as high as its share of the highest one. A reader hears each one's words. */
export function Bars({ label, bars, className = 'h-28' }: { label: string; bars: Bar[]; className?: string }) {
  const most = Math.max(...bars.map(({ value }) => value), 0);
  return (
    <ul aria-label={label} className={cn('flex items-end gap-px', className)}>
      {bars.map(({ key, words, value, parts, isMarked }) => (
        <li key={key} title={words} aria-label={words} className="group/bar flex h-full min-w-0 flex-1 flex-col justify-end">
          <span className={cn('flex min-h-px flex-col-reverse overflow-hidden rounded-t-sm group-hover/bar:opacity-70', value === 0 ? 'bg-border' : parts === undefined && (isMarked === false ? 'bg-primary/40' : 'bg-primary'))} style={{ height: `${most === 0 ? 0 : (value / most) * 100}%` }}>
            {parts?.map((part, at) => <span key={at} style={{ flexGrow: part.value, flexBasis: 0, backgroundColor: part.color }} />)}
          </span>
        </li>
      ))}
    </ul>
  );
}

/** A figure with its name. */
export const Figure = ({ name, value, note, warns }: { name: string; value: string; note?: string; /** Its note is a warning. */ warns?: boolean }) => (
  <Card size="sm" className="min-w-0">
    <CardHeader>
      <CardDescription className="truncate text-xs">{name}</CardDescription>
      <CardTitle className="truncate tabular-nums">{value}</CardTitle>
      {note && <CardDescription className={cn('truncate text-xs', warns && 'text-amber-600 dark:text-amber-500')} title={note}>{note}</CardDescription>}
    </CardHeader>
  </Card>
);
