import { cn } from 'cn';
import { Progress } from '@/components/ui/progress';

/** How much of something is used, from 0 to 1: `refilling` is the part the next reset gives back, drawn lighter. The number is beside it, in words. */
export const Meter = ({ solid, refilling = 0 }: { solid: number; refilling?: number }) => (
  <span aria-hidden className="relative min-w-12 flex-1">
    {refilling > 0 && <Progress value={Math.min(solid + refilling, 1) * 100} className="**:data-[slot=progress-indicator]:bg-primary/40" />}
    <Progress value={Math.min(solid, 1) * 100} className={cn(refilling > 0 && 'absolute inset-0 **:data-[slot=progress-track]:bg-transparent')} />
  </span>
);
