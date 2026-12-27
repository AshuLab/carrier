import { cn } from 'cn';
import { SearchIcon } from 'lucide-react';
import { useEffect, useRef, useState, type KeyboardEvent, type ReactNode } from 'react';
import { Dialog, DialogContent, DialogTitle } from '@/components/ui/dialog';
import { InputGroup, InputGroupAddon, InputGroupInput } from '@/components/ui/input-group';
import { Kbd } from '@/components/ui/kbd';

export type PaletteRow = {
  id: string;
  icon: ReactNode;
  title: string;
  /** At the side of the title, and under it. */
  aside?: string;
  detail?: string;
  /** At the right: what kind of thing it is, its keys. */
  kind?: ReactNode;
  keys?: string;
  /** The title over the first row of its group. */
  group?: string;
  pick(): void;
  /** ⌘↵, or Ctrl and Return. */
  also?(): void;
  /** → */
  into?(): void;
};
type Props = {
  /** What the box is, for who does not see it, and what its field says while it is empty. */
  label: string;
  field: string;
  typed: string;
  type(typed: string): void;
  rows: PaletteRow[];
  /** The line under the list, which can depend on the row that is picked. */
  footer(row?: PaletteRow): ReactNode;
  /** What is in the place of the rows. */
  children?: ReactNode;
  /** What was picked is being done: no key does anything until it ends. */
  busy?: boolean;
  close(): void;
  back?(): void;
};

/** The box over the page that the command palette and the quick open are: a field and a list under it, all from the keyboard. */
export function PaletteBox({ label, field, typed, type, rows, footer, children, busy = false, close, back }: Props) {
  const [at, setAt] = useState(0);
  const list = useRef<HTMLUListElement>(null);
  useEffect(() => setAt(0), [typed, label]);
  const index = Math.min(at, rows.length - 1);
  const picked = rows[index];
  useEffect(() => void list.current?.querySelector('[aria-selected=true]')?.scrollIntoView({ block: 'nearest' }), [index]);
  const press = (event: KeyboardEvent<HTMLInputElement>) => {
    if (event.nativeEvent.isComposing) return; // the key is of who writes with an input method
    const { value, selectionStart: start, selectionEnd: end } = event.currentTarget;
    const run = {
      ArrowDown: () => setAt(Math.min(index + 1, rows.length - 1)),
      ArrowUp: () => setAt(Math.max(index - 1, 0)),
      Enter: () => (event.metaKey || event.ctrlKey ? (picked?.also ?? picked?.pick)?.() : picked?.pick()),
      ...(start === end && end === value.length && picked?.into && { ArrowRight: picked.into }),
      ...(value === '' && back && { ArrowLeft: back }),
      ...(back && { Escape: back }),
    }[event.key];
    if (run === undefined && busy === false) return;
    event.preventDefault();
    event.stopPropagation();
    if (busy === false) run?.();
  };
  return (
    <Dialog open onOpenChange={(isOpen) => isOpen || busy || close()}>
      <DialogContent showCloseButton={false} finalFocus={false} className="top-[12vh] translate-y-0 gap-0 overflow-hidden p-0 sm:max-w-160">
        <DialogTitle className="sr-only">{label}</DialogTitle>
        <InputGroup className="m-3 w-auto">
          <InputGroupAddon><SearchIcon /></InputGroupAddon>
          <InputGroupInput
            role="combobox"
            aria-expanded={rows.length > 0}
            aria-controls="palette-list"
            aria-activedescendant={picked && `palette-${picked.id}`}
            aria-label={label}
            placeholder={field}
            value={typed}
            readOnly={busy}
            onChange={({ target }) => type(target.value)}
            onKeyDown={press}
          />
        </InputGroup>
        <div className="border-y">
          {children || (
            <ul ref={list} className="max-h-85 overflow-y-auto p-1.5" id="palette-list" role="listbox" aria-label={label}>
              {rows.map((row, place) => <Line key={row.id} row={row} isPicked={place === index} title={row.group === rows[place - 1]?.group ? undefined : row.group} />)}
            </ul>
          )}
        </div>
        <p className="px-4 py-2 text-xs text-muted-foreground">{footer(picked)}</p>
      </DialogContent>
    </Dialog>
  );
}

function Line({ row, isPicked, title }: { row: PaletteRow; isPicked: boolean; title?: string }) {
  return (
    <>
      {title && <li role="presentation" className="px-2.5 pt-2 pb-1 text-xs font-medium text-muted-foreground">{title}</li>}
      <li id={`palette-${row.id}`} role="option" aria-selected={isPicked} onClick={row.pick} className={cn('flex cursor-default items-center gap-2.5 rounded-md px-2.5 py-2 hover:bg-accent/60 [&>svg]:size-4 [&>svg]:shrink-0 [&>svg]:text-muted-foreground', isPicked && 'bg-accent hover:bg-accent')}>
        {row.icon}
        <span className="flex min-w-0 flex-1 flex-col">
          <span className="flex min-w-0 items-baseline gap-2.5"><span className="max-w-full shrink-0 truncate">{row.title}</span>{row.aside && <span className="truncate text-xs text-muted-foreground">{row.aside}</span>}</span>
          {row.detail && <span className="truncate text-xs text-muted-foreground">{row.detail}</span>}
        </span>
        {row.kind && <span className="shrink-0 text-xs text-muted-foreground">{row.kind}</span>}
        {row.keys && <Kbd>{row.keys}</Kbd>}
      </li>
    </>
  );
}
