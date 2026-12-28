import { SearchIcon } from '@/components/icons';
import { useState } from 'react';
import { EmptyLine } from '@/components/EmptyState';
import { Badge } from '@/components/ui/badge';
import { InputGroup, InputGroupAddon, InputGroupInput } from '@/components/ui/input-group';
import { SidebarGroup, SidebarGroupLabel, SidebarMenu, SidebarMenuButton, SidebarMenuItem } from '@/components/ui/sidebar';
import { fold } from '../../core/base/fold.ts';
import * as copy from '../../core/copy/copy.generated.ts';
import type { SettingsPage } from '../../core/preferences/capabilities.ts';
import { roleRows } from '../../core/settings/roles.ts';
import type { Settings } from '../../core/settings/settings.ts';
import { pageGroups, pageNames } from './page-names.ts';
import { useResource } from '../useResource.ts';
import { roleName } from './fleet/role-words.ts';
import { accountName } from './providers/account-words.ts';
import { searchRows, type SearchRow } from './search-rows.ts';

const locale = navigator.language;
type Props = { settings: Settings; isDesktop: boolean; /** How many things a page asks for. */ counts: Partial<Record<SettingsPage, number>>; pages: SettingsPage[]; page: SettingsPage; /** `row` is the title of what was looked for. */ open(path: string, row?: string): void };

const Line = ({ words, detail, count = 0, isActive, go }: { words: string; detail?: string; count?: number; isActive?: boolean; go(): void }) => (
  <SidebarMenuItem>
    <SidebarMenuButton isActive={isActive} aria-current={isActive ? 'page' : undefined} className="h-auto min-h-8 flex-col items-start gap-0 py-1.5" onClick={go}><span className="flex w-full items-center gap-2"><span className="flex-1">{words}</span>{count > 0 && <Badge variant="warning">{count}</Badge>}</span>{detail && <span className="text-xs text-muted-foreground">{detail}</span>}</SidebarMenuButton>
  </SidebarMenuItem>
);

export function SettingsNav({ isDesktop, counts, settings, pages, page, open }: Props) {
  const [typed, setTyped] = useState('');
  const words = fold(typed.trim());
  const has = (...texts: (string | undefined)[]) => texts.some((text) => text !== undefined && fold(text).includes(words));
  const groups = pageGroups.map((group) => ({ ...group, pages: group.pages.filter((one) => pages.includes(one)) }));
  const foundPages = groups.flatMap(({ title, pages: mine }) => mine.filter((one) => has(pageNames[one].title, pageNames[one].detail, title)));
  const accounts = useResource(settings.accounts).value?.accounts ?? [];
  const fleet = useResource(settings.fleet).value;
  const named: SearchRow[] = [
    ...accounts.map((one): SearchRow => ({ page: 'providers', inside: encodeURIComponent(one.name), title: accountName(one) })),
    ...(fleet?.exists ? roleRows(fleet.config, []).map((row): SearchRow => ({ page: 'roles', inside: encodeURIComponent(row.key), title: roleName(row, fleet.config) })) : []),
  ];
  const foundRows = [...searchRows, ...named].filter(({ page: one, title, desktop }) => pages.includes(one) && (isDesktop || !desktop) && has(title));
  return (
    <nav aria-label={copy.sidebarSettings(locale)} className="hidden w-56 shrink-0 flex-col gap-3 overflow-y-auto border-r p-3 @3xl:flex">
      <InputGroup>
        <InputGroupAddon><SearchIcon /></InputGroupAddon>
        <InputGroupInput type="search" aria-label={copy.settingsSearchPrompt(locale)} placeholder={copy.settingsSearchPrompt(locale)} value={typed} onChange={({ target }) => setTyped(target.value)} onKeyDown={(event) => {
          if (event.key !== 'Escape' || typed === '') return;
          event.stopPropagation(); // the first Esc empties it, the next closes Settings
          setTyped('');
        }} />
      </InputGroup>
      {words === '' && groups.map((group, at) => (
        <SidebarGroup key={at} className="p-0">
          {group.title && <SidebarGroupLabel render={<h2 />}>{group.title}</SidebarGroupLabel>}
          <SidebarMenu>{group.pages.map((one) => <Line key={one} words={pageNames[one].title} count={counts[one]} isActive={one === page} go={() => open(one)} />)}</SidebarMenu>
        </SidebarGroup>
      ))}
      {words !== '' && (
        <SidebarMenu>
          {foundPages.map((one) => <Line key={one} words={pageNames[one].title} go={() => open(one)} />)}
          {foundRows.map(({ page: one, inside, title }) => <Line key={`${one}/${inside}/${title}`} words={title} detail={pageNames[one].title} go={() => open(inside ? `${one}/${inside}` : one, title)} />)}
          {foundPages.length + foundRows.length === 0 && <EmptyLine>{copy.projectsNothingMatches(locale)}</EmptyLine>}
        </SidebarMenu>
      )}
    </nav>
  );
}
