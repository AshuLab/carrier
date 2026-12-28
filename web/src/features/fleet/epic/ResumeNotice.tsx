import { PlayIcon } from '@/components/icons';
import { useSyncExternalStore } from 'react';
import { useAsk } from '@/components/Ask';
import { Notice, Problem } from '@/components/Notice';
import { Button } from '@/components/ui/button';
import * as copy from '../../../../../src/client/copy/copy.generated.ts';
import { epicName, RESUME, type EpicActions } from '../../../core/fleet/epics/actions.ts';
import { attentionOf, type ActiveEpic } from '../../../core/fleet/epics/rows.ts';
import { resumeDoes, resumeRefusal, stopNotice } from './resume-words.ts';

const locale = navigator.language;
export type ResumeProps = { epic: ActiveEpic; actions: EpicActions; isStopping: boolean; isOff: boolean };

/** Whether an epic is on its way back, and why it could not. */
export function useResuming(epic: ActiveEpic, actions: EpicActions) {
  const { resuming } = useSyncExternalStore(actions.subscribe, actions.state);
  const { problems, saving } = useSyncExternalStore(actions.changes.subscribe, actions.changes.state);
  const name = epicName(epic);
  const refused = problems[RESUME + name];
  return { isResuming: name in resuming || saving.includes(RESUME + name), refusal: refused && resumeRefusal(refused) };
}

/** Why an epic stopped and the button that puts it back in motion. `quiet`, a line under another way to go on. */
export function ResumeNotice({ epic, actions, isStopping, isOff, quiet, blocked }: ResumeProps & { quiet?: string; /** Why not now. */ blocked?: string }) {
  const ask = useAsk();
  const { isResuming, refusal } = useResuming(epic, actions);
  const canResume = isOff === false && actions.can('resumeEpic');
  const resume = async () => {
    if ((await ask({ title: copy.epicsResumeQuestion(locale), detail: resumeDoes, action: copy.epicsResume(locale) })) !== undefined) void actions.resume(epic);
  };
  const button = canResume && isStopping === false && <Button variant={quiet ? 'secondary' : 'default'} size={quiet ? 'xs' : 'sm'} disabled={isResuming || blocked !== undefined} title={blocked} onClick={() => void resume()}><PlayIcon className="fill-current" />{isResuming ? copy.epicsResuming(locale) : copy.epicsResume(locale)}</Button>;
  const refused = refusal && <Problem>{refusal}</Problem>;
  if (quiet) return button && <div className="flex flex-col gap-2"><div className="flex items-center justify-between gap-3 text-xs text-muted-foreground"><span>{quiet}</span>{button}</div>{refused}</div>;
  const { title, words, detail } = stopNotice(epic, isStopping);
  const Stopped = attentionOf(epic) === 'error' ? Problem : Notice;
  return (
    <div className="flex flex-col gap-2">
      <Stopped title={title} action={button}>{words}{detail && <span className="mt-1.5 block text-xs text-muted-foreground">{detail}</span>}</Stopped>
      {isOff === false && canResume === false && <p className="text-xs text-muted-foreground">{copy.epicsResumeUnsupported(locale)}</p>}
      {refused}
    </div>
  );
}
