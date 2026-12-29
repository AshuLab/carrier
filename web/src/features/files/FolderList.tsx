import { EmptyState } from '@/components/EmptyState';
import { FileMark } from '@/components/FileMark';
import { FolderIcon } from '@/components/icons';
import { PickLine } from '@/components/PickLine';
import { Notice } from '@/components/Notice';
import { Button } from '@/components/ui/button';
import * as copy from '../../../../src/client/copy/copy.generated.ts';
import type { ExplorerState, FileExplorer } from '../../core/files/explorer.ts';
import { sizeWords } from './sizes.ts';
import { joined, nameOf, opens } from '../../core/files/tree.ts';

const locale = navigator.language;

/** What a folder has, in the place of a file. */
export function FolderList({ path, state: { folders, root }, explorer }: { path: string; state: ExplorerState; explorer: FileExplorer }) {
  const folder = folders[path];
  if (folder === undefined) return <EmptyState isLoading title={copy.explorerLoadingTitle(locale)} line={copy.explorerLoadingLine(locale)} />;
  if (folder.entries.length === 0) {
    if (folder.hidden > 0) return <Notice className="m-3 w-auto" action={<Button size="xs" variant="outline" onClick={() => void explorer.setShowGenerated(true)}>{copy.explorerShowGenerated(locale)}</Button>}>{copy.explorerAllGenerated(locale)}</Notice>;
    return <EmptyState icon={<FolderIcon />} title={copy.explorerEmptyTitle(locale)} line={copy.explorerFolderEmptyLine(locale, { name: path === '' ? (root?.name ?? '') : nameOf(path) })} />;
  }
  return (
    <div className="min-h-0 flex-1 overflow-y-auto p-2">
      {folder.entries.map((entry) => <div key={entry.name} className="flex"><PickLine icon={<FileMark path={entry.name} folder={opens(entry)} />} words={entry.name} detail={opens(entry) ? undefined : sizeWords(entry.size)} pick={() => void explorer.show(joined(path, entry.name), opens(entry))} /></div>)}
      {folder.truncated && <p className="p-2 text-center text-xs text-muted-foreground">{copy.explorerCut(locale, { count: folder.entries.length })}</p>}
    </div>
  );
}
