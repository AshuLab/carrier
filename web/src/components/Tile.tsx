import { cn } from 'cn';
import type { ReactNode } from 'react';
import { ItemMedia } from '@/components/ui/item';
import { Dot, type Tone } from './Dot.tsx';

/** How something stands, over the corner of its picture. */
export const CornerDot = ({ tone }: { tone: Tone }) => <span className="absolute -right-0.5 -bottom-0.5 flex rounded-full ring-2 ring-card"><Dot tone={tone} /></span>;

/** The icon of something outside a row, as big as a row's, with how it stands as a dot at its corner. It says nothing by itself: the words beside it do. */
export const Tile = ({ tone, className, children }: { tone?: Tone; className?: string; children: ReactNode }) => (
  <ItemMedia aria-hidden variant="icon" className={cn("relative size-9 rounded-lg bg-foreground/7 text-muted-foreground [&_svg:not([class*='size-'])]:size-4.5", className)}>{children}{tone && <CornerDot tone={tone} />}</ItemMedia>
);
