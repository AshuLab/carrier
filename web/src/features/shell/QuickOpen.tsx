import { FileMark } from '@/components/FileMark';
import { SearchIcon } from '@/components/icons';
import { useMemo, useSyncExternalStore } from 'react';
import { EmptyState } from '@/components/EmptyState';
import * as copy from '../../../../src/client/copy/copy.generated.ts';
import type { FileExplorer } from '../../core/files/explorer.ts';
import { fileSearch } from '../../core/files/search.ts';
import { nameOf } from '../../core/files/tree.ts';
import { ChangeMark } from '../files/ChangeMark.tsx';
import { PaletteBox } from './PaletteBox.tsx';

const locale = navigator.language;

/** Finds a file of the open session by its name, and shows it. */
export function QuickOpen({ files, close }: { files: FileExplorer; close(): void }) {
  const search = useMemo(() => fileSearch(files.files), [files]);
  const { words, paths, cut, searching, problem } = useSyncExternalStore(search.subscribe, search.state);
  const { changes } = useSyncExternalStore(files.subscribe, files.state);
  const changeOf = (path: string) => changes?.files.find((one) => one.path === path)?.status;
  const query = words.trim();
  const pick = (path: string) => {
    if (searching) return; // these are the files of the words before
    close();
    void files.reveal(path);
  };
  const rows = paths.map((path) => {
    const change = changeOf(path);
    return { id: path, icon: <FileMark path={path} />, title: nameOf(path), aside: path.slice(0, -nameOf(path).length - 1), kind: change && <ChangeMark change={change} />, pick: () => pick(path) };
  });
  const empty = query === '' ? <EmptyState icon={<SearchIcon />} title={copy.quickOpenHintTitle(locale)} line={copy.quickOpenHintLine(locale)} />
    : problem ? <EmptyState icon={<SearchIcon />} title={copy.explorerSearchFailedTitle(locale)} line={problem.message} />
    : searching ? <EmptyState isLoading title={copy.explorerSearchLoadingTitle(locale)} line={copy.explorerSearchLoadingLine(locale)} />
    : <EmptyState icon={<SearchIcon />} title={copy.quickOpenNoMatchTitle(locale)} line={copy.quickOpenNoMatchLine(locale, { query })} />;
  return (
    <PaletteBox label={copy.shortcutQuickOpen(locale)} field={copy.quickOpenField(locale)} typed={words} type={search.type} close={close} rows={rows} footer={() => (cut ? copy.explorerSearchCut(locale, { count: paths.length }) : copy.quickOpenFooter(locale))}>
      {(rows.length === 0 || problem) && empty}
    </PaletteBox>
  );
}
