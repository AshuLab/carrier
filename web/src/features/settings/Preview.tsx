import type { ReactNode } from 'react';
import * as copy from '../../../../src/client/copy/copy.generated.ts';

/** Where a group shows how its choices look, at its end or before its rows. */
export const Preview = ({ children }: { children: ReactNode }) => (
  <div className="flex flex-col gap-2 px-4 py-3">
    <p className="text-[0.625rem] font-semibold tracking-wider text-muted-foreground uppercase">{copy.piecePreview(navigator.language)}</p>
    <div className="flex justify-center py-2">{children}</div>
  </div>
);
