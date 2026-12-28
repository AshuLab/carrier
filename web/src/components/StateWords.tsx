import { cn } from 'cn';
import type { ReactNode } from 'react';
import { Dot, type Tone } from './Dot.tsx';

/** How something stands, in words after the dot of their tone. */
export const StateWords = ({ tone, children }: { tone: Tone; children: ReactNode }) => <span className={cn('inline-flex items-center gap-1.5 text-xs whitespace-nowrap', tone === 'attention' ? 'text-amber-700 dark:text-amber-400' : 'text-muted-foreground')}><Dot tone={tone} />{children}</span>;
