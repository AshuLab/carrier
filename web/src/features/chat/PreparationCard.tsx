import { FoldCard, FoldRow } from '@/components/FoldCard';
import type { Preparation } from '../../core/chat/feed/preparations.ts';
import { durationWords } from './figures.ts';
import { titleOfPreparation, wordsOfStep } from './preparation-words.ts';

/** The steps with which the host made the place a session works in. */
export function PreparationCard({ preparation }: { preparation: Preparation }) {
  const { steps, live, ms } = preparation;
  const failed = steps.some(({ status }) => status === 'failed');
  return (
    <FoldCard status={failed ? 'failed' : live ? 'running' : 'done'} title={titleOfPreparation(preparation)} time={ms !== undefined && ms >= 1000 && durationWords(ms)} startsOpen={live || failed}>
      {steps.map((step) => (
        <div key={`${step.step} ${step.when} ${step.action}`}>
          <FoldRow status={step.status} title={wordsOfStep(step)} />
          {step.detail && <p className="pl-7 whitespace-pre-wrap text-muted-foreground">{step.detail}</p>}
        </div>
      ))}
    </FoldCard>
  );
}
