import { CheckIcon, XIcon } from 'lucide-react';
import type { ReactNode } from 'react';
import { Spinner } from '@/components/ui/spinner';
import { Trace, TraceCollapsible, TraceCollapsibleContent, TraceCollapsibleTrigger, TraceDescription, TraceIcon, TraceLine, TraceTitle } from '@/components/ui/trace';
import type { Preparation, PreparationStep } from '../../core/chat/feed/preparations.ts';
import { durationWords } from './figures.ts';
import { titleOfPreparation, wordsOfStep } from './preparation-words.ts';

const icons: Record<PreparationStep['status'], ReactNode> = { running: <Spinner />, done: <CheckIcon />, failed: <XIcon /> };

/** The steps with which the host made the place a session works in. */
export function PreparationCard({ preparation }: { preparation: Preparation }) {
  const { steps, live, ms } = preparation;
  const failed = steps.some(({ status }) => status === 'failed');
  return (
    <Trace>
      <TraceCollapsible defaultOpen={live || failed}>
        <TraceCollapsibleTrigger>
          <TraceLine status={failed ? 'error' : live ? 'running' : undefined}>
            <TraceIcon>{failed ? <XIcon /> : live ? <Spinner /> : <CheckIcon />}</TraceIcon>
            <TraceTitle>{titleOfPreparation(preparation)}</TraceTitle>
            <TraceDescription>{ms !== undefined && ms >= 1000 && durationWords(ms)}</TraceDescription>
          </TraceLine>
        </TraceCollapsibleTrigger>
        <TraceCollapsibleContent className="flex flex-col gap-2">
          {steps.map((step) => (
            <div key={`${step.step} ${step.when} ${step.action}`}>
              <TraceLine status={step.status === 'failed' ? 'error' : step.status === 'running' ? 'running' : undefined}><TraceIcon>{icons[step.status]}</TraceIcon><TraceTitle>{wordsOfStep(step)}</TraceTitle></TraceLine>
              {step.detail && <p className="pl-6 text-sm whitespace-pre-wrap">{step.detail}</p>}
            </div>
          ))}
        </TraceCollapsibleContent>
      </TraceCollapsible>
    </Trace>
  );
}
