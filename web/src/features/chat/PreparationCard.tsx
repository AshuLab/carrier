import { FoldCard, FoldRow } from '@/components/FoldCard';
import { Notice } from '@/components/Notice';
import { useNow } from '@/hooks/use-now';
import type { Preparation, PreparationStep } from '../../core/chat/feed/preparations.ts';
import { codedWords } from '../../../../src/client/copy/coded.ts';
import * as copy from '../../../../src/client/copy/copy.generated.ts';
import { durationWords } from './figures.ts';
import { titleOfPreparation, wordsOfStep } from './preparation-words.ts';

const locale = navigator.language;

/** The steps with which the host made the place a session works in. */
export function PreparationCard({ preparation }: { preparation: Preparation }) {
  const { steps, live, ms } = preparation;
  const failed = steps.some(({ status }) => status === 'failed');
  return (
    <FoldCard status={failed ? 'failed' : live ? 'running' : 'done'} title={titleOfPreparation(preparation)} time={ms !== undefined && ms >= 1000 && durationWords(ms)} startsOpen={live || failed}>
      {steps.map((step) => <Step key={`${step.step} ${step.when} ${step.action}`} step={step} isLive={live && step.status === 'running'} />)}
    </FoldCard>
  );
}

const TIMER_MS = 5_000;
const SLOW_MS = 20_000;
/** One step; one that takes long says for how long, and the wait for the agent why it can be. */
function Step({ step, isLive }: { step: PreparationStep; isLive: boolean }) {
  const ms = useNow(isLive) - step.at;
  const isSlow = isLive && step.step === 'message' && ms >= SLOW_MS;
  return (
    <div>
      <FoldRow status={step.status} title={wordsOfStep(step)} time={isLive && ms >= TIMER_MS && durationWords(ms)} />
      {step.detail && <p className="pl-7 text-xs whitespace-pre-wrap text-muted-foreground">{codedWords(locale, step.detail, step.code, step.params)}</p>}
      {isSlow && <Notice title={copy.epicsPrepStillWaiting(locale, { clock: durationWords(ms) })} className="mt-1">{copy.epicsPrepSlowDetail(locale)}</Notice>}
    </div>
  );
}
