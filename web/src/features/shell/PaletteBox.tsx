import { Autocomplete } from '@base-ui/react/autocomplete';
import { SearchIcon } from '@/components/icons';
import { useState, type KeyboardEvent, type ReactNode } from 'react';
import { ComboboxGroup, ComboboxInput, ComboboxItem, ComboboxLabel, ComboboxList } from '@/components/ui/combobox';
import { Dialog, DialogContent, DialogTitle } from '@/components/ui/dialog';
import { InputGroupAddon } from '@/components/ui/input-group';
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
  const [pickedId, setPicked] = useState<string>();
  const picked = rows.find(({ id }) => id === pickedId);
  const press = (event: KeyboardEvent<HTMLInputElement> & { preventBaseUIHandler?(): void }) => {
    if (event.nativeEvent.isComposing) return; // the key is of who writes with an input method
    const { value, selectionStart: start, selectionEnd: end } = event.currentTarget;
    const run = {
      ...((event.metaKey || event.ctrlKey) && { Enter: picked?.also ?? picked?.pick }),
      ...(start === end && end === value.length && picked?.into && { ArrowRight: picked.into }),
      ...(value === '' && back && { ArrowLeft: back }),
      ...(back && { Escape: back }),
    }[event.key];
    if (run === undefined && busy === false) return;
    event.preventBaseUIHandler?.();
    event.preventDefault();
    event.stopPropagation();
    if (busy === false) run?.();
  };
  return (
    <Dialog open onOpenChange={(isOpen) => isOpen || busy || close()}>
      <DialogContent showCloseButton={false} finalFocus={false} className="top-[12vh] translate-y-0 gap-0 overflow-hidden p-0 sm:max-w-160">
        <DialogTitle className="sr-only">{label}</DialogTitle>
        <Autocomplete.Root inline open mode="none" autoHighlight="always" keepHighlight items={rows} itemToStringValue={({ title }) => title} value={typed} onValueChange={(next, { reason }) => reason === 'input-change' && type(next)} onItemHighlighted={(row) => setPicked(row?.id)}>
          <ComboboxInput showTrigger={false} className="m-3" aria-label={label} placeholder={field} readOnly={busy} onKeyDown={press}>
            <InputGroupAddon><SearchIcon /></InputGroupAddon>
          </ComboboxInput>
          <div className="border-y">
            {children || (
              <ComboboxList className="max-h-85 p-1.5" aria-label={label}>
                {groupsOf(rows).map((some) => (
                  <ComboboxGroup key={some[0]!.id}>
                    {some[0]!.group && <ComboboxLabel>{some[0]!.group}</ComboboxLabel>}
                    {some.map((row) => <Line key={row.id} row={row} />)}
                  </ComboboxGroup>
                ))}
              </ComboboxList>
            )}
          </div>
        </Autocomplete.Root>
        <p className="px-4 py-2 text-xs text-muted-foreground">{footer(picked)}</p>
      </DialogContent>
    </Dialog>
  );
}

const groupsOf = (rows: PaletteRow[]) => rows.reduce<PaletteRow[][]>((all, row) => (all.at(-1)?.[0]!.group === row.group && all.length > 0 ? [...all.slice(0, -1), [...all.at(-1)!, row]] : [...all, [row]]), []);

const Line = ({ row }: { row: PaletteRow }) => (
  <ComboboxItem value={row} onClick={row.pick} className="gap-2.5 px-2.5 py-2 [&>svg]:text-muted-foreground">
    {row.icon}
    <span className="flex min-w-0 flex-1 flex-col">
      <span className="flex min-w-0 items-baseline gap-2.5"><span className="max-w-full shrink-0 truncate">{row.title}</span>{row.aside && <span className="truncate text-xs text-muted-foreground">{row.aside}</span>}</span>
      {row.detail && <span className="truncate text-xs text-muted-foreground">{row.detail}</span>}
    </span>
    {row.kind && <span className="shrink-0 text-xs text-muted-foreground">{row.kind}</span>}
    {row.keys && <Kbd>{row.keys}</Kbd>}
  </ComboboxItem>
);
