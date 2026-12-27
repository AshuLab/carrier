import { cn } from 'cn';
import { SearchIcon } from 'lucide-react';
import { useState } from 'react';
import { EmptyLine } from '@/components/EmptyState';
import { InputGroup, InputGroupAddon, InputGroupInput } from '@/components/ui/input-group';
import { fold } from '../../core/base/fold.ts';
import * as copy from '../../core/copy/copy.generated.ts';
import type { SettingsPage } from '../../core/preferences/capabilities.ts';
import { pageGroups, pageNames } from './page-names.ts';
import { searchRows } from './search-rows.ts';

const locale = navigator.language;
type Props = { isDesktop: boolean; pages: SettingsPage[]; page: SettingsPage; /** `row` is the title of what was looked for. */ open(path: string, row?: string): void };
const line = 'flex w-full flex-col rounded-md px-2 py-1.5 text-left text-sm outline-none hover:bg-muted focus-visible:ring-3 focus-visible:ring-ring/50';

export function SettingsNav({ isDesktop, pages, page, open }: Props) {
  const [typed, setTyped] = useState('');
  const words = fold(typed.trim());
  const has = (...texts: (string | undefined)[]) => texts.some((text) => text !== undefined && fold(text).includes(words));
  const groups = pageGroups.map((group) => ({ ...group, pages: group.pages.filter((one) => pages.includes(one)) }));
  const foundPages = groups.flatMap(({ title, pages: mine }) => mine.filter((one) => has(pageNames[one].title, pageNames[one].detail, title)));
  const foundRows = searchRows.filter(({ page: one, title, desktop }) => pages.includes(one) && (isDesktop || !desktop) && has(title));
  return (
    <nav aria-label={copy.sidebarSettings(locale)} className="hidden w-56 shrink-0 flex-col gap-3 overflow-y-auto border-r p-3 @3xl:flex">
      <InputGroup>
        <InputGroupAddon><SearchIcon /></InputGroupAddon>
        <InputGroupInput type="search" aria-label={copy.settingsSearchPrompt(locale)} placeholder={copy.settingsSearchPrompt(locale)} value={typed} onChange={({ target }) => setTyped(target.value)} onKeyDown={({ key }) => key === 'Escape' && setTyped('')} />
      </InputGroup>
      {words === '' && groups.map((group, at) => (
        <div key={at} className="flex flex-col gap-0.5">
          {group.title && <h2 className="px-2 py-1 text-xs font-medium text-muted-foreground">{group.title}</h2>}
          {group.pages.map((one) => <button key={one} type="button" aria-current={one === page ? 'page' : undefined} className={cn(line, one === page && 'bg-muted font-medium')} onClick={() => open(one)}>{pageNames[one].title}</button>)}
        </div>
      ))}
      {words !== '' && (
        <div className="flex flex-col gap-0.5">
          {foundPages.map((one) => <button key={one} type="button" className={line} onClick={() => open(one)}>{pageNames[one].title}</button>)}
          {foundRows.map(({ page: one, inside, title }) => (
            <button key={`${one}/${inside}/${title}`} type="button" className={line} onClick={() => open(inside ? `${one}/${inside}` : one, title)}>
              {title}<span className="text-xs text-muted-foreground">{pageNames[one].title}</span>
            </button>
          ))}
          {foundPages.length + foundRows.length === 0 && <EmptyLine>{copy.projectsNothingMatches(locale)}</EmptyLine>}
        </div>
      )}
    </nav>
  );
}
