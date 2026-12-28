import type { ReactNode } from 'react';
import { cn } from 'cn';
import { ToggleGroup, ToggleGroupItem } from '@/components/ui/toggle-group';

type Props<Value extends string | number> = { label: string; value: Value; choices: { value: Value; words: ReactNode }[]; choose(value: Value): void; /** As wide as what it is in, its choices alike. */ isWide?: boolean; disabled?: boolean; /** With no groove round it: over a band or a list. */ isQuiet?: boolean; /** The color of the chosen one, where it says how safe it is. */ tone?: keyof typeof tones };

const tones = {
  success: 'aria-pressed:bg-green-600/15 aria-pressed:text-green-800 dark:aria-pressed:text-green-300',
  warning: 'aria-pressed:bg-amber-500/15 aria-pressed:text-amber-800 dark:aria-pressed:text-amber-300',
  destructive: 'aria-pressed:bg-destructive/15 aria-pressed:text-destructive',
};

/** One of a few that fit side by side. */
export const Segmented = <Value extends string | number>({ label, value, choices, choose, isWide, disabled, isQuiet, tone }: Props<Value>) => (
  <ToggleGroup size="sm" spacing={isQuiet ? 1 : 0.5} className={cn('rounded-full!', isWide && 'w-full', isQuiet || 'bg-foreground/6 p-0.5')} disabled={disabled} aria-label={label} value={[String(value)]} onValueChange={([next]) => {
    const picked = choices.find((one) => String(one.value) === next);
    if (picked) choose(picked.value);
  }}>
    {choices.map((one) => <ToggleGroupItem key={one.value} value={String(one.value)} className={cn('h-6 min-w-0 rounded-full! px-3 text-xs text-muted-foreground aria-pressed:bg-foreground/12 aria-pressed:text-foreground', isWide && 'flex-1 shrink px-2', isQuiet && 'px-2.5 aria-pressed:bg-foreground/10', tone && tones[tone])}>{isWide ? <span className="truncate">{one.words}</span> : one.words}</ToggleGroupItem>)}
  </ToggleGroup>
);
