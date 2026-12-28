import { useSyncExternalStore } from 'react';
import { useAsk } from '@/components/Ask';
import { Notice, Problem } from '@/components/Notice';
import { Button } from '@/components/ui/button';
import * as copy from '../../../core/copy/copy.generated.ts';
import { epicName, type EpicActions } from '../../../core/fleet/epics/actions.ts';
import type { EpicRow } from '../../../core/fleet/epics/rows.ts';
import { stopLine } from '../home-words.ts';
import { beforeResuming, resumeDoes, resumeRefusal } from './resume-words.ts';

const locale = navigator.language;

/** Why an epic stopped, what to do first, and the button that puts it back in motion. */
export function StoppedNotice({ row, actions }: { row: Extract<EpicRow, { state: 'needsYou' }>; actions: EpicActions }) {
  const ask = useAsk();
  const { resuming } = useSyncExternalStore(actions.subscribe, actions.state);
  const { problems } = useSyncExternalStore(actions.changes.subscribe, actions.changes.state);
  const name = epicName(row);
  const refused = problems[`resume ${name}`];
  const resume = async () => {
    const said = await ask({ title: copy.epicsResumeQuestion(locale), detail: `${beforeResuming(row.epic)}\n\n${resumeDoes}`, action: copy.epicsResume(locale) });
    if (said !== undefined) void actions.resume(row);
  };
  const button = actions.can('resumeEpic') && <Button size="sm" disabled={name in resuming} onClick={() => void resume()}>{name in resuming ? copy.epicsResuming(locale) : refused ? copy.epicsTryAgain(locale) : copy.epicsResume(locale)}</Button>;
  const Stopped = row.attention === 'error' ? Problem : Notice;
  return (
    <div className="flex flex-col gap-2">
      <Stopped title={<span className="block first-letter:uppercase">{stopLine(row.epic)}</span>} action={button}>{beforeResuming(row.epic)}</Stopped>
      {button === false && <p className="text-xs text-muted-foreground">{copy.epicsResumeUnsupported(locale)}</p>}
      {refused && <Problem>{resumeRefusal(refused)}</Problem>}
    </div>
  );
}
