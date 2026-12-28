import { useState } from 'react';
import { SearchIcon, XIcon } from '@/components/icons';
import { Button } from '@/components/ui/button';
import { InputGroup, InputGroupAddon, InputGroupButton, InputGroupInput } from '@/components/ui/input-group';

type Props = { label: string; closeLabel: string; query: string; setQuery(query: string): void; /** Open from the start. */ isOpen?: boolean };

/** The search of a page, in its header: a button that opens its field. */
export function HeaderSearch({ label, closeLabel, query, setQuery, isOpen: starts = false }: Props) {
  const [isOpen, setOpen] = useState(starts);
  const close = () => {
    setQuery('');
    setOpen(false);
  };
  if (isOpen === false) return <Button variant="secondary" size="icon" className="rounded-full" aria-label={label} title={label} onClick={() => setOpen(true)}><SearchIcon /></Button>;
  return (
    <InputGroup className="w-56 rounded-full max-md:w-36">
      <InputGroupAddon><SearchIcon /></InputGroupAddon>
      <InputGroupInput autoFocus type="search" aria-label={label} placeholder={label} value={query} onChange={({ target }) => setQuery(target.value)} onKeyDown={({ key }) => key === 'Escape' && close()} />
      <InputGroupAddon align="inline-end"><InputGroupButton size="icon-xs" className="rounded-full" aria-label={closeLabel} title={closeLabel} onClick={close}><XIcon /></InputGroupButton></InputGroupAddon>
    </InputGroup>
  );
}
