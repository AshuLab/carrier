import { cn } from 'cn';

const looks = { working: '[--arc:var(--color-violet-500)] dark:[--arc:var(--color-violet-300)]', waiting: '[--arc:var(--color-amber-500)]' };
export type Glow = keyof typeof looks;

/** The light that goes round the edge of what works now, or waits for the person. What it is in is `relative`, and gives it its corners. */
export const GlowEdge = ({ is }: { is: Glow }) => <span aria-hidden className={cn('ring-only glow pointer-events-none absolute inset-0 rounded-[inherit] p-px', looks[is])} />;
