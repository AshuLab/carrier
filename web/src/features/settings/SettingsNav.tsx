import { SearchIcon } from '@/components/icons';
import { useState, useSyncExternalStore, type ReactNode } from 'react';
import { Dot, type Tone } from '@/components/Dot';
import { EmptyState } from '@/components/EmptyState';
import { Badge } from '@/components/ui/badge';
import { Button } from '@/components/ui/button';
import { InputGroup, InputGroupAddon, InputGroupInput } from '@/components/ui/input-group';
import { Separator } from '@/components/ui/separator';
import { SidebarGroup, SidebarGroupLabel, SidebarMenu, SidebarMenuButton, SidebarMenuItem } from '@/components/ui/sidebar';
import { LOCAL, type Hosts } from '../../core/app/hosts.ts';
import { fold } from '../../core/base/fold.ts';
import { marked } from '../../core/base/marked.ts';
import * as copy from '../../core/copy/copy.generated.ts';
import type { SettingsPage } from '../../core/preferences/capabilities.ts';
import { roleRows } from '../../core/settings/roles.ts';
import type { Settings } from '../../core/settings/settings.ts';
import { pageGroups, pageNames } from './page-names.ts';
import { useResource } from '../useResource.ts';
import { CarrierMark } from '../shell/CarrierMark.tsx';
import { PageTile } from './PageTile.tsx';
import { roleName } from './fleet/role-words.ts';
import { accountName, accountPath } from './providers/account-words.ts';
import { searchRows, type SearchRow } from './search-rows.ts';

const locale = navigator.language;
type Props = { hosts: Hosts; settings: Settings; isDesktop: boolean; /** How many things a page asks for. */ counts: Partial<Record<SettingsPage, number>>; pages: SettingsPage[]; page: SettingsPage; /** `row` is the title of what was looked for. */ open(path: string, row?: string): void };

const Line = ({ icon, title, count = 0, isActive, go, children }: { icon?: ReactNode; /** More about it, for who stops on it. */ title?: string; count?: number; isActive?: boolean; go(): void; children: ReactNode }) => (
  <SidebarMenuItem>
    <SidebarMenuButton isActive={isActive} aria-current={isActive ? 'page' : undefined} title={title} className="h-auto min-h-7.5 py-1 data-active:bg-primary data-active:text-primary-foreground data-active:hover:bg-primary data-active:hover:text-primary-foreground" onClick={go}>
      {icon}<span className="min-w-0 flex-1 truncate">{children}</span>{count > 0 && <Badge variant="warning">{count}</Badge>}
    </SidebarMenuButton>
  </SidebarMenuItem>
);

/** The server of this machine, before the pages: nothing works without it. */
function ServerLine({ hosts, isActive, go }: { hosts: Hosts; isActive: boolean; go(): void }) {
  const { connection } = hosts.find(LOCAL)!;
  const { status, server } = useSyncExternalStore(connection.subscribe, connection.state);
  const [tone, words]: [Tone, string] = status === 'connected' ? ['good', server ? copy.serverBlockRunning(locale, { version: server.version }) : copy.serverStatusRunning(locale)] : status === 'noService' ? ['bad', copy.serverStatusStopped(locale)] : ['attention', copy.serverStatusReading(locale)];
  return (
    <SidebarMenuItem>
      <SidebarMenuButton isActive={isActive} aria-current={isActive ? 'page' : undefined} title={pageNames.server.detail} className="h-auto gap-2.5 py-1.5 data-active:bg-primary/20 data-active:hover:bg-primary/20" onClick={go}>
        <span aria-hidden className="flex size-9 shrink-0 items-center justify-center rounded-lg bg-[color-mix(in_oklab,var(--primary),black_20%)] text-white"><CarrierMark className="w-5" /></span>
        <span className="flex min-w-0 flex-col">
          <span className="truncate font-semibold">{pageNames.server.title}</span>
          <span className="flex items-center gap-1.5 text-xs text-muted-foreground"><Dot tone={tone} /><span className="truncate">{words}</span></span>
        </span>
      </SidebarMenuButton>
    </SidebarMenuItem>
  );
}

const Found = ({ text, words }: { text: string; words: string }) => marked(text, words).map(({ text: piece, isFound }, at) => (isFound ? <mark key={at} className="rounded-xs bg-yellow-400/45 text-inherit">{piece}</mark> : piece));

export function SettingsNav({ hosts, isDesktop, counts, settings, pages, page, open }: Props) {
  const [typed, setTyped] = useState('');
  const words = fold(typed.trim());
  const has = (...texts: (string | undefined)[]) => texts.some((text) => text !== undefined && fold(text).includes(words));
  const groups = pageGroups.map((group) => ({ ...group, pages: group.pages.filter((one) => pages.includes(one)) }));
  const foundPages = groups.flatMap(({ title, pages: mine }) => mine.filter((one) => has(pageNames[one].title, pageNames[one].detail, title)));
  const accounts = useResource(settings.accounts).value?.accounts ?? [];
  const fleet = useResource(settings.fleet).value;
  const named: SearchRow[] = [
    ...accounts.map((one): SearchRow => ({ page: 'providers', inside: accountPath(one).replace('providers/', ''), title: accountName(one) })),
    ...(fleet?.exists ? roleRows(fleet.config, []).map((row): SearchRow => ({ page: 'roles', inside: encodeURIComponent(row.key), title: roleName(row, fleet.config) })) : []),
  ];
  const foundRows = [...searchRows, ...named].filter(({ page: one, title, desktop }) => pages.includes(one) && (isDesktop || !desktop) && has(title));
  const leave = (path: string, row?: string) => {
    open(path, row);
    setTyped('');
  };
  return (
    <nav aria-label={copy.sidebarSettings(locale)} className="hidden w-60 shrink-0 flex-col border-r bg-sidebar text-sidebar-foreground @3xl:flex">
      <div className="p-3">
      <InputGroup>
        <InputGroupAddon><SearchIcon /></InputGroupAddon>
        <InputGroupInput type="search" aria-label={copy.settingsSearchPrompt(locale)} placeholder={copy.settingsSearchPrompt(locale)} value={typed} onChange={({ target }) => setTyped(target.value)} onKeyDown={(event) => {
          if (event.key !== 'Escape' || typed === '') return;
          event.stopPropagation(); // the first Esc empties it, the next closes Settings
          setTyped('');
        }} />
      </InputGroup>
      </div>
      <div className="flex min-h-0 flex-1 flex-col gap-3 overflow-y-auto px-3 pb-3">
      {words === '' && groups.map((group, at) => (
        <div key={at} className="contents">
          {group.pages.includes('general') && <Separator />}
          <SidebarGroup className="p-0">
            {group.title && <SidebarGroupLabel render={<h2 />}>{group.title}</SidebarGroupLabel>}
            <SidebarMenu className="gap-0.5">{group.pages.map((one) => (one === 'server'
              ? <ServerLine key={one} hosts={hosts} isActive={one === page} go={() => open(one)} />
              : <Line key={one} icon={<PageTile page={one} />} title={pageNames[one].detail} count={counts[one]} isActive={one === page} go={() => open(one)}>{pageNames[one].title}</Line>
            ))}</SidebarMenu>
          </SidebarGroup>
        </div>
      ))}
      {words !== '' && pageGroups.flatMap((group) => group.pages).map((one) => {
        const rows = foundRows.filter((row) => row.page === one);
        const isFound = foundPages.includes(one);
        if (isFound === false && rows.length === 0) return null;
        return (
          <SidebarGroup key={one} className="p-0">
            <SidebarGroupLabel render={<h2 />} className="gap-2"><PageTile page={one} />{pageNames[one].title}</SidebarGroupLabel>
            <SidebarMenu className="gap-0.5">
              {isFound && <Line go={() => leave(one)}><Found text={pageNames[one].title} words={words} /><span className="block truncate text-xs text-muted-foreground"><Found text={pageNames[one].detail} words={words} /></span></Line>}
              {rows.map(({ inside, title }) => <Line key={`${inside}/${title}`} go={() => leave(inside ? `${one}/${inside}` : one, title)}><Found text={title} words={words} /></Line>)}
            </SidebarMenu>
          </SidebarGroup>
        );
      })}
      {words !== '' && foundPages.length + foundRows.length === 0 && <EmptyState icon={<SearchIcon />} title={copy.projectsNothingMatches(locale)}><Button size="sm" variant="secondary" className="rounded-full" onClick={() => setTyped('')}>{copy.pieceClearSearch(locale)}</Button></EmptyState>}
      </div>
    </nav>
  );
}
