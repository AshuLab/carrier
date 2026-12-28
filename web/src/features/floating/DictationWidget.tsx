import { CheckIcon, CopyIcon, MicIcon, RefreshCwIcon, SettingsIcon, SparklesIcon, SquareIcon, XIcon } from '@/components/icons';
import { cn } from 'cn';
import { useSyncExternalStore } from 'react';
import { Button } from '@/components/ui/button';
import { Spinner } from '@/components/ui/spinner';
import * as copy from '../../../../src/client/copy/copy.generated.ts';
import { ANYWHERE, type Delivered, type Dictation } from '../../core/dictation/dictation.ts';
import type { Preferences } from '../../../../src/client/preferences/preferences.ts';
import type { DesktopBridge } from '../../platform/desktop-bridge.ts';
import { ListeningHalo } from '../dictation/ListeningHalo.tsx';
import { WidgetBox } from './WidgetBox.tsx';

const locale = navigator.language;
type Props = { dictation: Dictation; looks: Pick<Preferences, 'dictation.widget.style' | 'dictation.widget.theme' | 'dictation.widget.preview'>; dismiss: () => void; send: DesktopBridge['send'] };
const states = {
  idle: { icon: <Spinner role="presentation" />, words: copy.dictationWorking(locale) },
  gettingReady: { icon: <Spinner role="presentation" />, words: copy.dictationGettingReady(locale) },
  listening: { icon: <MicIcon />, words: copy.dictationListening(locale) },
  transcribing: { icon: <Spinner role="presentation" />, words: copy.dictationTranscribingCaption(locale) },
  cleaning: { icon: <SparklesIcon />, words: copy.dictationCleaningCaption(locale) },
};

const kept: Partial<Record<Delivered | 'going', string>> = { noField: copy.chatPasteNoField(locale), noPermission: copy.chatPasteNoPermission(locale), secureField: copy.chatPasteSecureField(locale) };

/** The dictation over the other apps: what was heard, what it does now and the ways out. */
export function DictationWidget({ dictation, looks, dismiss, send }: Props) {
  const session = dictation.session!;
  const { status, failure } = useSyncExternalStore(session.subscribe, session.state);
  const { text, delivered } = useSyncExternalStore(dictation.anywhere.subscribe, dictation.anywhere.state);
  const problem = failure?.owner === ANYWHERE ? failure.cause.message : undefined;
  const why = delivered && kept[delivered];
  const isDone = status === 'idle' && (delivered === 'pasted' || delivered === 'copied');
  const { icon, words } = isDone ? { icon: <CheckIcon />, words: delivered === 'pasted' ? copy.dictationPasted(locale) : copy.dictationCopied(locale) } : states[status];
  const isOver = problem !== undefined || status === 'idle';
  const said = [why, problem && (delivered === 'pasted' ? copy.dictationPastedRaw(locale, { cause: problem }) : problem)].filter((one) => one !== undefined);
  const again = () => {
    send({ do: 'copy', text });
    dismiss();
  };
  return (
    <WidgetBox halo={status === 'listening' && <ListeningHalo levels={session.levels} />} style={looks['dictation.widget.style']} theme={looks['dictation.widget.theme']} text={looks['dictation.widget.preview'] || why ? text : undefined} notice={said.length > 0 && said.map((one) => <p key={one} role="alert" className={cn('px-2 pt-1 text-sm', one !== why && 'text-destructive')}>{one}</p>)}>
      {said.length === 0 && <span role="status" className="flex min-w-0 items-center gap-1.5 px-2 whitespace-nowrap [&_svg]:size-3.5">{icon}{words}</span>}
      {delivered === 'noPermission' && (
        <>
          <Button variant="ghost" size="sm" onClick={() => send({ do: 'openSettings', pane: 'accessibility' })}><SettingsIcon />{copy.dictationOpenSystemSettings(locale)}</Button>
          <Button variant="ghost" size="icon-sm" aria-label={copy.dictationResetPermission(locale)} title={copy.dictationResetPermissionHelp(locale)} onClick={() => send({ do: 'resetAccessibility' })}><RefreshCwIcon /></Button>
        </>
      )}
      <span className="ml-auto flex gap-1">
        {why && <Button variant="ghost" size="icon-sm" aria-label={copy.dictationCopy(locale)} title={copy.dictationCopy(locale)} onClick={again}><CopyIcon /></Button>}
        {isOver === false && <Button variant="ghost" size="icon-sm" aria-label={copy.chatStop(locale)} title={copy.chatStop(locale)} onClick={dictation.toggleAnywhere}><SquareIcon /></Button>}
        <Button variant="ghost" size="icon-sm" aria-label={isOver ? copy.dictationDismiss(locale) : copy.dictationCancel(locale)} title={isOver ? copy.dictationDismiss(locale) : copy.dictationCancel(locale)} onClick={isOver ? dismiss : session.cancel}><XIcon /></Button>
      </span>
    </WidgetBox>
  );
}
