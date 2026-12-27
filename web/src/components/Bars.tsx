import { cn } from 'cn';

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
  <div className="flex min-w-0 flex-col gap-0.5 rounded-xl border bg-card p-3">
    <span className="truncate text-xs text-muted-foreground">{name}</span>
    <span className="truncate text-lg font-semibold tabular-nums">{value}</span>
    {note && <span className={cn('truncate text-xs text-muted-foreground', warns && 'text-amber-600 dark:text-amber-500')} title={note}>{note}</span>}
  </div>
);
