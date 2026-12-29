import type { ComponentProps, ReactNode } from 'react';
import { PickLine } from '@/components/PickLine';
import { Button } from '@/components/ui/button';
import * as copy from '../../../../src/client/copy/copy.generated.ts';

const locale = navigator.language;

/** The places to pick from, as tall whatever they are. */
export const PickList = ({ children }: { children: ReactNode }) => <ul className="h-80 overflow-y-auto">{children}</ul>;
export const Pick = (line: ComponentProps<typeof PickLine>) => <li className="flex"><PickLine {...line} /></li>;

/** Where on the host what is picked will be, and the way to have it elsewhere. */
export const Destination = ({ children, change, label }: { children: ReactNode; /** Absent where it cannot be changed. */ change?(): void; label?: string }) => (
  <div className="flex min-h-7 items-center gap-2 text-xs text-muted-foreground">
    <p className="min-w-0 flex-1 wrap-anywhere">{children}</p>
    {change && <Button variant="outline" size="xs" aria-label={label} onClick={change}>{copy.projectsChooseEllipsis(locale)}</Button>}
  </div>
);
