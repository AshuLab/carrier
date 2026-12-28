import type { CSSProperties, ReactNode } from 'react';
import { Badge } from '@/components/ui/badge';
import { semantic } from '../../../design/tokens.json';

const colors = { ...semantic.toolCall, attention: semantic.status.attention };
export type ChipColor = keyof typeof colors;

/** What the agent waits on now, by the color of its kind. */
export const KindChip = ({ color, icon, children }: { color: ChipColor; icon?: ReactNode; children: ReactNode }) => (
  <Badge style={{ '--tint': colors[color].light, '--tint-dark': colors[color].dark } as CSSProperties} className="h-4.5 max-w-40 gap-1 bg-(--tint)/15 px-1.5 text-[0.6875rem] font-semibold text-(--tint) dark:bg-(--tint-dark)/18 dark:text-(--tint-dark)">{icon}<span className="truncate">{children}</span></Badge>
);
