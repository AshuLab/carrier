import { cn } from 'cn';
import type { ReactNode } from 'react';
import { Avatar, AvatarFallback, AvatarGroup } from '@/components/ui/avatar';

const looks = { quiet: 'bg-[color-mix(in_oklab,var(--foreground)_16%,var(--background))] text-foreground/85', thought: 'bg-[color-mix(in_oklab,var(--color-violet-500)_28%,var(--background))] text-violet-700 dark:text-violet-300', failed: 'bg-destructive/18 text-destructive' };
type Props = { tone?: keyof typeof looks; /** What it is, for who stops over it; without it, the words are beside it. */ label?: string; children: ReactNode };

/** What a step was, as an icon in a circle. */
export const StepNode = ({ tone = 'quiet', label, children }: Props) => (
  <Avatar title={label} aria-hidden={label === undefined} className="size-4.5 after:hidden"><AvatarFallback className={cn('[&_svg]:size-2.5 [&_svg]:stroke-2', looks[tone])}>{children}</AvatarFallback></Avatar>
);

/** The kinds of step there were, one over the edge of the next. */
export const StepNodes = ({ children }: { children: ReactNode }) => <AvatarGroup className="-space-x-0.75 *:data-[slot=avatar]:ring-0">{children}</AvatarGroup>;
