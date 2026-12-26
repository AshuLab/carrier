import type { EpicRow, EpicState } from './rows.ts';

export type EpicGroup = { of: EpicState | 'repo'; /** The repository's name, with no owner. */ title?: string; rows: EpicRow[]; startsFolded: boolean };

const states: EpicState[] = ['needsYou', 'running', 'waiting', 'ready', 'done', 'cancelled'];
const alwaysShown = new Set<EpicState>(['needsYou', 'running', 'waiting']);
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

/** The epics by where they are or by repository. A search is of the title, the repository or the number; by repository, the ones that are over show only in one. */
export function epicGroups(rows: EpicRow[], by: 'status' | 'repo', search = ''): EpicGroup[] {
  const wanted = search.trim();
  const found = wanted === '' ? rows : rows.filter(matcher(wanted));
  if (by === 'repo') return byRepo(wanted === '' ? found.filter((row) => isOver(row) === false) : found);
  return states.flatMap((state) => {
    const mine = found.filter((row) => row.state === state);
    const isShown = mine.length > 0 || (wanted === '' && alwaysShown.has(state));
    return isShown ? [{ of: state, rows: mine, startsFolded: state === 'done' || state === 'cancelled' }] : [];
  });
}

/** What waits for the person: the stopped epics, the last to stop first, then the ones ready to test. */
export function yourTurn(rows: EpicRow[]): EpicRow[] {
  const stoppedAt = (row: EpicRow) => (row.state === 'needsYou' ? (row.epic.finishedAt ?? row.epic.lastActivityAt ?? row.epic.stageSince) : 0);
  return [...rows.filter(({ state }) => state === 'needsYou').sort((one, other) => stoppedAt(other) - stoppedAt(one)), ...rows.filter(({ state }) => state === 'ready')];
}
