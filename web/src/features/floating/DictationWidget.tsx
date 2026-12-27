import { useSyncExternalStore, type CSSProperties } from 'react';
import * as copy from '../../core/copy/copy.generated.ts';
import { ANYWHERE, type Dictation } from '../../core/dictation/dictation.ts';

type Props = { dictation: Dictation; locale: string; showsText: boolean; dismiss: () => void };
const buttons = { WebkitAppRegion: 'no-drag' } as CSSProperties;

/** With no design yet: the dictation over the other apps. */
export function DictationWidget({ dictation, locale, showsText, dismiss }: Props) {
  const session = dictation.session!;
  const { status, failure } = useSyncExternalStore(session.subscribe, session.state);
  const { text } = useSyncExternalStore(dictation.anywhere.subscribe, dictation.anywhere.state);
  const words = { idle: copy.dictationCopied, gettingReady: copy.dictationGettingReady, listening: copy.dictationListening, transcribing: copy.dictationTranscribingCaption, cleaning: copy.dictationCleaningCaption }[status](locale);
  if (failure?.owner === ANYWHERE) return <div role="alert">{failure.cause.message} <button style={buttons} onClick={dismiss}>{copy.dictationDismiss(locale)}</button></div>;
  return (
    <div>
      <span role="status">{words}</span>
      {showsText && <p>{text}</p>}
      <span style={buttons}>
        {status === 'idle' ? <button onClick={dismiss}>{copy.dictationDismiss(locale)}</button> : <><button onClick={dictation.toggleAnywhere}>{copy.chatStop(locale)}</button><button onClick={session.cancel}>{copy.dictationCancel(locale)}</button></>}
      </span>
    </div>
  );
}
