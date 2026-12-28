import type { Attention, EpicRow } from './rows.ts';

const steps = ['build', 'review', 'ready'] as const;
export type StepState = 'done' | 'current' | 'waiting' | 'cancelled' | Attention;

/** Where an epic is in its three steps. `isHalted`: Fleet stopped, and nobody is at it. */
export function pipeline(row: EpicRow, isHalted = false): { step: (typeof steps)[number]; state: StepState }[] {
  const upTo = (at: number, here: StepState) => steps.map((step, index) => ({ step, state: index < at ? ('done' as const) : index === at ? here : ('waiting' as const) }));
  switch (row.state) {
    case 'waiting': return upTo(0, 'waiting');
    case 'ready': case 'done': return upTo(steps.length, 'done');
    case 'cancelled': return upTo(0, 'cancelled');
    default: return upTo(row.epic.stage === 'review' || row.epic.stage === 'fix' ? 1 : 0, isHalted ? 'waiting' : row.state === 'needsYou' ? row.attention : row.state === 'resting' ? 'waiting' : 'current');
  }
}
