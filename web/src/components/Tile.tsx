import type { ReactNode } from 'react';

/** The icon at the left of a row or over an empty state. It says nothing by itself: the words beside it do. */
export const Tile = ({ children }: { children: ReactNode }) => <span aria-hidden className="flex size-8 shrink-0 items-center justify-center rounded-lg bg-muted text-muted-foreground [&_svg]:size-4">{children}</span>;
