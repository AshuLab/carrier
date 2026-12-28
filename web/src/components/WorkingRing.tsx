import { cn } from 'cn';

const looks = { working: '[--arc:var(--color-violet-500)] dark:[--arc:var(--color-violet-300)]', background: '[--arc:var(--color-sky-600)] dark:[--arc:var(--color-sky-300)]', finished: '[--arc:var(--color-green-500)]' };
export type Turning = keyof typeof looks;

/** The light that goes round a project's tile: while its agent works, while it waits for what it started, and once more when it ends. */
export const WorkingRing = ({ is }: { is: Turning }) => (
  <span aria-hidden className={cn('ring-only pointer-events-none absolute inset-0 overflow-hidden rounded-lg p-0.5', looks[is])}>
    <span className={cn('absolute -inset-1/4 bg-[conic-gradient(transparent_62%,var(--arc)_82%,color-mix(in_oklab,var(--arc)_40%,transparent)_92%,transparent)] motion-reduce:animate-none', is === 'finished' ? 'animate-[spin_0.9s_linear_1]' : 'animate-[spin_3.4s_linear_infinite]')} />
  </span>
);
