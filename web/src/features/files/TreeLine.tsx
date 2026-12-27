import { cn } from 'cn';
import { ChevronRightIcon, FileIcon, FolderIcon, FolderOpenIcon } from 'lucide-react';
import { useEffect, useRef } from 'react';
import { ContextMenu, ContextMenuContent, ContextMenuItem, ContextMenuTrigger } from '@/components/ui/context-menu';
import * as copy from '../../core/copy/copy.generated.ts';
import type { FileExplorer } from '../../core/files/explorer.ts';
import type { TreeRow } from '../../core/files/tree.ts';

const locale = navigator.language;
const changes: Record<string, { words: string; color: string }> = {
  A: { words: copy.explorerRowAdded(locale), color: 'text-green-600 dark:text-green-400' }, D: { words: copy.explorerRowDeleted(locale), color: 'text-destructive' },
  '?': { words: copy.explorerRowUntracked(locale), color: 'text-green-600 dark:text-green-400' },
};
const modified = { words: copy.explorerRowModified(locale), color: 'text-amber-600 dark:text-amber-400' };

/** A file or folder of the tree. The keyboard is the tree's. */
export function TreeLine({ id, row, isSelected, explorer, mention }: { id: string; row: TreeRow; isSelected: boolean; explorer: FileExplorer; mention?(name: string): void }) {
  const line = useRef<HTMLLIElement>(null);
  useEffect(() => void (isSelected && line.current?.scrollIntoView({ block: 'nearest' })), [isSelected]);
  if (row.row !== 'entry') return <li role="none" className="px-2 py-1 text-xs text-muted-foreground">{row.row === 'loading' ? copy.explorerRowReading(locale) : 'There are more'}</li>;
  const { path, name, depth, within, change, holdsChanges } = row;
  const isFolder = row.kind === 'folder';
  const [Icon, mark] = [isFolder ? (row.open ? FolderOpenIcon : FolderIcon) : FileIcon, change === undefined ? undefined : (changes[change] ?? modified)];
  return (
    <ContextMenu>
      <ContextMenuTrigger
        render={
          <li
            ref={line}
            id={id}
            role="treeitem"
            aria-level={depth + 1}
            aria-selected={isSelected}
            aria-expanded={isFolder ? row.open : undefined}
            style={{ paddingLeft: `${depth * 0.875 + 0.25}rem` }}
            className={cn('flex h-7 cursor-default items-center gap-1.5 rounded-md pr-2 [content-visibility:auto] hover:bg-muted/60', isSelected && 'bg-muted')}
            onClick={() => void (isFolder ? explorer.toggle(path) : explorer.show(path))}
          />
        }
      >
        <ChevronRightIcon className={cn('size-3 shrink-0 text-muted-foreground', isFolder ? row.open && 'rotate-90' : 'invisible')} />
        <Icon className="size-4 shrink-0 text-muted-foreground" />
        <span className={cn('truncate', mark?.color)}>{name}</span>
        {within && <span className="truncate text-xs text-muted-foreground">{within}</span>}
        {mark && <span className={cn('ml-auto text-xs', mark.color)} title={mark.words} aria-label={mark.words}>{change}</span>}
        {holdsChanges && <span role="img" aria-label={copy.explorerRowHoldsChanges(locale)} className="ml-auto size-1.5 shrink-0 rounded-full bg-amber-500" />}
      </ContextMenuTrigger>
      <ContextMenuContent>
        {mention && <ContextMenuItem onClick={() => mention(path)}>{copy.explorerMenuAttach(locale)}</ContextMenuItem>}
        <ContextMenuItem onClick={() => void navigator.clipboard.writeText(path)}>{copy.explorerMenuCopyPath(locale)}</ContextMenuItem>
      </ContextMenuContent>
    </ContextMenu>
  );
}
