import { CircleAlertIcon } from '@/components/icons';
import { useState } from 'react';
import { Problem } from '@/components/Notice';
import { Button } from '@/components/ui/button';
import * as copy from '../../../../../src/client/copy/copy.generated.ts';
import type { QuotaStop } from '../../../core/fleet/epics/quota.ts';
import { useAccounts } from '../accounts.ts';
import type { Times } from '../time-words.ts';
import { AskerTag } from './AskerTag.tsx';
import { AskCard, Choices } from './AskCard.tsx';
import { choiceWords, quotaTitle } from './quota-words.ts';
import { ResumeNotice, useResuming, type ResumeProps } from './ResumeNotice.tsx';
import type { TimelineAgent } from './timeline-agents.ts';

const locale = navigator.language;

/** How an epic that ran out of quota goes on: later, or now with another account. */
export function QuotaPiece({ stop, asker, times, ...resume }: ResumeProps & { stop: QuotaStop; /** The one that ran out. */ asker?: TimelineAgent; times: Times }) {
  const { epic, actions } = resume;
  const { nameOf } = useAccounts();
  const { isResuming, refusal } = useResuming(epic, actions);
  const [chosen, setChosen] = useState<number>();
  const [isSmall, setSmall] = useState(false);
  const choice = chosen === undefined ? undefined : stop.choices[chosen];
  const go = () => void (choice?.do === 'move' ? actions.resume(epic, choice.move) : actions.waitForQuota(epic));
  return (
    <AskCard icon={<CircleAlertIcon />} title={quotaTitle(stop, nameOf, times)} subtitle={copy.epicsQuotaChoose(locale)} isSmall={isSmall} setSmall={setSmall}>
      <Choices options={stop.choices.map((one) => choiceWords(one, stop, nameOf, times))} isChosen={(at) => at === chosen} choose={(at) => setChosen(at === chosen ? undefined : at)} disabled={isResuming} />
      <div className="flex items-center justify-between gap-2">
        {asker ? <AskerTag harnesses={[asker.harness]}>{asker.role}</AskerTag> : <span />}
        <Button size="sm" disabled={choice === undefined || isResuming} onClick={go}>{isResuming ? copy.epicsResuming(locale) : copy.epicsQuotaContinue(locale)}</Button>
      </div>
      {actions.can('resumeEpic') ? <ResumeNotice {...resume} quiet={copy.epicsQuotaUnchanged(locale)} /> : refusal && <Problem>{refusal}</Problem>}
    </AskCard>
  );
}
