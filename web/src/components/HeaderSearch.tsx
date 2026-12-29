import { useState } from 'react';
import { SearchIcon } from '@/components/icons';
import { Button } from '@/components/ui/button';
import * as copy from '../../../src/client/copy/copy.generated.ts';
import { SearchField } from './SearchField.tsx';

type Props = { label: string; closeLabel: string; query: string; setQuery(query: string): void };

/** The search of a page, in its header: a button that opens its field. */
export function HeaderSearch({ label, closeLabel, query, setQuery }: Props) {
  const [isOpen, setOpen] = useState(false);
  const close = () => {
    setQuery('');
    setOpen(false);
  };
  if (isOpen === false) return <Button variant="ghost" size="sm" aria-label={label} title={label} onClick={() => setOpen(true)}><SearchIcon /><span className="max-md:hidden">{copy.pieceSearch(navigator.language)}</span></Button>;
  return <SearchField autoFocus className="w-56 max-md:w-36" {...{ label, query, setQuery }} close={{ label: closeLabel, run: close }} />;
}
