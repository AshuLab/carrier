import { CircleQuestionMarkIcon } from '@/components/icons';
import { useContext, useEffect, useMemo, useSyncExternalStore } from 'react';
import { Problem } from '@/components/Notice';
import { Spinner } from '@/components/ui/spinner';
import * as copy from '../../../../../src/client/copy/copy.generated.ts';
import { canSend, hasDraft, type AnswerBox, type EpicAnswers } from '../../../core/fleet/epics/answers.ts';
import type { HostConnection } from '../../../../../src/client/host/host.ts';
import type { Preferences } from '../../../../../src/client/preferences/preferences.ts';
import { MessageFrame } from '../../message/MessageFrame.tsx';
import { SendButton } from '../../message/SendButton.tsx';
import { epicName } from '../../../core/fleet/epics/actions.ts';
import { Writing } from '../writing.ts';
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
  const { dictation, openDictation, aside } = useContext(Writing);
  const drafts = useMemo(() => aside && { aside, box: { state: () => ({ ...box.state(), references: [] }), files: box.files, replace: box.replace }, origin: epicName(box.epic) }, [aside, box]);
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
          dictation={dictation} openDictation={openDictation} drafts={drafts}
          send={() => void (isResuming || box.send(question))}
          tools={isDisagreement ? <AskerTag harnesses={both}>{copy.epicsAnswerBoth(locale)}</AskerTag> : asker && <AskerTag harnesses={[asker.harness]}>{asker.role}</AskerTag>}
          actions={<SendButton label={copy.epicsAnswerSend(locale)} disabled={canSend(written) === false || isResuming} />}
        />
      </fieldset>
      {phase.is !== 'idle' && <p role="status" className="flex items-center gap-2 text-xs text-muted-foreground"><Spinner role="presentation" />{phase.is === 'sending' ? copy.epicsAnswerSending(locale) : copy.epicsAnswerChecking(locale)}</p>}
      {problem && <Problem>{problem}</Problem>}
      <ResumeNotice {...resume} quiet={isDisagreement ? copy.epicsAnswerDecideNothing(locale) : copy.epicsAnswerAlreadyDid(locale)} blocked={phase.is === 'sending' ? copy.epicsAnswerSending(locale) : hasDraft(written) ? copy.epicsAnswerResumeBlocked(locale) : undefined} />
    </AskCard>
  );
}
