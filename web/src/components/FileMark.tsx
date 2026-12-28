import { cn } from 'cn';
import { useContext, useSyncExternalStore } from 'react';
import { store } from '../../../src/client/base/store.ts';
import { fileIconName, type FileIconTable } from '../core/files/file-icon.ts';
import { FileIcon, FolderIcon } from './icons.tsx';
import { PieceLook } from './look.ts';

// a set is about a megabyte, so only the chosen one is read
const readers = {
  material: () => import('./file-icons/material.ts'),
  catppuccin: () => import('./file-icons/catppuccin.ts'),
  symbols: () => import('./file-icons/symbols.ts'),
  charmed: () => import('./file-icons/charmed.ts'),
};
type SetName = keyof typeof readers;
type IconSet = { table: FileIconTable; /** By the name of the icon. */ drawings: Map<string, string> };
const sets = store<Partial<Record<SetName, IconSet>>>({});
const asked = new Set<SetName>();

function read(name: SetName) {
  if (asked.has(name)) return;
  asked.add(name);
  readers[name]().then(
    ({ table, drawings }) => sets.set({ [name]: { table, drawings: new Map(Object.entries(drawings).map(([path, svg]) => [path.slice(path.lastIndexOf('/') + 1, -'.svg'.length), `data:image/svg+xml,${encodeURIComponent(svg)}`])) } }),
    (error: unknown) => {
      asked.delete(name);
      console.error('The file icons could not be read', error);
    },
  );
}

/** The icon of a file or a folder by its name, in the set the person chose. Of one the set does not know, a plain one. */
export function FileMark({ path, folder = false, className }: { path: string; folder?: boolean; className?: string }) {
  const { files: name } = useContext(PieceLook);
  const set = useSyncExternalStore(sets.subscribe, sets.state)[name];
  if (set === undefined) read(name);
  const icon = set && fileIconName(folder ? `${path.replace(/\/$/, '')}/` : path, set.table);
  const drawing = icon === undefined ? undefined : set?.drawings.get(icon);
  const look = cn('size-4 shrink-0', className);
  if (drawing !== undefined) return <img src={drawing} alt="" draggable={false} className={look} />;
  return folder ? <FolderIcon className={look} /> : <FileIcon className={look} />;
}
