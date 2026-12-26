import { useState } from 'react';
import { putPaste } from '../../core/message/pasted.ts';
import type { Recall } from '../../core/message/recall.ts';

type Props = { label: string; text: string; setText(text: string): void; walk: Recall; moved?(cursor: number): void; /** Takes the files of the clipboard; false when there are none. */ pasteFiles(data: DataTransfer): boolean };

/** Where a message is written: a long text pasted in it goes as a block, and Up and Down on its first line walk the messages sent before. */
export function MessageField({ label, text, setText, walk, moved, pasteFiles }: Props) {
  const [note, setNote] = useState('');
  return (
    <>
      <textarea
        aria-label={label}
        value={text}
        onChange={(event) => {
          setText(event.target.value);
          setNote('');
          moved?.(event.target.selectionStart);
        }}
        onPaste={(event) => {
          if (pasteFiles(event.clipboardData)) return event.preventDefault();
          const pasted = event.clipboardData.getData('text/plain');
          const { selectionStart: start, selectionEnd: end } = event.currentTarget;
          if (pasted === '') return;
          event.preventDefault();
          setText(putPaste(text, { start, end }, pasted).text);
        }}
        onKeyDown={(event) => {
          const { selectionStart: start, selectionEnd: end } = event.currentTarget;
          const firstLine = start === end && text.slice(0, start).includes('\n') === false;
          if (event.key === 'ArrowUp' && (firstLine || walk.place() !== undefined)) {
            event.preventDefault();
            void walk.older().then((moved) => setNote(moved ? '' : 'No message before this one'));
          } else if (event.key === 'ArrowDown' && walk.place() !== undefined) {
            event.preventDefault();
            setNote('');
            walk.newer();
          } else if (event.key === 'Escape' && walk.place() !== undefined) {
            event.stopPropagation();
            walk.cancel();
          }
        }}
      />
      {note && <p role="status">{note}</p>}
    </>
  );
}
