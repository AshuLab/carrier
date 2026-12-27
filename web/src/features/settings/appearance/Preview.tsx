import type { ReactNode } from 'react';

/** Where a group shows how its choices look, at its end or before its rows. */
export const Preview = ({ children }: { children: ReactNode }) => <div className="flex justify-center bg-muted/40 px-4 py-5">{children}</div>;
