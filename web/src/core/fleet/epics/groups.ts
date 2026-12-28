import type { EpicRow, EpicState } from './rows.ts';

export type EpicGroup = { of: (typeof groups)[number]['of'] | 'repo'; /** The repository's name, with no owner. */ title?: string; rows: EpicRow[]; startsFolded: boolean };

const groups = [
  { of: 'needsYou', states: ['needsYou'] },
  { of: 'ready', states: ['ready'] },
  { of: 'working', states: ['running', 'resting'] },
  { of: 'upNext', states: ['waiting'] },
  { of: 'finished', states: ['done', 'cancelled'] },
] as const satisfies { of: string; states: EpicState[] }[];
const isOver = ({ state }: EpicRow) => state === 'done' || state === 'cancelled';
const shortName = (repo: string) => repo.split('/').at(-1)!;

function matcher(search: string): (row: EpicRow) => boolean {
  const words = search.toLowerCase();
  const number = words.replace(/^#/, '');
  return ({ title, repo, issue }) => title?.toLowerCase().includes(words) === true || repo.toLowerCase().includes(words) || (number !== '' && String(issue).includes(number));
}

function byRepo(rows: EpicRow[]): EpicGroup[] {
  const repos = [...Map.groupBy(rows, ({ repo }) => repo)].map(([repo, mine]) => ({ repo, title: shortName(repo), mine }));
  repos.sort((one, other) => one.title.localeCompare(other.title, undefined, { sensitivity: 'base' }) || one.repo.localeCompare(other.repo));
  return repos.map(({ title, mine }) => ({ of: 'repo', title, rows: mine.toSorted((one, other) => one.issue - other.issue), startsFolded: false }));
}

/** The epics by where they are or by repository, with no empty group. A search is of the title, the repository or the number; by repository, the ones that are over show only in one. */
export function epicGroups(rows: EpicRow[], by: 'status' | 'repo', search = ''): EpicGroup[] {
  const wanted = search.trim();
  const found = wanted === '' ? rows : rows.filter(matcher(wanted));
  if (by === 'repo') return byRepo(wanted === '' ? found.filter((row) => isOver(row) === false) : found);
  return groups.flatMap(({ of, states }) => {
    const mine = states.flatMap((state) => found.filter((row) => row.state === state));
    // the ones that are over keep the order Fleet gives them, the newest first
    return mine.length > 0 ? [{ of, rows: of === 'finished' ? found.filter(isOver) : mine, startsFolded: of === 'finished' }] : [];
  });
}

/** The stopped epics that wait for the person, the last to stop first. */
export function yourTurn(rows: EpicRow[]) {
  const stoppedAt = ({ epic: { finishedAt, lastActivityAt, stageSince } }: Extract<EpicRow, { state: 'needsYou' }>) => finishedAt ?? lastActivityAt ?? stageSince;
  return rows.filter((row) => row.state === 'needsYou').sort((one, other) => stoppedAt(other) - stoppedAt(one));
}
