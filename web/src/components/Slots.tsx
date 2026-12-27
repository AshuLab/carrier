import { cn } from 'cn';

/** Places that are taken out of the ones there are, a bar for each. The number is beside them. */
export const Slots = ({ busy, total, isHeld }: { busy: number; total: number; /** What is in them waits. */ isHeld?: boolean }) => (
  <span aria-hidden className="flex flex-1 gap-1">
    {Array.from({ length: total }, (_, at) => <span key={at} className={cn('h-1 flex-1 rounded-full bg-foreground/15', at < busy && (isHeld ? 'bg-amber-500' : 'bg-green-500'))} />)}
  </span>
);
