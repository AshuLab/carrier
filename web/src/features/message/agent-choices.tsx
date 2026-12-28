import { useRef, useState, type ReactNode } from 'react';
import { SearchIcon } from '@/components/icons';
import { PickLine } from '@/components/PickLine';
import { InputGroup, InputGroupAddon, InputGroupInput } from '@/components/ui/input-group';
import * as copy from '../../core/copy/copy.generated.ts';

const locale = navigator.language;
/** With more models than this they are searched. */
const MANY = 5;

/** Something else that is chosen in the menu, under its name. */
export const Choice = ({ title, note, children }: { title: string; note?: string; children: ReactNode }) => (
  <div className="flex flex-col gap-1.5 px-3 py-2">
    <span className="text-xs font-medium text-muted-foreground">{title}</span>
    {children}
    {note && <p className="text-xs text-muted-foreground">{note}</p>}
  </div>
);

type Model = { id: string; label: string; version?: string; detail?: string };
/** The models of an agent, searched when they are many. With `takesTyped` one that is not listed can be written. */
export function Models({ models, current, choose, takesTyped }: { models: Model[]; current?: string; choose(value: string): void; takesTyped?: boolean }) {
  const [query, setQuery] = useState('');
  const wasShown = useRef(false);
  const shown = models.filter(({ label }) => label.toLowerCase().includes(query.trim().toLowerCase()));
  const typed = query.trim();
  const isNew = takesTyped && typed !== '' && models.every(({ id, label }) => id !== typed && label !== typed);
  const show = (line: HTMLDivElement | null) => {
    if (line === null || wasShown.current) return;
    wasShown.current = true;
    line.scrollIntoView({ block: 'nearest' });
  };
  return (
    <>
      {(models.length > MANY || takesTyped) && <InputGroup className="m-2 mb-0 w-auto"><InputGroupAddon><SearchIcon /></InputGroupAddon><InputGroupInput type="search" aria-label={copy.chatPickerSearch(locale)} placeholder={copy.chatPickerSearch(locale)} value={query} onChange={({ target }) => setQuery(target.value)} /></InputGroup>}
      <div role="group" aria-label={copy.chatPeekModel(locale)} className="flex max-h-52 min-h-24 flex-col gap-0.5 overflow-y-auto p-1.5">
        {shown.map(({ id, label, version, detail }) => <div key={id} ref={id === current ? show : undefined} className="flex shrink-0" title={detail}><PickLine chosen={id === current} words={label} detail={[version, detail].filter(Boolean).join(' · ') || undefined} pick={() => choose(id)} /></div>)}
        {isNew && <div className="flex shrink-0"><PickLine chosen={false} words={typed} pick={() => choose(typed)} /></div>}
        {shown.length === 0 && isNew !== true && <p role="status" className="p-2 text-xs text-muted-foreground">{copy.chatComposerNoMatch(locale)}</p>}
      </div>
    </>
  );
}
