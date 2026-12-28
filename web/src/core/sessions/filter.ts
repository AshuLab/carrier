import { isListed, sessionStatuses, type SessionRow, type SessionStatus } from './rows.ts';

/** What the person ticked; nothing in one lets everything through. `projects` and `scratch` are one choice. */
export type SessionFilter = { statuses: SessionStatus[]; agents: string[]; projects: string[]; scratch: boolean; hosts: string[] };
export const noFilter: SessionFilter = { statuses: [], agents: [], projects: [], scratch: false, hosts: [] };

export const filterCount = ({ statuses, agents, projects, scratch, hosts }: SessionFilter) => statuses.length + agents.length + projects.length + hosts.length + Number(scratch);
export const isFiltering = (filter: SessionFilter) => filterCount(filter) > 0;

/** With the row's project ticked too, or the scratch ones for one of those. */
export const withPlaceOf = (filter: SessionFilter, { session, project }: SessionRow): SessionFilter =>
  session.scratch ? { ...filter, scratch: true } : { ...filter, projects: [...new Set([...filter.projects, project])] };

/** Without the hosts that are gone; with one left there is no host to choose. */
export const withHostsOf = (filter: SessionFilter, hosts: { id: string }[]): SessionFilter => ({ ...filter, hosts: hosts.length > 1 ? filter.hosts.filter((chosen) => hosts.some(({ id }) => id === chosen)) : [] });

/** What there is to tick, each with how many sessions of the list it has. */
export function filterChoices(rows: SessionRow[], hosts: { id: string }[]) {
  const counted = <Value>(values: Iterable<Value>, of: (row: SessionRow) => Value) => [...values].map((value) => ({ value, count: rows.filter((row) => isListed(row) && of(row) === value).length }));
  const inProjects = rows.filter(({ session }) => session.scratch === false);
  return {
    statuses: counted(sessionStatuses, ({ status }) => status),
    agents: counted(new Set(rows.map(({ session }) => session.agent).sort()), ({ session }) => session.agent),
    projects: counted(new Set(inProjects.map(({ project }) => project).sort()), ({ session, project }) => (session.scratch ? undefined : project)) as { value: string; count: number }[],
    scratch: rows.filter((row) => isListed(row) && row.session.scratch).length,
    hosts: hosts.length > 1 ? counted(hosts.map(({ id }) => id), ({ hostId }) => hostId) : [],
  };
}

export function filtered(rows: SessionRow[], filter: SessionFilter): SessionRow[] {
  const passes = <Value>(chosen: Value[], value: Value) => chosen.length === 0 || chosen.includes(value);
  const inPlace = ({ session, project }: SessionRow) => (session.scratch ? filter.scratch : filter.projects.includes(project)) || (filter.projects.length === 0 && filter.scratch === false);
  return rows.filter((row) => passes(filter.statuses, row.status) && passes(filter.agents, row.session.agent) && passes(filter.hosts, row.hostId) && inPlace(row));
}

/** The rows with the words in their title, project or agent, or in the name of their host when there are several. */
export function matching(rows: SessionRow[], query: string, hosts: { id: string; name: string }[]): SessionRow[] {
  const wanted = query.trim().toLowerCase();
  if (wanted === '') return rows;
  const hostName = (id: string) => (hosts.length > 1 ? hosts.find((host) => host.id === id)?.name : undefined);
  return rows.filter(({ session, project, hostId }) => [session.title, project, session.agent, hostName(hostId)].some((text) => text?.toLowerCase().includes(wanted)));
}
