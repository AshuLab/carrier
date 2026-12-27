import { ChevronRightIcon, PlusIcon } from 'lucide-react';
import { useState, useSyncExternalStore } from 'react';
import { EmptyLine } from '@/components/EmptyState';
import { Dot } from '@/components/Dot';
import { Button } from '@/components/ui/button';
import { SidebarContent, SidebarGroup, SidebarGroupContent, SidebarGroupLabel, SidebarHeader, SidebarInput, SidebarMenu } from '@/components/ui/sidebar';
import type { AllSessions } from '../../core/app/all-sessions.ts';
import { setHostChoice } from '../../core/app/host-choices.ts';
import { chosenSort, personSidebar } from '../../core/app/person-sidebar.ts';
import * as copy from '../../core/copy/copy.generated.ts';
import { isFiltering, noFilter, withHostsOf, withPlaceOf } from '../../core/sessions/filter.ts';
import type { SessionGroup } from '../../core/sessions/groups.ts';
import { counts, type HostSection } from '../../core/sessions/lists.ts';
import { keyOf } from '../../core/sessions/rows.ts';
import { DraftsList } from './DraftsList.tsx';
import { groupTitle } from './session-words.ts';
import { SidebarRow } from './SidebarRow.tsx';
import { SortMenu } from './SortMenu.tsx';
import { useSessionDeeds, type App } from './useSessionDeeds.ts';

const locale = navigator.language;

/** The sessions beside a conversation: the pinned ones, then by the order the person chose. */
export function SidebarSessions({ all, ...app }: App & { all: AllSessions }) {
  const { hosts, where, preferences } = app;
  const listed = useSyncExternalStore(all.subscribe, all.state);
  const chosen = useSyncExternalStore(preferences.subscribe, preferences.state);
  const { hostId, session: open } = useSyncExternalStore(where.subscribe, where.state);
  const [query, setQuery] = useState('');
  const [ticked, setFilter] = useState(noFilter);
  const deedsOf = useSessionDeeds(app);
  const filter = withHostsOf(ticked, listed.hosts);
  const { pinned, sections, groups, shown } = personSidebar(listed, preferences, query, filter);
  const isNarrowed = query.trim() !== '' || isFiltering(filter);

  const drawn = (group: SessionGroup) => (
    <SidebarGroup key={`${group.of} ${group.title}`} className="py-1">
      <SidebarGroupLabel>{groupTitle(group)}</SidebarGroupLabel>
      <SidebarGroupContent>
        <SidebarMenu>
          {group.rows.map((row) => (
            <SidebarRow key={keyOf(row)} row={row} deeds={deedsOf(row, () => setFilter(withPlaceOf(filter, row)))} looking={row.hostId === hostId && row.session.id === open?.sessionId} chosen={chosen} now={listed.now} />
          ))}
        </SidebarMenu>
      </SidebarGroupContent>
    </SidebarGroup>
  );
  const section = ({ host, groups: mine, folded, attention }: HostSection) => (
    <section key={host.id} aria-label={host.name}>
      <Button variant="ghost" size="sm" className="mx-2 mt-2" aria-expanded={folded === false} onClick={() => setHostChoice(preferences, 'sidebar.foldedHosts', hosts.state().hosts, host.id, folded === false)}>
        <ChevronRightIcon className={folded ? '' : 'rotate-90'} />{host.name}
        {attention && <Dot tone="attention" label={copy.sessionStatusNeedsYou(locale)} />}
      </Button>
      {host.answers === false && <p className="px-4 text-xs text-muted-foreground">{copy.explorerHostDownTitle(locale)}</p>}
      {mine.map(drawn)}
    </section>
  );

  return (
    <>
      <SidebarHeader>
        <div className="flex items-center gap-1">
          <Button variant="ghost" size="sm" onClick={() => where.show('sessions')}>{copy.sidebarSessions(locale)} <span className="text-muted-foreground tabular-nums">{counts(listed.rows).open}</span></Button>
          <span className="ml-auto" />
          <SortMenu sort={chosenSort(preferences, listed.hosts.length)} setSort={(sort) => preferences.set('sidebar.sessionSort', sort)} filter={filter} setFilter={setFilter} rows={listed.rows} hosts={listed.hosts} />
          <Button variant="ghost" size="icon-sm" aria-label={copy.sessionsNew(locale)} title={copy.sessionsNew(locale)} onClick={where.write}><PlusIcon /></Button>
        </div>
        <SidebarInput id="search" type="search" aria-label={copy.sessionsSearch(locale)} placeholder={copy.sessionsSearch(locale)} value={query} onChange={({ target }) => setQuery(target.value)} />
      </SidebarHeader>
      <SidebarContent className="gap-0">
        {isNarrowed || hosts.state().hosts.map((host) => <DraftsList key={host.id} host={host} where={where} />)}
        {pinned.map(drawn)}
        {sections.map(section)}
        {groups.map(drawn)}
        {shown === 0 && <EmptyLine>{isNarrowed ? copy.emptyNoSessionsMatchTitle(locale) : copy.emptyNoSessionsTitle(locale)}</EmptyLine>}
      </SidebarContent>
    </>
  );
}
