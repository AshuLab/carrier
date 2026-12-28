import { store } from '../../../../src/client/base/store.ts';
import { sessionRows, type SessionRow } from '../sessions/rows.ts';
import type { ListHost } from '../sessions/lists.ts';
import { shownHosts, type Hosts } from './hosts.ts';

export type AllSessionsState = { rows: SessionRow[]; hosts: ListHost[]; /** When it was put together, which the groups by day count from. */ now: number };

/** The sessions of every host in one list, put together again when a host says something, when a snooze ends and when the day does. */
export function allSessions(hosts: Hosts, localName: string) {
  const { state, set, subscribe } = store<AllSessionsState>({ rows: [], hosts: [], now: Date.now() });
  const rowsOf = sessionRows();
  let leave: (() => void)[] = [];
  let leaveHosts: (() => void)[] = [];
  let timer: ReturnType<typeof setTimeout> | undefined;

  const read = () => {
    const now = Date.now();
    const named = shownHosts(hosts.state().hosts).map((host) => ({ host, id: host.id, name: host.record?.name ?? localName, answers: host.connection.state().status === 'connected' }));
    const listed = named.map(({ host: { sessions, catalog }, ...rest }) => ({
      ...rest,
      sessions: [...sessions.state().sessions, ...sessions.state().archived],
      projects: catalog.state().projects,
      home: catalog.state().info?.home,
    }));
    const rows = rowsOf(listed, now);
    set({ rows, hosts: named.map(({ id, name, answers }) => ({ id, name, answers })), now });
    const next = Math.min(new Date(now).setHours(24, 0, 0, 0), ...rows.filter(({ snoozed }) => snoozed).map(({ session }) => session.snoozedUntil!));
    clearTimeout(timer);
    timer = setTimeout(read, next - now + 1);
  };
  const watchHosts = () => {
    for (const end of leaveHosts) end();
    leaveHosts = hosts.state().hosts.flatMap(({ sessions, connection, catalog }) => [sessions, connection, catalog].map((one) => one.subscribe(read)));
    read();
  };
  return {
    state,
    subscribe,
    start: () => {
      if (leave.length > 0) return;
      leave = [hosts.subscribe(watchHosts)];
      watchHosts();
    },
    stop: () => {
      for (const end of [...leave, ...leaveHosts]) end();
      [leave, leaveHosts] = [[], []];
      clearTimeout(timer);
    },
  };
}
export type AllSessions = ReturnType<typeof allSessions>;
