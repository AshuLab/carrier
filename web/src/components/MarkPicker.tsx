import { cn } from 'cn';
import type { ReactNode } from 'react';
import { Button } from '@/components/ui/button';
import { Popover, PopoverContent, PopoverTrigger } from '@/components/ui/popover';
import { ToggleGroup, ToggleGroupItem } from '@/components/ui/toggle-group';
import * as copy from '../core/copy/copy.generated.ts';

type Mark<Value extends string> = { value: Value; words: string; mark: ReactNode };
type GridProps<Value extends string> = { label: string; value: Value; choices: Mark<Value>[]; choose(value: Value): void };

/** Icons or colors, all in sight; the name of each is what the pointer and a reader get. */
export const MarkGrid = <Value extends string>({ label, value, choices, choose }: GridProps<Value>) => (
  <ToggleGroup aria-label={label} spacing={1} className="grid grid-cols-9" value={[value]} onValueChange={([next]) => {
    const picked = choices.find((one) => one.value === next);
    if (picked) choose(picked.value);
  }}>
    {choices.map((one) => <ToggleGroupItem key={one.value} value={one.value} title={one.words} aria-label={one.words} className="size-8 min-w-0 p-0 ring-primary aria-pressed:bg-primary/15 aria-pressed:ring-[1.5px]">{one.mark}</ToggleGroupItem>)}
  </ToggleGroup>
);

/** The icon or the color something has, and the button that opens the others. */
export function MarkPicker<Value extends string>({ shown, className, ...grid }: GridProps<Value> & { /** How it looks now. */ shown: ReactNode; className?: string }) {
  return (
    <Popover>
      <span aria-hidden className={cn('grid size-7 place-items-center rounded-md bg-foreground/7', className)}>{shown}</span>
      <PopoverTrigger render={<Button size="sm" variant="secondary" className="rounded-full" />} aria-label={`${grid.label}: ${grid.choices.find(({ value }) => value === grid.value)?.words ?? ''}`}>{copy.providersChange(navigator.language)}</PopoverTrigger>
      <PopoverContent align="end" className="w-auto p-2.5"><MarkGrid {...grid} /></PopoverContent>
    </Popover>
  );
}
