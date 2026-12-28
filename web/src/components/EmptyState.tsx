import type { ReactNode } from 'react';
import { Empty, EmptyContent, EmptyDescription, EmptyHeader, EmptyMedia, EmptyTitle } from '@/components/ui/empty';
import { Spinner } from '@/components/ui/spinner';

type Props = { icon?: ReactNode; title: ReactNode; line?: ReactNode; /** Its content is on its way. */ isLoading?: boolean; /** What can be done about it. */ children?: ReactNode; className?: string };

/** Nothing to show, or its content on its way: what it is, why, and what can be done. */
export function EmptyState({ icon, title, line, isLoading, children, className }: Props) {
  return (
    <Empty className={className} role={isLoading ? 'status' : undefined}>
      <EmptyHeader>
        {(isLoading || icon) && <EmptyMedia variant="icon" aria-hidden className="bg-foreground/8">{isLoading ? <Spinner role="presentation" /> : icon}</EmptyMedia>}
        <EmptyTitle>{title}</EmptyTitle>
        {line && <EmptyDescription>{line}</EmptyDescription>}
      </EmptyHeader>
      {children && <EmptyContent>{children}</EmptyContent>}
    </Empty>
  );
}

/** The same in one line, for a list inside the sidebar, a picker or a card. */
export const EmptyLine = ({ children, isLoading }: { children: ReactNode; isLoading?: boolean }) => <p role="status" className="flex items-center gap-2 px-4 py-3 text-sm text-muted-foreground">{isLoading && <Spinner role="presentation" />}{children}</p>;
