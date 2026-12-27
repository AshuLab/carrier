import type { ReactNode } from 'react';
import { ItemMedia } from '@/components/ui/item';

/** The icon of something outside a row, as big as a row's. It says nothing by itself: the words beside it do. */
export const Tile = ({ children }: { children: ReactNode }) => <ItemMedia aria-hidden variant="icon" className="size-8 rounded-lg bg-muted text-muted-foreground">{children}</ItemMedia>;
