import { cn } from 'cn';
import { MessagesSquareIcon, PlusIcon } from '@/components/icons';
import { useState, useSyncExternalStore } from 'react';
import { EmptyLine } from '@/components/EmptyState';
import { SidebarSection } from '@/components/SidebarSection';
import { isColor, tintOf } from '@/components/tones';
import { Badge } from '@/components/ui/badge';
import { Button } from '@/components/ui/button';
import type { AllSessions } from '../../core/app/all-sessions.ts';
import { hostColors } from '../../core/app/host-choices.ts';
import { LOCAL } from '../../core/app/hosts.ts';
import { chosenSort, personSidebar } from '../../core/app/person-sidebar.ts';
import * as copy from '../../core/copy/copy.generated.ts';
import { isFiltering, noFilter, withHostsOf, withPlaceOf } from '../../core/sessions/filter.ts';
import { counts, type HostSection } from '../../core/sessions/lists.ts';
import { DraftsList } from './DraftsList.tsx';
import { FilterChips } from './FilterChips.tsx';
import { HostHeader } from './HostHeader.tsx';
import { NewScratch } from './NewScratch.tsx';
import { SidebarGroups } from './SidebarGroups.tsx';
import { SortMenu } from './SortMenu.tsx';
import type { App } from './useSessionDeeds.ts';

const locale = navigator.language;

/** The sessions: the pinned ones, then by the order the person chose. */
export function SessionsSection({ all, isOpen, press, ...app }: App & { all: AllSessions; isOpen: boolean; press(): void }) {
  const { hosts, where, preferences } = app;
  const listed = useSyncExternalStore(all.subscribe, all.state);
  const { 'sidebar.hostColors': colors, 'sidebar.hostStyle': hostStyle } = useSyncExternalStore(preferences.subscribe, preferences.state);
  const { view } = useSyncExternalStore(where.subscribe, where.state);
  const [query, setQuery] = useState<string>();
  const [ticked, setFilter] = useState(noFilter);
  const filter = withHostsOf(ticked, listed.hosts);
  const { pinned, sections, groups, shown, hidden, notAnswering } = personSidebar(listed, preferences, query, filter);
  const isNarrowed = Boolean(query?.trim()) || isFiltering(filter);
  const { open } = counts(listed.rows);
  const sort = chosenSort(preferences, listed.hosts.length);
  const list = { ...app, listed, filterBy: (row: Parameters<typeof withPlaceOf>[1]) => setFilter(withPlaceOf(filter, row)) };

  const colorOf = hostColors(colors);
  const section = (one: HostSection) => {
    const { host } = one;
    const color = colorOf.get(host.id);
    return (
      <section key={host.id} aria-label={host.name} style={isColor(color) ? tintOf(color) : undefined} className={cn('mx-2 mt-2 rounded-md', hostStyle === 'box' && isColor(color) && 'bg-(--tint)/10 dark:bg-(--tint-dark)/10')}>
        <HostHeader {...app} section={one} color={color} />
        {host.answers === false && <p className="px-2 pt-1 text-xs text-muted-foreground">{copy.explorerHostDownTitle(locale)}</p>}
        <div className="-mx-2"><SidebarGroups {...list} groups={one.groups} /></div>
      </section>
    );
  };

  return (
    <SidebarSection
      icon={<MessagesSquareIcon />} title={copy.sidebarSessions(locale)} badge={open > 0 && <Badge variant="secondary">{open}</Badge>}
      isCurrent={view === 'sessions'} isOpen={isOpen} press={press}
      search={{ query, setQuery, label: copy.sessionsSearch(locale), closeLabel: copy.archiveClearSearch(locale), disabled: open === 0 }}
      tools={(
        <>
          <SortMenu sort={sort} setSort={(next) => preferences.set('sidebar.sessionSort', next)} filter={filter} setFilter={setFilter} rows={listed.rows} hosts={listed.hosts} />
          <NewScratch {...app} />
          <Button variant="ghost" size="icon-sm" aria-label={copy.sessionsNew(locale)} title={copy.sessionsNew(locale)} onClick={where.write}><PlusIcon /></Button>
        </>
      )}
    >
      <div className="px-3 pt-1 empty:hidden"><FilterChips filter={filter} setFilter={setFilter} hosts={listed.hosts} /></div>
      {isNarrowed || hosts.state().hosts.map((host) => <DraftsList key={host.id} host={host} where={where} />)}
      <SidebarGroups {...list} groups={pinned} showsProject />
      {sections.map(section)}
      <SidebarGroups {...list} groups={groups} showsProject={sort !== 'workspace'} />
      {shown === 0 && (isNarrowed || hosts.find(LOCAL)!.sessions.state().loaded) && <EmptyLine>{isNarrowed ? copy.emptyNoSessionsMatchTitle(locale) : copy.emptyNoSessionsTitle(locale)}</EmptyLine>}
      {notAnswering.map(({ id, name }) => <p key={id} role="status" className="px-4 pt-2 text-xs text-muted-foreground">{copy.hostStrip(locale, { name })}</p>)}
      {hidden.length > 0 && (
        <p className="flex items-center justify-between px-4 pt-2 text-xs text-muted-foreground">
          {copy.hostHiddenCount(locale, { count: hidden.length })}
          <Button variant="link" size="xs" onClick={() => preferences.set('sidebar.hiddenHosts', '')}>{copy.hostShowHidden(locale)}</Button>
        </p>
      )}
    </SidebarSection>
  );
}
