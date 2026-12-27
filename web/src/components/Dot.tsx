import { cn } from 'cn';
import { useContext } from 'react';
import { BadgeCheckIcon, OctagonAlertIcon, TriangleAlertIcon, type Icon } from './icons.tsx';
import { PieceLook } from './look.ts';

export type Tone = 'attention' | 'good' | 'bad' | 'news' | 'merged' | 'quiet' | 'asleep';
const colors: Record<Tone, string> = { attention: 'bg-amber-500', good: 'bg-green-500', bad: 'bg-destructive', news: 'bg-blue-500', merged: 'bg-purple-500', quiet: 'bg-muted-foreground/50', asleep: 'border border-muted-foreground/50' };
/** The ones only their color would tell apart. */
const shapes: Partial<Record<Tone, { Shape: Icon; color: string }>> = {
  attention: { Shape: TriangleAlertIcon, color: 'text-amber-600 dark:text-amber-500' },
  good: { Shape: BadgeCheckIcon, color: 'text-green-600 dark:text-green-500' },
  bad: { Shape: OctagonAlertIcon, color: 'text-destructive' },
};

/** The state of something as a colored dot, or as a symbol for who asked for shapes. `label` is that state in words; without it, the words are beside the dot. */
export function Dot({ tone, label }: { tone: Tone; label?: string }) {
  const shape = useContext(PieceLook).shapes ? shapes[tone] : undefined;
  const words = label ? { role: 'img', 'aria-label': label, title: label } : { 'aria-hidden': true };
  if (shape) return <span {...words} className={cn('shrink-0', shape.color)}><shape.Shape className="size-3.5" /></span>;
  return <span {...words} className={cn('size-2 shrink-0 rounded-full', colors[tone])} />;
}
