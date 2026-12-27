import type { ReactNode } from 'react';
import { ToggleGroup, ToggleGroupItem } from '@/components/ui/toggle-group';

type Props<Value extends string | number> = { label: string; value: Value; choices: { value: Value; words: ReactNode }[]; choose(value: Value): void };

/** One of a few that fit side by side. */
export const Segmented = <Value extends string | number>({ label, value, choices, choose }: Props<Value>) => (
  <ToggleGroup variant="outline" size="sm" spacing={0} aria-label={label} value={[String(value)]} onValueChange={([next]) => {
    const picked = choices.find((one) => String(one.value) === next);
    if (picked) choose(picked.value);
  }}>
    {choices.map((one) => <ToggleGroupItem key={one.value} value={String(one.value)}>{one.words}</ToggleGroupItem>)}
  </ToggleGroup>
);
