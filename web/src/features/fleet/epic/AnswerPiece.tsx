import { ArrowUpIcon, CircleQuestionMarkIcon } from '@/components/icons';
import { useEffect, useSyncExternalStore } from 'react';
import { Problem } from '@/components/Notice';
import { InputGroupButton } from '@/components/ui/input-group';
import { Spinner } from '@/components/ui/spinner';
import * as copy from '../../../core/copy/copy.generated.ts';
import { canSend, hasDraft, type AnswerBox, type EpicAnswers } from '../../../core/fleet/epics/answers.ts';
import type { HostConnection } from '../../../core/host/host.ts';
import type { Preferences } from '../../../core/preferences/preferences.ts';
import { MessageFrame } from '../../message/MessageFrame.tsx';
import { answerProblem, type Question } from './answer-words.ts';
import { AskerTag } from './AskerTag.tsx';
import { AskCard, Choices } from './AskCard.tsx';
import { ResumeNotice, useResuming, type ResumeProps } from './ResumeNotice.tsx';
import type { TimelineAgent } from './timeline-agents.ts';

const locale = navigator.language;
type Props = ResumeProps & { question: Question; box: AnswerBox; answers: EpicAnswers; asker?: TimelineAgent; host: HostConnection; chosen: Preferences };
const focusBox = () => requestAnimationFrame(() => document.getElementById('message')?.focus());

/** What an agent asks and the box that answers it: one of its options, words, files, or all of them. */
export function AnswerPiece({ question, box, answers, asker, host, chosen, ...resume }: Props) {
  const written = useSyncExternalStore(box.subscribe, box.state);
  const { isResuming } = useResuming(resume.epic, resume.actions);
  const { phase, isSmall, option, side } = written;
  const { title, subtitle, words, options, isDisagreement, both } = question;
  const setSmall = (next: boolean) => {
    box.setSmall(next);
    if (next === false) focusBox();
  };
  useEffect(() => {
    if (answers.takeFocus(box.epic)) setSmall(false);
  }, [box]);
  const problem = phase.is === 'idle' ? answerProblem(written) : undefined;
  const label = isDisagreement ? copy.epicsAnswerPlaceholderDecision(locale) : options.length > 0 ? copy.epicsAnswerPlaceholderDetail(locale) : copy.epicsAnswerPlaceholder(locale);
  return (
    <AskCard icon={<CircleQuestionMarkIcon />} title={title} subtitle={subtitle} isSmall={isSmall} setSmall={setSmall}>
      {words && <p tabIndex={0} className="max-h-55 overflow-y-auto text-sm wrap-anywhere whitespace-pre-wrap">{words}</p>}
      {options.length > 0 && (
        <Choices
          options={options} isLong={isDisagreement} disabled={phase.is !== 'idle' || isResuming}
          isChosen={(at) => (options[at]!.side ? options[at]!.side === side : options[at]!.title === option)}
          choose={(at) => {
            const { side: taken, title: picked } = options[at]!;
            if (taken) box.chooseSide(taken);
            else box.chooseOption(picked);
            focusBox();
          }}
        />
      )}
      <fieldset disabled={phase.is === 'sending' || isResuming} aria-label={copy.epicsAnswerBox(locale)} className="min-w-0">
        <MessageFrame
          host={host} box={box} written={written} label={label} noFolders={copy.epicsAnswerNoFolders(locale)} chosen={chosen} escape={() => setSmall(true)}
          send={() => void (isResuming || box.send(question))}
          tools={isDisagreement ? <AskerTag harnesses={both}>{copy.epicsAnswerBoth(locale)}</AskerTag> : asker && <AskerTag harnesses={[asker.harness]}>{asker.role}</AskerTag>}
          actions={<InputGroupButton type="submit" variant="default" size="icon-sm" className="rounded-full" aria-label={copy.epicsAnswerSend(locale)} title={copy.epicsAnswerSend(locale)} disabled={canSend(written) === false || isResuming}><ArrowUpIcon /></InputGroupButton>}
        />
      </fieldset>
      {phase.is !== 'idle' && <p role="status" className="flex items-center gap-2 text-xs text-muted-foreground"><Spinner role="presentation" />{phase.is === 'sending' ? copy.epicsAnswerSending(locale) : copy.epicsAnswerChecking(locale)}</p>}
      {problem && <Problem>{problem}</Problem>}
      <ResumeNotice {...resume} quiet={isDisagreement ? copy.epicsAnswerDecideNothing(locale) : copy.epicsAnswerAlreadyDid(locale)} blocked={phase.is === 'sending' ? copy.epicsAnswerSending(locale) : hasDraft(written) ? copy.epicsAnswerResumeBlocked(locale) : undefined} />
    </AskCard>
  );
}
