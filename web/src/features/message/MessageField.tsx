import { useImperativeHandle, useLayoutEffect, useRef, useState, type KeyboardEvent, type Ref } from 'react';
import { InputGroupTextarea } from '@/components/ui/input-group';
import { returnSends } from '../../core/chat/look.ts';
import * as copy from '../../../../src/client/copy/copy.generated.ts';
import { putPaste } from '../../core/message/pasted.ts';
import type { Recall } from '../../core/message/recall.ts';
import type { Preferences } from '../../../../src/client/preferences/preferences.generated.ts';
import { HistoryRail, placeWords } from './HistoryRail.tsx';

type Props = {
  ref?: Ref<HTMLTextAreaElement>;
  label: string;
  text: string;
  setText(text: string): void;
  /** Absent where nothing was sent before. */
  walk?: Recall;
  chosen: Preferences;
  moved?(cursor: number): void;
  /** Takes the files of the clipboard; false when there are none. */
  pasteFiles(data: DataTransfer): boolean;
  send(): void;
  /** What has the keys before the box: the list of suggestions. True when it took one. */
  before?(event: KeyboardEvent): boolean;
  escape?(): void;
  /** Reads what suggestions show, for who hears the page. */
  controls?: { list: string; option?: string };
};
const locale = navigator.language;
const isMac = navigator.platform.startsWith('Mac');

/** Where a message is written: a long text pasted in it goes as a block, and Up and Down on its first line walk the messages sent before. */
export function MessageField({ ref, label, text, setText, walk, chosen, moved, pasteFiles, send, before, escape, controls }: Props) {
  const [note, setNote] = useState('');
  const [nudges, setNudges] = useState(0);
  const field = useRef<HTMLTextAreaElement>(null);
  const [cursor, setCursor] = useState<number>();
  useImperativeHandle(ref, () => field.current!);
  useLayoutEffect(() => {
    if (cursor !== undefined) field.current!.setSelectionRange(cursor, cursor);
    setCursor(undefined);
  }, [cursor]);
  const place = walk?.place();
  const older = () => {
    if (walk === undefined) return;
    const isTyped = walk.place() === undefined && text.trim() !== '';
    const slow = setTimeout(() => setNote(copy.chatRecallReading(locale)), 300);
    void walk.older().then((moved) => {
      setNote(moved || isTyped === false ? '' : copy.chatRecallNoMatch(locale));
      setNudges(moved ? 0 : nudges + 1);
    }, () => setNote(copy.chatRecallFailed(locale))).finally(() => clearTimeout(slow));
  };
  const press = (event: KeyboardEvent<HTMLTextAreaElement>) => {
    if (event.nativeEvent.isComposing) return; // the key is of who writes with an input method
    if (before?.(event)) return event.preventDefault();
    const { selectionStart: start, selectionEnd: end } = event.currentTarget;
    const firstLine = walk !== undefined && start === end && text.slice(0, start).includes('\n') === false;
    if (event.key === 'Enter' && returnSends(chosen['chat.sendKey'], { mod: isMac ? event.metaKey : event.ctrlKey, shift: event.shiftKey })) {
      event.preventDefault();
      send();
    } else if (event.key === 'ArrowUp' && (firstLine || walk?.place() !== undefined)) {
      event.preventDefault();
      older();
    } else if (event.key === 'ArrowDown' && walk?.place() !== undefined) {
      event.preventDefault();
      walk.newer();
      setNudges(0);
      setNote('');
    } else if (event.key === 'Escape') {
      event.stopPropagation();
      if (walk?.place() === undefined) escape?.();
      else walk.cancel();
      setNote('');
    }
  };
  return (
    <>
      <InputGroupTextarea
        ref={field}
        id="message"
        className="max-h-[40vh] min-h-18 overflow-y-auto px-4 pt-3.5"
        aria-label={label}
        placeholder={label}
        aria-controls={controls?.list}
        aria-activedescendant={controls?.option}
        spellCheck={chosen['chat.checkSpelling']}
        value={text}
        onChange={({ target }) => {
          setText(target.value);
          moved?.(target.selectionStart);
          setNote('');
        }}
        onSelect={({ currentTarget }) => moved?.(currentTarget.selectionStart)}
        onPaste={(event) => {
          if (pasteFiles(event.clipboardData)) return event.preventDefault();
          const pasted = event.clipboardData.getData('text/plain');
          const { selectionStart: start, selectionEnd: end } = event.currentTarget;
          if (pasted === '') return;
          event.preventDefault();
          const put = putPaste(text, { start, end }, pasted);
          setText(put.text);
          setCursor(put.cursor);
        }}
        onKeyDown={press}
      />
      {place && <HistoryRail {...place} nudges={nudges} />}
      {place && <p role="status" className="sr-only">{nudges > 0 ? copy.chatRecallOldest(locale) : placeWords(place.back)}</p>}
      {note && <p role="status" className="w-full px-4 text-xs text-muted-foreground">{note}</p>}
    </>
  );
}
