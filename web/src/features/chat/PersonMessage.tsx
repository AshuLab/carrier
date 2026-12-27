import type { ReactNode } from 'react';
import { Bubble, BubbleContent } from '@/components/ui/bubble';
import { Message, MessageContent } from '@/components/ui/message';

/** A message of the person the host has not recorded yet. */
export const PersonMessage = ({ isSending = false, children }: { isSending?: boolean; children: ReactNode }) => (
  <Message align="end" className={isSending ? 'opacity-60' : undefined}><MessageContent><Bubble align="end" variant="secondary"><BubbleContent>{children}</BubbleContent></Bubble></MessageContent></Message>
);
