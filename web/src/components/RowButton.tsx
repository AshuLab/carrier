import { cn } from 'cn';
import type { ComponentProps } from 'react';
import { Button } from '@/components/ui/button';

/** The words of a row, that press the whole of it: the row is `relative`, and so are its other buttons. It does not move when pressed, or the press would miss it. */
export const RowButton = ({ className, ...props }: ComponentProps<typeof Button>) => (
  <Button variant="link" className={cn('h-auto min-w-0 shrink justify-start rounded-none border-0 p-0 text-left text-foreground hover:no-underline after:absolute after:inset-0 after:rounded-md focus-visible:ring-0 focus-visible:after:ring-3 focus-visible:after:ring-ring/50 active:not-aria-[haspopup]:translate-none', className)} {...props} />
);
