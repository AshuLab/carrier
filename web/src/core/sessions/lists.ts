import { filtered, isFiltering, matching, noFilter, type SessionFilter } from './filter.ts';
import { byProject, group, lastActiveFirst, newestFirst, ordered, startOfDay, type SessionGroup, type SessionSort } from './groups.ts';
import { isListed, needsPerson, type SessionRow } from './rows.ts';

/** `name` is what a host is called; the ones in the lists are in the order they are drawn. */
export type ListHost = { id: string; name: string; answers: boolean };
type Search = { query?: string; now: number };

/** The numbers beside the lists. */
export const counts = (rows: SessionRow[]) => ({
  open: rows.filter(isListed).length, waiting: rows.filter(needsPerson).length, snoozed: rows.filter(({ session, snoozed }) => snoozed && session.archived === false).length, archived: rows.filter(({ session }) => session.archived).length,
});

export type HostSection = { host: ListHost; groups: SessionGroup[]; folded: boolean; /** It is folded and one of its sessions waits for the person. */ attention: boolean };
export type Sidebar = { pinned: SessionGroup[]; sections: HostSection[]; groups: SessionGroup[]; hidden: ListHost[]; notAnswering: ListHost[]; shown: number };
type SidebarHosts = { hosts: ListHost[]; folded?: string[]; hidden?: string[]; muted?: string[] };

/** The list beside a conversation: the pinned ones first and, by host, a section for each. A search or a filter opens what is folded and leaves out a host with nothing to show. */
export function sidebar(rows: SessionRow[], { hosts, folded = [], hidden = [], muted = [] }: SidebarHosts, sort: SessionSort, { query = '', filter = noFilter, now }: Search & { filter?: SessionFilter }): Sidebar {
  const away = hosts.length > 1 ? hosts.filter(({ id }) => hidden.includes(id)) : [];
  const shownHosts = hosts.filter((host) => away.includes(host) === false);
  const narrowing = isFiltering(filter) || query.trim() !== '';
  const listed = matching(filtered(rows.filter((row) => isListed(row) && shownHosts.some(({ id }) => id === row.hostId)), filter), query, hosts);
  const rest = listed.filter(({ session }) => session.pinned === false);
  const byHost = sort === 'host';
  const sections = shownHosts.flatMap((host): HostSection[] => {
    const mine = rest.filter(({ hostId }) => hostId === host.id);
    if (narrowing && mine.length === 0) return [];
    const isFolded = folded.includes(host.id) && narrowing === false;
    const attention = isFolded && muted.includes(host.id) === false && listed.some((row) => row.hostId === host.id && needsPerson(row));
    return [{ host, groups: isFolded ? [] : byProject(mine), folded: isFolded, attention }];
  });
  return {
    pinned: group('pinned', listed.filter(({ session }) => session.pinned)), sections: byHost ? sections : [], groups: byHost ? [] : ordered(rest, sort, hosts, now), hidden: away,
    notAnswering: byHost ? [] : shownHosts.filter(({ answers }) => answers === false), shown: listed.length,
  };
}

/** The Sessions page. A search looks in the archived ones too, after the others. */
export function sessionsPage(rows: SessionRow[], hosts: ListHost[], sort: SessionSort, { query = '', filter = noFilter, now }: Search & { filter?: SessionFilter }): SessionGroup[] {
  const kept = filtered(rows, filter);
  if (query.trim() === '') return [...group('pinned', kept.filter((row) => isListed(row) && row.session.pinned)), ...ordered(kept.filter((row) => isListed(row) && row.session.pinned === false), sort, hosts, now)];
  const archivedLast = (one: SessionRow, other: SessionRow) => Number(one.session.archived) - Number(other.session.archived) || newestFirst(one, other);
  return group('results', matching(kept, query, hosts), archivedLast);
}

/** The Archive, by the last activity or by project. */
export function archivePage(rows: SessionRow[], hosts: ListHost[], sort: 'dateArchived' | 'project', { query = '', now }: Search): SessionGroup[] {
  const archived = matching(rows.filter(({ session }) => session.archived), query, hosts);
  if (query.trim() !== '') return group('results', archived, lastActiveFirst);
  if (sort === 'project') return byProject(archived, lastActiveFirst);
  const cutoff = now - 30 * 86_400_000;
  const isRecent = ({ session }: SessionRow) => session.lastActiveAt >= cutoff;
  return [...group('lastMonth', archived.filter(isRecent), lastActiveFirst), ...group('older', archived.filter((row) => isRecent(row) === false), lastActiveFirst)];
}

/** The archived ones in the sidebar, which has an order of its own. */
export const archiveList = (rows: SessionRow[], hosts: ListHost[], sort: SessionSort, now: number): SessionGroup[] => ordered(rows.filter(({ session }) => session.archived), sort, hosts, now);

/** The ones put off, by the day they come back, soonest first. */
export function snoozedPage(rows: SessionRow[], hosts: ListHost[], { query = '', now }: Search): SessionGroup[] {
  const until = ({ session }: SessionRow) => session.snoozedUntil ?? Infinity;
  const snoozed = matching(rows.filter(({ session, snoozed }) => snoozed && session.archived === false), query, hosts);
  const between = (from: number, to: number) => snoozed.filter((row) => until(row) >= from && until(row) < to);
  const [tomorrow, later] = [startOfDay(now, 1), startOfDay(now, 2)];
  const soonest = (one: SessionRow, other: SessionRow) => until(one) - until(other);
  return [...group('today', between(0, tomorrow), soonest), ...group('tomorrow', between(tomorrow, later), soonest), ...group('later', between(later, Infinity), soonest)];
}
