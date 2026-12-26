import type { SessionRow, SessionStatus } from './rows.ts';

/** What the person ticked; nothing in one lets everything through. `projects` and `scratch` are one choice. */
export type SessionFilter = { statuses: SessionStatus[]; agents: string[]; projects: string[]; scratch: boolean; hosts: string[] };
export const noFilter: SessionFilter = { statuses: [], agents: [], projects: [], scratch: false, hosts: [] };

export const isFiltering = ({ statuses, agents, projects, scratch, hosts }: SessionFilter) => statuses.length + agents.length + projects.length + hosts.length > 0 || scratch;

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
