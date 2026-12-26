import { useMemo, useSyncExternalStore } from 'react';
import type { FileExplorer } from '../../core/files/explorer.ts';
import { fileSearch } from '../../core/files/search.ts';
import { PaletteBox } from './PaletteBox.tsx';

/** Finds a file of the open session by its name, and shows it. */
export function QuickOpen({ files, close }: { files: FileExplorer; close(): void }) {
  const search = useMemo(() => fileSearch(files.files), [files]);
  const { words, paths, searching, problem } = useSyncExternalStore(search.subscribe, search.state);
  const pick = (path: string) => {
    close();
    void files.reveal(path);
  };
  const items = paths.map((path) => ({ id: path, words: path, pick: () => pick(path) }));
  const note = searching ? 'Searching…' : words.trim() === '' ? 'Type the name of a file' : undefined;
  return <PaletteBox label="Open a file" typed={words} type={search.type} close={close} items={items} note={note} problem={problem?.message} />;
}
