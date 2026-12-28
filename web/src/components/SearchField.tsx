import { SearchIcon } from '@/components/icons';
import { InputGroup, InputGroupAddon, InputGroupInput } from '@/components/ui/input-group';

/** What a list is searched with, over it. */
export const SearchField = ({ label, query, setQuery, autoFocus }: { label: string; query: string; setQuery(query: string): void; autoFocus?: boolean }) => (
  <InputGroup className="shrink-0 rounded-full border-transparent bg-foreground/5 dark:bg-foreground/5">
    <InputGroupAddon><SearchIcon /></InputGroupAddon>
    <InputGroupInput type="search" autoFocus={autoFocus} aria-label={label} placeholder={label} value={query} onChange={({ target }) => setQuery(target.value)} />
  </InputGroup>
);
