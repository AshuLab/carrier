import { cn } from 'cn';
import { CheckIcon, PauseIcon, XIcon } from '@/components/icons';
import type { ReactNode } from 'react';
import * as copy from '../../../../../src/client/copy/copy.generated.ts';
import type { TimelineStep } from './timeline.ts';

const locale = navigator.language;
type Look = { color: string; mark: ReactNode; words: string };
const paused = { color: 'bg-muted-foreground text-background', mark: <PauseIcon className="fill-current" />, words: copy.epicsStepSpokenWaiting(locale) };
const looks: Record<TimelineStep['state'], Look> = {
  done: { color: 'bg-green-600 text-white', mark: <CheckIcon />, words: copy.epicsStepSpokenDone(locale) },
  ready: { color: 'bg-green-600 text-white ring-4 ring-green-600/25', mark: <CheckIcon />, words: copy.epicsStepSpokenDone(locale) },
  cancelled: { color: 'bg-muted-foreground text-background', mark: <XIcon />, words: copy.epicsStepSpokenCancelled(locale) },
  stopped: { color: 'bg-amber-500 text-black', mark: '!', words: copy.epicsStepSpokenInput(locale) },
  queued: paused, waiting: paused, halfway: { ...paused, words: copy.fleetOffHalfway(locale) },
  current: { color: 'border-2 border-blue-600 bg-background', mark: <span className="size-2 rounded-full bg-blue-600" />, words: copy.epicsStepSpokenCurrent(locale) },
  toCome: { color: 'border-2 border-muted-foreground/60 bg-background', mark: null, words: copy.epicsStepSpokenWaiting(locale) },
};

/** Where a step of the timeline is, over its line. */
export function TimelineMark({ step: { state, attention }, className }: { step: Pick<TimelineStep, 'state' | 'attention'>; className?: string }) {
  const { color, mark, words } = state === 'stopped' && attention === 'error' ? { color: 'bg-destructive text-white', mark: '!', words: copy.epicsStepSpokenError(locale) } : looks[state];
  return <span role="img" aria-label={words} title={words} className={cn('relative flex size-5 shrink-0 items-center justify-center rounded-full text-xs font-bold [&_svg]:size-3', color, className)}>{mark}</span>;
}
