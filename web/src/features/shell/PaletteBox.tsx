import { useEffect, useRef, useState, type ReactNode } from 'react';

type Item = { id: string; words: ReactNode; pick(): void };
type Props = { label: string; typed: string; type(typed: string): void; items: Item[]; close(): void; /** → on the picked one. */ into?(id: string): void; back?(): void };

/** The box over the page that the command palette and the quick open are: what is typed and a list under it, all from the keyboard. */
export function PaletteBox({ label, typed, type, items, close, into, back }: Props) {
  const [at, setAt] = useState(0);
  const box = useRef<HTMLDialogElement>(null);
  useEffect(() => box.current?.showModal(), []); // the browser gives the keyboard back to who had it
  useEffect(() => setAt(0), [typed, label]);
  const picked = items[Math.min(at, items.length - 1)];
  const press = (event: React.KeyboardEvent<HTMLInputElement>) => {
    const { value, selectionStart: start, selectionEnd: end } = event.currentTarget;
    const run = {
      ArrowDown: () => setAt(Math.min(at + 1, items.length - 1)),
      ArrowUp: () => setAt(Math.max(at - 1, 0)),
      Enter: () => picked?.pick(),
      ...(start === end && end === value.length && into && picked && { ArrowRight: () => into(picked.id) }),
      ...(value === '' && back && { ArrowLeft: back }),
      ...(back && { Escape: back }),
    }[event.key];
    if (run === undefined) return;
    event.preventDefault();
    run();
  };
  return (
    <dialog ref={box} aria-label={label} onClose={close}>
      <input role="combobox" aria-expanded aria-controls="palette-list" aria-activedescendant={picked && `palette-${picked.id}`} aria-label={label} placeholder={label} value={typed} onChange={({ target }) => type(target.value)} onKeyDown={press} />
      <ul id="palette-list" role="listbox" aria-label={label}>
        {items.map((item) => <li key={item.id} id={`palette-${item.id}`} role="option" aria-selected={item === picked} onClick={item.pick}>{item.words}</li>)}
      </ul>
      {items.length === 0 && <p>Nothing matches</p>}
    </dialog>
  );
}
