import type { ReactNode } from 'react';
import { LockIcon } from '@/components/icons';
import { Card } from '@/components/ui/card';

/** In the place of the message box where the person only reads: why, and the way back. */
export const ReadOnlyNote = ({ words, children }: { words: string; children?: ReactNode }) => (
  <Card size="sm" className="min-h-11 flex-row items-center gap-2.5 py-1.5 pr-2.5 pl-3.5 text-[0.78125rem] text-muted-foreground">
    <LockIcon className="size-3 shrink-0" />
    <p className="min-w-0 flex-1 truncate">{words}</p>
    {children}
  </Card>
);
