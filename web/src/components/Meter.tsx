import { cn } from 'cn';
import { Progress } from '@/components/ui/progress';
import { NEAR } from '../core/usage/quotas.ts';

/** How much of something is used, from 0 to 1, in orange when it is about to run out: `refilling` is the part the next reset gives back, drawn in stripes. The number is beside it, in words. */
export const Meter = ({ solid, refilling = 0 }: { solid: number; refilling?: number }) => (
  <span aria-hidden className={cn('relative min-w-12 flex-1 [--bar:var(--primary)]', solid + refilling >= NEAR && '[--bar:var(--color-amber-500)]')}>
    {refilling > 0 && <Progress value={Math.min(solid + refilling, 1) * 100} className="**:data-[slot=progress-indicator]:bg-transparent **:data-[slot=progress-indicator]:bg-[repeating-linear-gradient(-45deg,var(--bar)_0_3px,color-mix(in_oklab,var(--bar)_50%,transparent)_3px_6px)]" />}
    <Progress value={Math.min(solid, 1) * 100} className={cn('**:data-[slot=progress-indicator]:bg-(--bar)', refilling > 0 && 'absolute inset-0 **:data-[slot=progress-track]:bg-transparent')} />
  </span>
);
