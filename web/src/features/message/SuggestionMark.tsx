import { cn } from 'cn';
import { AccountMark } from '@/components/AccountMark';
import { createElement } from 'react';
import { ChevronRightIcon, MessageSquareIcon, ServerIcon, SparklesIcon } from '@/components/icons';
import { markOf } from '@/components/marks';
import { Avatar, AvatarBadge, AvatarFallback } from '@/components/ui/avatar';
import type { Suggestion } from './useSuggestions.ts';

/** The color of each kind of thing a message can name. */
export const looks = {
  skill: 'bg-purple-500/15 text-purple-700 dark:text-purple-300', command: 'bg-teal-500/15 text-teal-700 dark:text-teal-300',
  session: 'bg-primary/15 text-primary', agent: 'bg-foreground/10 text-foreground/80', host: 'bg-primary/15 text-primary',
};

/** Before what is offered: its kind by its color, whose agent it is, a session with a dot while it does something, or the mark of a host. */
export const SuggestionMark = ({ suggestion: { kind, account, does, icon } }: { suggestion: Suggestion }) => (
  <Avatar aria-hidden className="size-5.5 rounded-md after:hidden">
    <AvatarFallback className={cn('rounded-md [&_svg]:size-3', looks[kind])}>{account ? <AccountMark account={account} className="size-3!" /> : kind === 'skill' ? <SparklesIcon /> : kind === 'command' ? <ChevronRightIcon /> : kind === 'host' ? createElement(markOf(icon) ?? ServerIcon) : <MessageSquareIcon />}</AvatarFallback>
    {does && <AvatarBadge className={cn('size-2!', does === 'waiting' ? 'bg-amber-500' : 'bg-green-500')} />}
  </Avatar>
);
