import type { ReactNode } from 'react';
import type { Navigation } from '../../core/app/navigation.ts';
import { PageHeader } from './PageHeader.tsx';

/** A page whose content has no design yet, drawn as it is under the header. */
export const PlainPage = ({ where, title, children }: { where: Navigation; title: string; children: ReactNode }) => (
  <>
    <PageHeader where={where} title={title} />
    <div className="undesigned min-h-0 flex-1 overflow-y-auto p-6">{children}</div>
  </>
);
