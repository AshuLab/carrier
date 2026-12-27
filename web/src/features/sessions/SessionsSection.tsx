import { ChevronRightIcon, MessagesSquareIcon, PlusIcon } from '@/components/icons';
import { useState, useSyncExternalStore } from 'react';
import { Dot } from '@/components/Dot';
import { EmptyLine } from '@/components/EmptyState';
import { SidebarSection } from '@/components/SidebarSection';
import { Badge } from '@/components/ui/badge';
import { Button } from '@/components/ui/button';
import type { AllSessions } from '../../core/app/all-sessions.ts';
import { setHostChoice } from '../../core/app/host-choices.ts';
import { LOCAL } from '../../core/app/hosts.ts';
import { chosenSort, personSidebar } from '../../core/app/person-sidebar.ts';
import * as copy from '../../core/copy/copy.generated.ts';
import { isFiltering, noFilter, withHostsOf, withPlaceOf } from '../../core/sessions/filter.ts';
import { counts, type HostSection } from '../../core/sessions/lists.ts';
import { DraftsList } from './DraftsList.tsx';
import { SidebarGroups } from './SidebarGroups.tsx';
import { SortMenu } from './SortMenu.tsx';
import type { App } from './useSessionDeeds.ts';

const locale = navigator.language;

/** The sessions: the pinned ones, then by the order the person chose. */
export function SessionsSection({ all, isOpen, press, ...app }: App & { all: AllSessions; isOpen: boolean; press(): void }) {
  const { hosts, where, preferences } = app;
  const listed = useSyncExternalStore(all.subscribe, all.state);
  useSyncExternalStore(preferences.subscribe, preferences.state);
  const { view } = useSyncExternalStore(where.subscribe, where.state);
  const [query, setQuery] = useState<string>();
  const [ticked, setFilter] = useState(noFilter);
  const filter = withHostsOf(ticked, listed.hosts);
  const { pinned, sections, groups, shown } = personSidebar(listed, preferences, query, filter);
  const isNarrowed = Boolean(query?.trim()) || isFiltering(filter);
  const { open } = counts(listed.rows);
  const sort = chosenSort(preferences, listed.hosts.length);
  const list = { ...app, listed, filterBy: (row: Parameters<typeof withPlaceOf>[1]) => setFilter(withPlaceOf(filter, row)) };

  const section = ({ host, groups: mine, folded, attention }: HostSection) => (
    <section key={host.id} aria-label={host.name}>
      <Button variant="ghost" size="sm" className="mx-2 mt-2" aria-expanded={folded === false} onClick={() => setHostChoice(preferences, 'sidebar.foldedHosts', hosts.state().hosts, host.id, folded === false)}>
        <ChevronRightIcon className={folded ? '' : 'rotate-90'} />{host.name}
        {attention && <Dot tone="attention" label={copy.sessionStatusNeedsYou(locale)} />}
      </Button>
      {host.answers === false && <p className="px-4 text-xs text-muted-foreground">{copy.explorerHostDownTitle(locale)}</p>}
      <SidebarGroups {...list} groups={mine} />
    </section>
  );

  return (
    <SidebarSection
      icon={<MessagesSquareIcon />} title={copy.sidebarSessions(locale)} badge={open > 0 && <Badge variant="secondary">{open}</Badge>}
      isCurrent={view === 'sessions'} isOpen={isOpen} press={press}
      search={{ query, setQuery, label: copy.sessionsSearch(locale), closeLabel: copy.archiveClearSearch(locale), disabled: open === 0 }}
      tools={(
        <>
          <SortMenu sort={sort} setSort={(next) => preferences.set('sidebar.sessionSort', next)} filter={filter} setFilter={setFilter} rows={listed.rows} hosts={listed.hosts} />
          <Button variant="ghost" size="icon-sm" aria-label={copy.sessionsNew(locale)} title={copy.sessionsNew(locale)} onClick={where.write}><PlusIcon /></Button>
        </>
      )}
    >
      {isNarrowed || hosts.state().hosts.map((host) => <DraftsList key={host.id} host={host} where={where} />)}
      <SidebarGroups {...list} groups={pinned} showsProject />
      {sections.map(section)}
      <SidebarGroups {...list} groups={groups} showsProject={sort !== 'workspace'} />
      {shown === 0 && (isNarrowed || hosts.find(LOCAL)!.sessions.state().loaded) && <EmptyLine>{isNarrowed ? copy.emptyNoSessionsMatchTitle(locale) : copy.emptyNoSessionsTitle(locale)}</EmptyLine>}
      {isFiltering(filter) && <Button variant="link" size="sm" className="mx-2" onClick={() => setFilter(noFilter)}>{copy.sessionsClearFilters(locale)}</Button>}
    </SidebarSection>
  );
}
