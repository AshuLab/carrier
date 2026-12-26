import { useState, useSyncExternalStore } from 'react';
import type { AllSessions } from '../../core/app/all-sessions.ts';
import { chosenHosts } from '../../core/app/host-choices.ts';
import type { Hosts } from '../../core/app/hosts.ts';
import type { Navigation } from '../../core/app/navigation.ts';
import type { PreferencesStore } from '../../core/preferences/preferences.ts';
import { sortInUse, type SessionGroup, type SessionSort } from '../../core/sessions/groups.ts';
import { archivePage, counts, sessionsPage, sidebar, snoozedPage } from '../../core/sessions/lists.ts';
import { keyOf, type SessionRow } from '../../core/sessions/rows.ts';
import { lossWords } from './loss-words.ts';
import { SessionItem } from './SessionItem.tsx';

type Props = { all: AllSessions; hosts: Hosts; preferences: PreferencesStore; where: Navigation };

/** With no design yet: the sessions of every host, the ones put off and the archived ones. */
export function SessionsPage({ all, hosts, preferences, where }: Props) {
  const { rows, hosts: listed, now } = useSyncExternalStore(all.subscribe, all.state);
  const chosen = useSyncExternalStore(preferences.subscribe, preferences.state);
  const [list, setList] = useState<'sessions' | 'snoozed' | 'archive'>('sessions');
  const [query, setQuery] = useState('');
  const count = counts(rows);
  const search = { query, now };
  const sort = sortInUse(preferences.isChosen('sidebar.sessionSort') ? chosen['sidebar.sessionSort'] : undefined, listed.length);
  const groupsOf = (): SessionGroup[] => {
    if (list === 'archive') return archivePage(rows, listed, chosen['sidebar.archiveSort'], search);
    if (list === 'snoozed') return snoozedPage(rows, listed, search);
    if (query.trim() !== '') return sessionsPage(rows, listed, sort, search);
    const shown = sidebar(rows, { hosts: listed, folded: chosenHosts(chosen['sidebar.foldedHosts']), hidden: chosenHosts(chosen['sidebar.hiddenHosts']), muted: chosenHosts(chosen['notify.mutedHosts']) }, sort, search);
    return [...shown.pinned, ...shown.sections.flatMap(({ host, groups }) => groups.map((group) => ({ ...group, title: [host.name, group.title].filter(Boolean).join(' · ') }))), ...shown.groups];
  };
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
      {list === 'archive' && count.archived > 0 && <ClearArchive hosts={hosts} rows={rows.filter(({ session }) => session.archived)} />}
      {groupsOf().map((group) => (
        <Group key={`${group.of} ${group.title}`} group={group} hosts={hosts} where={where} now={now} />
      ))}
    </section>
  );
}

function Group({ group, hosts, where, now }: { group: SessionGroup; hosts: Hosts; where: Navigation; now: number }) {
  const { hostId: at, session: open } = useSyncExternalStore(where.subscribe, where.state);
  return (
    <>
      <h2>{group.title ?? group.of}</h2>
      <ul>
        {group.rows.map((row) => {
          const looking = row.hostId === at && row.session.id === open?.sessionId;
          return <SessionItem key={keyOf(row)} row={row} actions={hosts.find(row.hostId)!.sessionActions} looking={looking} now={now} open={() => where.open(row.hostId, { sessionId: row.session.id })} gone={() => looking && where.write()} />;
        })}
      </ul>
    </>
  );
}

/** Deletes every archived session, also the ones a search leaves out. */
function ClearArchive({ hosts, rows }: { hosts: Hosts; rows: SessionRow[] }) {
  const [problem, setProblem] = useState('');
  const clear = async () => {
    setProblem('');
    const byHost = [...Map.groupBy(rows, ({ hostId }) => hostId)].map(([hostId, mine]) => ({ actions: hosts.find(hostId)!.sessionActions, sessions: mine.map(({ session }) => session) }));
    const words = (await Promise.all(byHost.map(({ actions, sessions }) => actions.losses(sessions)))).flatMap((losses) => (losses === undefined ? [] : [lossWords(losses)]));
    if (words.length > 0 && confirm(words.join('\n')) === false) return;
    const deleted = (await Promise.all(byHost.map(({ actions, sessions }) => actions.remove(sessions.map(({ id }) => id))))).flat().length;
    if (deleted < rows.length) setProblem(`${deleted} of ${rows.length} were deleted.`);
  };
  return (
    <>
      <button onClick={() => void clear().catch((error: Error) => setProblem(error.message))}>Clear</button>
      {problem && <p role="alert">{problem}</p>}
    </>
  );
}
