import { MicIcon } from '@/components/icons';
import { InputGroupButton } from '@/components/ui/input-group';
import { Spinner } from '@/components/ui/spinner';
import * as copy from '../../../../src/client/copy/copy.generated.ts';
import { Button } from '@/components/ui/button';
import { Popover, PopoverContent, PopoverTrigger } from '@/components/ui/popover';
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
export function DictationButton({ dictation: { missing, status, modelReady, slow, start, stop }, openSettings }: { dictation: BoxDictation; openSettings?(): void }) {
  if (status === 'idle' && missing === 'noModel') return <NoModel openSettings={openSettings} />;
  if (status === 'idle' && missing !== undefined) return null;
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

/** The microphone before there is a speech model: it says so, and where to get one. */
const NoModel = ({ openSettings }: { openSettings?(): void }) => (
  <Popover>
    <PopoverTrigger render={<InputGroupButton size="icon-sm" aria-label={looks.idle.words} title={looks.idle.words} />}><MicIcon /></PopoverTrigger>
    <PopoverContent align="end" className="w-64 gap-3">
      <p>{copy.dictationNoModelHere(locale)}</p>
      {openSettings && <Button variant="outline" size="sm" className="self-end" onClick={openSettings}>{copy.dictationChooseModel(locale)}</Button>}
    </PopoverContent>
  </Popover>
);
