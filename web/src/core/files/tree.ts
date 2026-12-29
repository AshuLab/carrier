import type { SessionsReplies } from '../../../../src/client/connection/protocol.ts';

// The folder of a session as the rows a tree shows, and what a key does in it, the same as the Mac's (`apple/Sources/CarrierCore/Files/FileTree.swift`).

export type Folder = SessionsReplies['sessionFolder'];
export type Entry = Folder['entries'][number];
export type Changes = SessionsReplies['sessionChanges'];
type Change = Changes['files'][number];

export type TreeRow =
  | {
      row: 'entry';
      path: string;
      name: string;
      depth: number;
      kind: 'folder' | 'file' | 'link';
      open: boolean;
      ignored: boolean;
      change?: Change['status'];
      /** Something in this folder changed. */
      holdsChanges: boolean;
      /** The folder it is in, where the list is flat. */
      within?: string;
    }
  /** A folder being read, or a list with more than it says. */
  | { row: 'loading' | 'cut'; path: string; depth: number };
type EntryRow = Extract<TreeRow, { row: 'entry' }>;

export const parentOf = (path: string) => path.split('/').slice(0, -1).join('/');
export const nameOf = (path: string) => path.split('/').at(-1)!;
export const joined = (folder: string, name: string) => (folder === '' ? name : `${folder}/${name}`);
/** The folders that hold a path, the outermost first. */
export const foldersOf = (path: string): string[] => path.split('/').slice(0, -1).map((_, at, all) => all.slice(0, at + 1).join('/'));
/** A link that leads to a folder opens as one. */
export const opens = ({ kind, folder }: Entry) => kind === 'folder' || folder === true;

export function treeRows(folders: Record<string, Folder>, expanded: ReadonlySet<string>, changes: Change[] = []): TreeRow[] {
  const marks = new Map(changes.map(({ path, status }) => [path, status]));
  const holding = new Set(changes.flatMap(({ path }) => foldersOf(path)));
  const rowsOf = (folder: string, depth: number): TreeRow[] => {
    const listing = folders[folder];
    if (listing === undefined) return [{ row: 'loading', path: folder, depth }];
    const rows = listing.entries.flatMap((entry): TreeRow[] => {
      const path = joined(folder, entry.name);
      const isFolder = opens(entry);
      const open = isFolder && expanded.has(path);
      const row: TreeRow = { row: 'entry', path, name: entry.name, depth, kind: isFolder ? 'folder' : entry.kind, open, ignored: entry.ignored, change: marks.get(path), holdsChanges: isFolder && holding.has(path) };
      return open ? [row, ...rowsOf(path, depth + 1)] : [row];
    });
    return listing.truncated ? [...rows, { row: 'cut', path: folder, depth }] : rows;
  };
  return folders[''] === undefined ? [] : rowsOf('', 0);
}

/** Files with no tree, as the ones found or the ones that changed. */
export function flatRows(paths: string[], isCut: boolean, changes: Change[] = []): TreeRow[] {
  const marks = new Map(changes.map(({ path, status }) => [path, status]));
  const rows = paths.map((path): TreeRow => ({ row: 'entry', path, name: nameOf(path), depth: 0, kind: 'file', open: false, ignored: false, change: marks.get(path), holdsChanges: false, within: parentOf(path) || undefined }));
  return isCut ? [...rows, { row: 'cut', path: '', depth: 0 }] : rows;
}
export function changedRows({ files, truncated }: Changes): TreeRow[] {
  const paths = files.map(({ path }) => path).sort((one, other) => nameOf(one).localeCompare(nameOf(other), undefined, { sensitivity: 'base' }) || one.localeCompare(other));
  return flatRows(paths, truncated, files);
}

export type TreeKey = 'up' | 'down' | 'left' | 'right' | 'home' | 'end' | 'activate';
/** What a key does: moves to a row, opens or closes a folder, or shows a file. */
export function treeStep(key: TreeKey, rows: TreeRow[], selected: string | undefined): { select: string } | { toggle: string } | { show: string } | undefined {
  const entries = rows.filter((row): row is EntryRow => row.row === 'entry');
  const select = (row: EntryRow | undefined) => row && { select: row.path };
  const at = entries.findIndex(({ path }) => path === selected);
  const row = entries[at];
  if (key === 'home') return select(entries[0]);
  if (key === 'end') return select(entries.at(-1));
  if (row === undefined) return select(entries[0]);
  const isFolder = row.kind === 'folder';
  if (key === 'up') return at === 0 ? undefined : select(entries[at - 1]);
  if (key === 'down') return select(entries[at + 1]);
  if (key === 'activate') return isFolder ? { toggle: row.path } : { show: row.path };
  if (key === 'left') return row.open ? { toggle: row.path } : select(entries.slice(0, at).findLast(({ depth }) => depth < row.depth));
  if (isFolder === false) return undefined;
  if (row.open === false) return { toggle: row.path };
  const next = entries[at + 1];
  return next !== undefined && next.depth > row.depth ? select(next) : undefined;
}
