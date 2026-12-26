import { useState, useSyncExternalStore } from 'react';
import type { AllSessions } from '../../core/app/all-sessions.ts';
import { clearArchive } from '../../core/app/clear-archive.ts';
import type { Hosts } from '../../core/app/hosts.ts';
import type { Navigation } from '../../core/app/navigation.ts';
import { chosenSort, personSidebar } from '../../core/app/person-sidebar.ts';
import type { PreferencesStore } from '../../core/preferences/preferences.ts';
import { isFiltering, noFilter, withHostsOf, withPlaceOf } from '../../core/sessions/filter.ts';
import type { SessionGroup, SessionSort } from '../../core/sessions/groups.ts';
import { archivePage, counts, sessionsPage, snoozedPage } from '../../core/sessions/lists.ts';
import { keyOf, type SessionRow } from '../../core/sessions/rows.ts';
import { SessionsFilter } from './SessionsFilter.tsx';
import { lossWords } from './loss-words.ts';
import { SessionItem } from './SessionItem.tsx';

export type SessionsListName = 'sessions' | 'snoozed' | 'archive';
type Props = { all: AllSessions; hosts: Hosts; preferences: PreferencesStore; where: Navigation; list: SessionsListName; setList(list: SessionsListName): void };

/** With no design yet: the sessions of every host, the ones put off and the archived ones. */
export function SessionsPage({ all, hosts, preferences, where, list, setList }: Props) {
  const { rows, hosts: listed, now } = useSyncExternalStore(all.subscribe, all.state);
  const chosen = useSyncExternalStore(preferences.subscribe, preferences.state);
  const [ticked, setFilter] = useState(noFilter);
  const filter = withHostsOf(ticked, listed);
  const [query, setQuery] = useState('');
  const count = counts(rows);
  const search = { query, now };
  const sort = chosenSort(preferences, listed.length);
  const groupsOf = (): SessionGroup[] => {
    if (list === 'archive') return archivePage(rows, listed, chosen['sidebar.archiveSort'], search);
    if (list === 'snoozed') return snoozedPage(rows, listed, search);
    if (query.trim() !== '' || isFiltering(filter)) return sessionsPage(rows, listed, sort, { ...search, filter });
    const shown = personSidebar({ rows, hosts: listed, now }, preferences);
    const byHost = shown.sections.flatMap(({ host, groups: mine }) => mine.map((group) => ({ ...group, title: [host.name, group.title].filter(Boolean).join(' · ') })));
    return [...shown.pinned, ...byHost, ...shown.groups];
  };
  const groups = groupsOf();
  return (
    <section>
      <h1>Sessions</h1>
      <button onClick={where.write}>New session</button> <button onClick={() => setList('sessions')}>{count.open} open, {count.waiting} waiting</button>{' '}
      <button onClick={() => setList('snoozed')}>{count.snoozed} snoozed</button> <button onClick={() => setList('archive')}>{count.archived} archived</button>
      <input aria-label="Search" value={query} onChange={(event) => setQuery(event.target.value)} />
      {list === 'sessions' && (
        <select aria-label="Order" value={sort} onChange={(event) => preferences.set('sidebar.sessionSort', event.target.value as SessionSort)}>
          {(['host', 'workspace', 'age', 'status'] as const).filter((one) => one !== 'host' || listed.length > 1).map((one) => <option key={one}>{one}</option>)}
        </select>
      )}
      {list === 'archive' && count.archived > 0 && <ClearArchive hosts={hosts} where={where} rows={rows.filter(({ session }) => session.archived)} />}
      {list === 'sessions' && <SessionsFilter filter={filter} change={setFilter} rows={rows} hosts={listed} />}
      {groups.map((group) => (
        <Group key={`${group.of} ${group.title}`} group={group} hosts={hosts} where={where} asks={chosen['chat.confirmDelete']} now={now} filterBy={list === 'sessions' ? (row) => setFilter(withPlaceOf(filter, row)) : undefined} />
      ))}
      {groups.length === 0 && <p>No sessions.</p>}
    </section>
  );
}

type GroupProps = { group: SessionGroup; hosts: Hosts; where: Navigation; asks: boolean; now: number; filterBy?(row: SessionRow): void };
function Group({ group, hosts, where, asks, now, filterBy }: GroupProps) {
  const { hostId: at, session: open } = useSyncExternalStore(where.subscribe, where.state);
  return (
    <>
      <h2>{group.title ?? group.of}</h2>
      <ul>
        {group.rows.map((row) => {
          const looking = row.hostId === at && row.session.id === open?.sessionId;
          return (
            <SessionItem
              key={keyOf(row)}
              row={row}
              actions={hosts.find(row.hostId)!.sessionActions}
              looking={looking}
              asks={asks}
              now={now}
              filterBy={filterBy && (() => filterBy(row))}
              open={() => where.open(row.hostId, { sessionId: row.session.id })}
              gone={() => where.forget(row.hostId, row.session.id)}
            />
          );
        })}
      </ul>
    </>
  );
}

/** Deletes every archived session, also the ones a search leaves out. */
function ClearArchive({ hosts, where, rows }: { hosts: Hosts; where: Navigation; rows: SessionRow[] }) {
  const [problem, setProblem] = useState('');
  const clear = async () => {
    setProblem('');
    const deleted = await clearArchive(hosts, where, rows, (losses) => confirm(losses.map(lossWords).join('\n')));
    if (deleted !== undefined && deleted < rows.length) setProblem(`${deleted} of ${rows.length} were deleted.`);
  };
  return (
    <>
      <button onClick={() => void clear().catch((error: Error) => setProblem(error.message))}>Clear</button>
      {problem && <p role="alert">{problem}</p>}
    </>
  );
}
