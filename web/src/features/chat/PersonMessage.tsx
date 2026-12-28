import type { ReactNode } from 'react';
import { Bubble, BubbleContent } from '@/components/ui/bubble';
import { Message, MessageContent } from '@/components/ui/message';

/** What the person wrote, on a tint of the accent. */
export const PersonBubble = ({ children }: { children: ReactNode }) => <Bubble align="end" variant="secondary"><BubbleContent className="bg-primary/10! px-3.5 py-1.5 dark:bg-primary/16!">{children}</BubbleContent></Bubble>;

/** A message of the person the host has not recorded yet. */
export const PersonMessage = ({ isSending = false, children }: { isSending?: boolean; children: ReactNode }) => (
  <Message align="end" className={isSending ? 'opacity-60' : undefined}><MessageContent><PersonBubble>{children}</PersonBubble></MessageContent></Message>
);
