import { useEffect, useLayoutEffect, useRef, useState, type ReactNode } from 'react';

type Item = { id: string; words: ReactNode; pick(): void };
type Props = {
  label: string;
  typed: string;
  type(typed: string): void;
  items: Item[];
  /** What it says in the place of an empty list. */
  note?: string;
  problem?: string;
  /** What was picked is being done: no key does anything until it ends. */
  busy?: boolean;
  close(): void;
  /** → on the picked one. */
  into?(id: string): void;
  back?(): void;
};

/** The box over the page that the command palette and the quick open are: what is typed and a list under it, all from the keyboard. */
export function PaletteBox({ label, typed, type, items, note = 'Nothing matches', problem, busy = false, close, into, back }: Props) {
  const [at, setAt] = useState(0);
  const box = useRef<HTMLDialogElement>(null);
  useLayoutEffect(() => {
    const dialog = box.current!;
    dialog.showModal();
    return () => dialog.close(); // closing it is what gives the keyboard back to who had it: taking it away does not
  }, []);
  useEffect(() => setAt(0), [typed, label]);
  const picked = items[Math.min(at, items.length - 1)];
  const press = (event: React.KeyboardEvent<HTMLInputElement>) => {
    if (event.nativeEvent.isComposing) return; // the key is of who writes with an input method
    if (busy) {
      event.preventDefault();
      return event.stopPropagation();
    }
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
    <dialog ref={box} aria-label={label} onClose={close} className="mx-auto mt-[15vh] w-full max-w-xl overflow-hidden rounded-xl border bg-popover text-sm text-popover-foreground shadow-lg backdrop:bg-black/20">
      <input
        className="h-11 w-full border-b bg-transparent px-4 outline-none"
        role="combobox"
        aria-expanded
        aria-controls="palette-list"
        aria-activedescendant={picked && `palette-${picked.id}`}
        aria-label={label}
        placeholder={label}
        value={typed}
        readOnly={busy}
        onChange={({ target }) => type(target.value)}
        onKeyDown={press}
      />
      <ul className="max-h-80 overflow-y-auto p-1 empty:hidden" id="palette-list" role="listbox" aria-label={label}>
        {items.map((item) => (
          <li className="cursor-default truncate rounded-md px-3 py-1.5 hover:bg-accent aria-selected:bg-accent" key={item.id} id={`palette-${item.id}`} role="option" aria-selected={item === picked} aria-disabled={busy} onClick={busy ? undefined : item.pick}>
            {item.words}
          </li>
        ))}
      </ul>
      {items.length === 0 && <p role="status" className="p-4 text-muted-foreground">{note}</p>}
      {problem && <p role="alert" className="p-4 text-destructive">{problem}</p>}
    </dialog>
  );
}
