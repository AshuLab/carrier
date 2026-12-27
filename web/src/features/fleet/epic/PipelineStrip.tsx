import { cn } from 'cn';
import { CheckIcon, XIcon } from '@/components/icons';
import { Fragment } from 'react';
import { Spinner } from '@/components/ui/spinner';
import * as copy from '../../../core/copy/copy.generated.ts';
import { pipeline, type StepState } from '../../../core/fleet/epics/pipeline.ts';

const locale = navigator.language;
type Steps = ReturnType<typeof pipeline>;
const names: Record<Steps[number]['step'], string> = { queued: copy.epicsStepQueued(locale), ship: copy.sessionPlaceShip(locale), review: copy.epicsStepReviewFix(locale), ready: copy.epicsStepReady(locale) };
const looks: Record<StepState, { words: string; color: string }> = {
  done: { words: copy.epicsStepSpokenDone(locale), color: 'bg-green-600 text-white' }, current: { words: copy.epicsStepSpokenCurrent(locale), color: 'bg-primary text-primary-foreground' },
  waiting: { words: copy.epicsStepSpokenWaiting(locale), color: 'bg-muted text-muted-foreground' }, input: { words: copy.epicsStepSpokenInput(locale), color: 'bg-amber-600 text-white' },
  error: { words: copy.epicsStepSpokenError(locale), color: 'bg-destructive text-white' }, cancelled: { words: copy.epicsStepSpokenCancelled(locale), color: 'bg-muted text-muted-foreground' },
};
function mark(state: StepState, at: number, isWorking: boolean) {
  if (state === 'done') return <CheckIcon />;
  if (state === 'cancelled') return <XIcon />;
  if (state === 'input' || state === 'error') return '!';
  return state === 'current' && isWorking ? <Spinner role="presentation" /> : at + 1;
}

/** Where an epic is in its four steps. `isWorking` when an agent is at the current one. */
export const PipelineStrip = ({ steps, isWorking }: { steps: Steps; isWorking: boolean }) => (
  <ol className="flex min-w-max items-center gap-2 text-sm">
    {steps.map(({ step, state }, at) => (
      <Fragment key={step}>
        {at > 0 && <li aria-hidden className={cn('h-0.5 min-w-2 flex-1 rounded-full', steps[at - 1]!.state === 'done' ? 'bg-green-600' : 'bg-foreground/15')} />}
        <li aria-current={state === 'current' ? 'step' : undefined} title={`${names[step]}: ${looks[state].words}`} className={cn('flex shrink-0 items-center gap-1.5', (state === 'done' || state === 'waiting') && 'text-muted-foreground')}>
          <span aria-hidden className={cn('flex size-5 items-center justify-center rounded-full text-xs font-semibold [&_svg]:size-3', looks[state].color)}>{mark(state, at, isWorking)}</span>
          {names[step]}<span className="sr-only">{looks[state].words}</span>
        </li>
      </Fragment>
    ))}
  </ol>
);
