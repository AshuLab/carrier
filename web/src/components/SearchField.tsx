import { cn } from 'cn';
import type { KeyboardEvent } from 'react';
import { SearchIcon, XIcon } from '@/components/icons';
import { InputGroup, InputGroupAddon, InputGroupButton, InputGroupInput } from '@/components/ui/input-group';

type Props = { id?: string; label: string; query: string; setQuery(query: string): void; autoFocus?: boolean; isSmall?: boolean; /** The button at its end that takes it away, as Esc does. */ close?: { label: string; run(): void }; onKeyDown?(event: KeyboardEvent): void; className?: string };

/** What a list is searched with. Every search of the app is this one. */
export const SearchField = ({ id, label, query, setQuery, autoFocus, isSmall, close, onKeyDown, className }: Props) => (
  <InputGroup className={cn('shrink-0 rounded-full', isSmall && 'h-7', className)}>
    <InputGroupAddon><SearchIcon /></InputGroupAddon>
    <InputGroupInput id={id} type="search" autoFocus={autoFocus} aria-label={label} placeholder={label} value={query} onChange={({ target }) => setQuery(target.value)} onKeyDown={(event) => {
      onKeyDown?.(event);
      if (event.key === 'Escape') close?.run();
    }} />
    {close && <InputGroupAddon align="inline-end"><InputGroupButton size="icon-xs" aria-label={close.label} title={close.label} onClick={close.run}><XIcon /></InputGroupButton></InputGroupAddon>}
  </InputGroup>
);
