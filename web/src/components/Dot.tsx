import { cn } from 'cn';

export type Tone = 'attention' | 'good' | 'bad' | 'news' | 'quiet' | 'asleep';
const colors: Record<Tone, string> = { attention: 'bg-amber-500', good: 'bg-green-500', bad: 'bg-destructive', news: 'bg-blue-500', quiet: 'bg-muted-foreground/50', asleep: 'border border-muted-foreground/50' };

/** The state of something as a colored dot. `label` is that state in words; without it, the words are beside the dot. */
export const Dot = ({ tone, label }: { tone: Tone; label?: string }) => <span {...(label ? { role: 'img', 'aria-label': label, title: label } : { 'aria-hidden': true })} className={cn('size-2 shrink-0 rounded-full', colors[tone])} />;
