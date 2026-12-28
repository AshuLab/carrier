import type { ReactNode } from 'react';
import { cn } from 'cn';
import { ToggleGroup, ToggleGroupItem } from '@/components/ui/toggle-group';

type Props<Value extends string | number> = { label: string; value: Value; choices: { value: Value; words: ReactNode }[]; choose(value: Value): void; /** As wide as what it is in, its choices alike. */ isWide?: boolean; disabled?: boolean; /** With no edge, only the chosen one on a fill: over a band or a list. */ isQuiet?: boolean; /** The color of the chosen one, where it says how safe it is. */ tone?: keyof typeof tones };

const tones = {
  success: 'aria-pressed:bg-green-600/15 aria-pressed:text-green-800 dark:aria-pressed:text-green-300',
  warning: 'aria-pressed:bg-amber-500/15 aria-pressed:text-amber-800 dark:aria-pressed:text-amber-300',
  destructive: 'aria-pressed:bg-destructive/15 aria-pressed:text-destructive',
};

/** One of a few that fit side by side. */
export const Segmented = <Value extends string | number>({ label, value, choices, choose, isWide, disabled, isQuiet, tone }: Props<Value>) => (
  <ToggleGroup variant={isQuiet ? 'default' : 'outline'} size="sm" spacing={isQuiet ? 1 : 0} className={isWide ? 'w-full' : undefined} disabled={disabled} aria-label={label} value={[String(value)]} onValueChange={([next]) => {
    const picked = choices.find((one) => String(one.value) === next);
    if (picked) choose(picked.value);
  }}>
    {choices.map((one) => <ToggleGroupItem key={one.value} value={String(one.value)} className={cn(isWide && 'min-w-0 flex-1 shrink', isQuiet && 'h-6 min-w-0 rounded-full! px-2.5 text-xs text-muted-foreground aria-pressed:bg-foreground/10 aria-pressed:text-foreground', tone && tones[tone])}>{isWide ? <span className="truncate">{one.words}</span> : one.words}</ToggleGroupItem>)}
  </ToggleGroup>
);
