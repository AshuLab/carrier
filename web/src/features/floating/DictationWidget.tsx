import { CheckIcon, MicIcon, SparklesIcon, SquareIcon, XIcon } from '@/components/icons';
import { useSyncExternalStore } from 'react';
import { Button } from '@/components/ui/button';
import { Spinner } from '@/components/ui/spinner';
import * as copy from '../../core/copy/copy.generated.ts';
import { ANYWHERE, type Dictation } from '../../core/dictation/dictation.ts';

const locale = navigator.language;
type Props = { dictation: Dictation; showsText: boolean; dismiss: () => void };
const looks = {
  idle: { icon: <CheckIcon />, words: copy.dictationCopied(locale) },
  gettingReady: { icon: <Spinner role="presentation" />, words: copy.dictationGettingReady(locale) },
  listening: { icon: <MicIcon />, words: copy.dictationListening(locale) },
  transcribing: { icon: <Spinner role="presentation" />, words: copy.dictationTranscribingCaption(locale) },
  cleaning: { icon: <SparklesIcon />, words: copy.dictationCleaningCaption(locale) },
};

/** The dictation over the other apps: what was heard, what it does now and the ways out. */
export function DictationWidget({ dictation, showsText, dismiss }: Props) {
  const session = dictation.session!;
  const { status, failure } = useSyncExternalStore(session.subscribe, session.state);
  const { text } = useSyncExternalStore(dictation.anywhere.subscribe, dictation.anywhere.state);
  const problem = failure?.owner === ANYWHERE ? failure.cause.message : undefined;
  const { icon, words } = looks[status];
  const isOver = problem !== undefined || status === 'idle';
  const isWide = problem !== undefined || (showsText && text !== '');
  return (
    <div className={isWide ? 'flex w-95 flex-col gap-1 p-2' : 'p-1.5'}>
      {problem && <p role="alert" className="px-2 pt-1 text-sm text-destructive">{problem}</p>}
      {showsText && text && <p className="line-clamp-6 px-2 pt-1 text-sm">{text}</p>}
      <div className="flex items-center gap-1 text-xs text-muted-foreground">
        {problem === undefined && <span role="status" className="flex min-w-0 items-center gap-1.5 px-2 whitespace-nowrap [&_svg]:size-3.5">{icon}{words}</span>}
        <span className="ml-auto flex gap-1">
          {isOver === false && <Button variant="ghost" size="icon-sm" className="rounded-full" aria-label={copy.chatStop(locale)} title={copy.chatStop(locale)} onClick={dictation.toggleAnywhere}><SquareIcon /></Button>}
          <Button variant="ghost" size="icon-sm" className="rounded-full" aria-label={isOver ? copy.dictationDismiss(locale) : copy.dictationCancel(locale)} title={isOver ? copy.dictationDismiss(locale) : copy.dictationCancel(locale)} onClick={isOver ? dismiss : session.cancel}><XIcon /></Button>
        </span>
      </div>
    </div>
  );
}
