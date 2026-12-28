import { cn } from 'cn';

type Props = { busy: number; total: number; /** What is in them waits. */ isHeld?: boolean; /** Of steps, how the one after the ones taken is: somebody is at it, or it stopped there. */ next?: 'current' | 'stopped' | 'failed'; tone?: 'primary'; className?: string };
const nexts = { current: 'bg-blue-500', stopped: 'bg-amber-500', failed: 'bg-destructive' };

/** Places that are taken out of the ones there are, or steps that are over, a bar for each. The number is beside them. */
export const Slots = ({ busy, total, isHeld, next, tone, className }: Props) => (
  <span aria-hidden className={cn('flex flex-1 gap-1', className)}>
    {Array.from({ length: total }, (_, at) => <span key={at} className={cn('h-1 flex-1 rounded-full bg-foreground/15', at < busy ? (isHeld ? 'bg-amber-500' : tone ? 'bg-primary' : 'bg-green-500') : at === busy && next && nexts[next])} />)}
  </span>
);
