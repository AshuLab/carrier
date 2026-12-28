import type { ReactNode } from 'react';
import { Button } from '@/components/ui/button';

type Props = { icon?: ReactNode; words: ReactNode; detail?: ReactNode; /** Badges and marks, after everything. */ end?: ReactNode; stacked?: boolean; off?: boolean; pick?(): void };

/** One thing to pick in a list, with what says more of it at its end or, `stacked`, under it. */
export const PickLine = ({ icon, words, detail, end, stacked, off, pick }: Props) => (
  <Button variant="ghost" className="h-auto min-h-8 min-w-0 flex-1 shrink justify-start gap-2 px-2 py-1.5 text-left font-normal" disabled={off} onClick={pick}>
    {icon}
    <span className={stacked ? 'flex min-w-0 flex-1 flex-col' : 'flex min-w-0 flex-1 items-baseline gap-2'}>
      <span className="truncate">{words}</span>{detail && <span className={stacked ? 'truncate text-xs text-muted-foreground' : 'ml-auto max-w-1/2 shrink-0 truncate text-xs text-muted-foreground tabular-nums'}>{detail}</span>}
    </span>
    {end && <span className="flex shrink-0 items-center gap-1.5">{end}</span>}
  </Button>
);
