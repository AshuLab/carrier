import type { ReactElement, ReactNode } from 'react';
import { HoverCard, HoverCardContent, HoverCardTrigger } from '@/components/ui/hover-card';

/** More of a row of the sidebar, for who stops on it. `children` are the row's own. */
export const PeekCard = ({ trigger, children, card }: { trigger: ReactElement; children: ReactNode; card: ReactNode }) => (
  <HoverCard>
    <HoverCardTrigger delay={700} render={trigger}>{children}</HoverCardTrigger>
    <HoverCardContent side="right" align="start" className="flex w-80 flex-col gap-3 p-3.5">{card}</HoverCardContent>
  </HoverCard>
);
