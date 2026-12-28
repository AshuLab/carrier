import { MicIcon } from '@/components/icons';
import { InputGroupButton } from '@/components/ui/input-group';
import { Spinner } from '@/components/ui/spinner';
import * as copy from '../../core/copy/copy.generated.ts';
import type { BoxDictation } from './useBoxDictation.ts';

const locale = navigator.language;
const looks = {
  idle: { words: copy.dictationDictate(locale) },
  gettingReady: { words: copy.dictationLabelGettingReady(locale), said: copy.dictationGettingReady(locale) },
  listening: { words: copy.dictationStop(locale) },
  transcribing: { words: copy.dictationLabelTranscribing(locale), said: copy.dictationTranscribingCaption(locale) },
  cleaning: { words: copy.dictationHelpCleaning(locale), said: copy.dictationCleaningCaption(locale) },
};

/** The microphone of a message box: a press dictates at the cursor, and another ends it. */
export function DictationButton({ dictation: { isOffered, status, modelReady, slow, start, stop } }: { dictation: BoxDictation }) {
  if (isOffered === false && status === 'idle') return null;
  const { words, said }: { words: string; said?: string } = looks[status];
  const caption = status === 'listening' && modelReady === false ? looks.gettingReady.said : status === 'transcribing' && slow === false ? undefined : said;
  const isHeard = status === 'listening';
  return (
    <>
      <span role="status" className="text-xs font-normal">{caption}</span>
      <InputGroupButton size="icon-sm" aria-label={words} title={words} aria-pressed={isHeard} className="aria-pressed:bg-primary/10 aria-pressed:text-primary" disabled={status === 'gettingReady' || status === 'transcribing'} onClick={status === 'idle' ? start : stop}>
        {status === 'idle' || isHeard ? <MicIcon className={isHeard ? 'motion-safe:animate-pulse' : undefined} /> : <Spinner role="presentation" />}
      </InputGroupButton>
    </>
  );
}
