import { InboxIcon, PlusIcon } from '@/components/icons';
import { useState, useSyncExternalStore, type ReactNode } from 'react';
import { EmptyState } from '@/components/EmptyState';
import { HeaderSearch } from '@/components/HeaderSearch';
import { useAsk } from '@/components/Ask';
import { Button } from '@/components/ui/button';
import { ItemGroup } from '@/components/ui/item';
import { Select, SelectContent, SelectItem, SelectTrigger, SelectValue } from '@/components/ui/select';
import { toast } from '@/components/ui/toast';
import type { AllSessions } from '../../core/app/all-sessions.ts';
import { clearArchive } from '../../core/app/clear-archive.ts';
import { LOCAL } from '../../core/app/hosts.ts';
import { chosenSort } from '../../core/app/person-sidebar.ts';
import * as copy from '../../core/copy/copy.generated.ts';
import { isFiltering, noFilter, withHostsOf, withPlaceOf } from '../../core/sessions/filter.ts';
import { archivePage, counts, sessionsPage } from '../../core/sessions/lists.ts';
import { keyOf, type SessionRow } from '../../core/sessions/rows.ts';
import { FilterChips } from './FilterChips.tsx';
import { NewScratch } from './NewScratch.tsx';
import { PageHeader } from '../shell/PageHeader.tsx';
import { clearWords, groupTitle } from './session-words.ts';
import { SessionLine } from './SessionLine.tsx';
import { useRowKeys } from './useRowKeys.ts';
import { SortMenu } from './SortMenu.tsx';
import { useSessionDeeds, type App } from './useSessionDeeds.ts';

const locale = navigator.language;
export type SessionsListName = 'sessions' | 'archive';
const words = {
  sessions: { title: copy.sidebarSessions, search: copy.sessionsSearch, none: copy.emptyNoSessionsTitle, line: copy.emptyNoSessionsLine },
  archive: { title: copy.archiveTitle, search: copy.archiveSearchSessions, none: copy.emptyNothingArchivedTitle, line: copy.emptyNothingArchivedLine },
};
const archiveSorts = { dateArchived: copy.archiveSortDateArchived(locale), project: copy.archiveSortProject(locale) };

const filteredWords = (shown: number, { open: active, waiting }: { open: number; waiting: number }) => (waiting > 0 ? copy.sessionsSubtitleFilteredWaiting(locale, { shown, active, waiting }) : copy.sessionsSubtitleFiltered(locale, { shown, active }));

/** The sessions of every host, the ones put off or the archived ones. */
export function SessionsPage({ all, list, ...app }: App & { all: AllSessions; list: SessionsListName }) {
  const { hosts, preferences, where } = app;
  const { rows, hosts: listed, now } = useSyncExternalStore(all.subscribe, all.state);
  const chosen = useSyncExternalStore(preferences.subscribe, preferences.state);
  const deedsOf = useSessionDeeds(app);
  const rowKeys = useRowKeys(list === 'sessions');
  const [ticked, setFilter] = useState(noFilter);
  const [query, setQuery] = useState('');
  const filter = withHostsOf(ticked, listed);
  const count = counts(rows);
  const search = { query, now };
  const sort = chosenSort(preferences, listed.length);
  const groups = list === 'archive' ? archivePage(rows, listed, chosen['sidebar.archiveSort'], search) : sessionsPage(rows, listed, sort, { ...search, filter });
  const { title, search: searchWords, none, line } = words[list];
  const shown = groups.reduce((sum, group) => sum + group.rows.length, 0);
  const subtitle = { sessions: query.trim() !== '' ? copy.sessionsResultCount(locale, { count: shown }) : isFiltering(filter) ? filteredWords(shown, count) : count.waiting > 0 ? copy.sessionsSubtitleActiveWaiting(locale, { active: count.open, waiting: count.waiting }) : copy.sessionsSubtitleActive(locale, { active: count.open }), archive: copy.archiveCount(locale, { count: count.archived }) }[list];
  const isNarrowedByWords = query.trim() !== '';
  const isNarrowed = isNarrowedByWords || (list === 'sessions' && isFiltering(filter));
  const hostName = (row: SessionRow) => (row.hostId !== LOCAL && (isNarrowedByWords || sort !== 'host') ? listed.find(({ id }) => id === row.hostId)?.name : undefined);
  const tools: Record<SessionsListName, ReactNode> = {
    sessions: (
      <>
        <SortMenu sort={sort} setSort={(next) => preferences.set('sidebar.sessionSort', next)} filter={filter} setFilter={setFilter} rows={rows} hosts={listed} isWide />
        <NewScratch {...app} isWide />
        <Button variant="secondary" className="rounded-full" aria-label={copy.sessionsNew(locale)} onClick={where.write}><PlusIcon /><span className="max-md:hidden">{copy.sessionsNew(locale)}</span></Button>
      </>
    ),
    archive: (
      <>
        <Select items={archiveSorts} value={chosen['sidebar.archiveSort']} onValueChange={(next) => next && preferences.set('sidebar.archiveSort', next)}>
          <SelectTrigger size="sm" aria-label={copy.archiveSort(locale)}><SelectValue /></SelectTrigger>
          <SelectContent>{Object.entries(archiveSorts).map(([value, label]) => <SelectItem key={value} value={value}>{label}</SelectItem>)}</SelectContent>
        </Select>
        {count.archived > 0 && <ClearArchive hosts={hosts} where={where} rows={rows.filter(({ session }) => session.archived)} />}
      </>
    ),
  };
  return (
    <>
      <PageHeader where={where} title={title(locale)} subtitle={subtitle}>
        <HeaderSearch label={searchWords(locale)} closeLabel={copy.archiveClearSearch(locale)} query={query} setQuery={setQuery} isOpen={list === 'archive'} />
        {tools[list]}
      </PageHeader>
      <div {...rowKeys} className="min-h-0 flex-1 overflow-y-auto outline-none">
        <div className="mx-auto flex w-full flex-col gap-4 px-3 py-2">
          {list === 'sessions' && <FilterChips filter={filter} setFilter={setFilter} hosts={listed} />}
          {groups.map((group) => (
            <section key={`${group.of} ${group.title}`}>
              <h2 className="flex items-baseline gap-1.5 px-3 pb-1 text-sm font-semibold">{groupTitle(group)}<span className="text-xs font-normal text-muted-foreground">{copy.sessionsCount(locale, { count: group.rows.length })}</span></h2>
              <ItemGroup className="gap-0">
                {group.rows.map((row) => <SessionLine key={keyOf(row)} row={row} host={hosts.find(row.hostId) ?? hosts.find(LOCAL)!} showsProject={isNarrowedByWords || (list === 'archive' ? chosen['sidebar.archiveSort'] !== 'project' : sort !== 'workspace')} deeds={deedsOf(row, list === 'sessions' ? () => setFilter(withPlaceOf(filter, row)) : undefined)} hostName={hostName(row)} chosen={chosen} now={now} />)}
              </ItemGroup>
            </section>
          ))}
          {groups.length === 0 && (
            <EmptyState icon={<InboxIcon />} title={isNarrowed ? copy.emptyNoSessionsMatchTitle(locale) : none(locale)} line={isNarrowed ? copy.emptyNoSessionsMatchLine(locale) : line(locale)} />
          )}
        </div>
      </div>
    </>
  );
}

/** Deletes every archived session, also the ones a search leaves out. */
function ClearArchive({ hosts, where, rows }: Pick<App, 'hosts' | 'where'> & { rows: SessionRow[] }) {
  const ask = useAsk();
  const { length: count } = rows;
  const clear = async () => {
    const deleted = await clearArchive(hosts, where, rows, async (losses) =>
      (await ask({ title: copy.archiveClearTitle(locale, { count }), detail: clearWords(losses), action: copy.archiveClearConfirm(locale, { count }), destructive: true })) !== undefined);
    if (deleted !== undefined && deleted < count) toast.add({ type: 'error', title: copy.archiveClearPartial(locale, { total: count, deleted, message: '' }) });
  };
  return <Button variant="outline" size="sm" onClick={() => void clear().catch((error: Error) => toast.add({ type: 'error', title: error.message }))}>{copy.archiveClearSessions(locale)}</Button>;
}
