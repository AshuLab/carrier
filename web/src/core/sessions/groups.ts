import { sessionStatuses, type SessionRow, type SessionStatus } from './rows.ts';

export type SessionSort = 'host' | 'workspace' | 'age' | 'status';
/** `title` is of a project or a host, whose name is not a word of ours. */
export type SessionGroup = { of: 'pinned' | 'scratch' | 'project' | 'host' | 'today' | 'yesterday' | 'lastWeek' | 'lastMonth' | 'older' | 'tomorrow' | 'later' | 'results' | SessionStatus; title?: string; rows: SessionRow[] };

type Order = (one: SessionRow, other: SessionRow) => number;
export const newestFirst: Order = (one, other) => other.sortedAt - one.sortedAt;
export const lastActiveFirst: Order = (one, other) => other.session.lastActiveAt - one.session.lastActiveAt;

/** The group, or none when it is empty. */
export const group = (of: SessionGroup['of'], rows: SessionRow[], order: Order = newestFirst): SessionGroup[] => (rows.length === 0 ? [] : [{ of, rows: rows.toSorted(order) }]);

/** The start of a day so many days from now. */
export function startOfDay(now: number, days = 0): number {
  const date = new Date(now);
  date.setDate(date.getDate() + days);
  return date.setHours(0, 0, 0, 0);
}

/** One for each project, by name, after the scratch sessions. */
export function byProject(rows: SessionRow[], order: Order = newestFirst): SessionGroup[] {
  const projects = Map.groupBy(rows.filter(({ session }) => session.scratch === false), ({ project }) => project);
  const named = [...projects].map(([title, mine]): SessionGroup => ({ of: 'project', title, rows: mine.toSorted(order) }));
  return [...group('scratch', rows.filter(({ session }) => session.scratch), order), ...named.sort((one, other) => one.title!.localeCompare(other.title!, undefined, { sensitivity: 'base' }))];
}

function byAge(rows: SessionRow[], now: number): SessionGroup[] {
  const [today, yesterday, week] = [startOfDay(now), startOfDay(now, -1), startOfDay(now, -7)];
  const between = (from: number, to: number) => rows.filter(({ sortedAt }) => sortedAt >= from && sortedAt < to);
  return [...group('today', between(today, Infinity)), ...group('yesterday', between(yesterday, today)), ...group('lastWeek', between(week, yesterday)), ...group('older', between(-Infinity, week))];
}

/** The rows in the order chosen; with `host`, one group for each. */
export function ordered(rows: SessionRow[], sort: SessionSort, hosts: { id: string; name: string }[], now: number): SessionGroup[] {
  if (sort === 'workspace') return byProject(rows);
  if (sort === 'age') return byAge(rows, now);
  if (sort === 'status') return sessionStatuses.flatMap((status) => group(status, rows.filter((row) => row.status === status)));
  return hosts.flatMap(({ id, name }) => group('host', rows.filter(({ hostId }) => hostId === id)).map((mine) => ({ ...mine, title: name })));
}

/** The sort in use: by host means nothing with one host, and is where the person starts with several. */
export const sortInUse = (chosen: SessionSort | undefined, hosts: number): SessionSort => (hosts > 1 ? (chosen ?? 'host') : chosen === undefined || chosen === 'host' ? 'workspace' : chosen);
