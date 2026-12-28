import { cn } from 'cn';
import { FileMark } from '@/components/FileMark';
import { ChevronRightIcon } from '@/components/icons';
import { useEffect, useRef } from 'react';
import { ContextMenu, ContextMenuContent, ContextMenuItem, ContextMenuSeparator, ContextMenuTrigger } from '@/components/ui/context-menu';
import * as copy from '../../../../src/client/copy/copy.generated.ts';
import type { FileExplorer } from '../../core/files/explorer.ts';
import type { TreeRow } from '../../core/files/tree.ts';
import { copyPath } from './copy-path.ts';
import type { FileWays } from './file-props.ts';
import { ChangeMark, changeColor } from './ChangeMark.tsx';

const locale = navigator.language;
/** A file or folder of the tree. The keyboard is the tree's. */
export function TreeLine({ id, row, isSelected, explorer, mention, openHere, isFlat, count }: { id: string; row: TreeRow; isSelected: boolean; explorer: FileExplorer; /** The files that changed or were found, not the tree. */ isFlat: boolean; /** The rows that are listed, where there are more. */ count: number } & FileWays) {
  const line = useRef<HTMLLIElement>(null);
  useEffect(() => void (isSelected && line.current?.scrollIntoView({ block: 'nearest' })), [isSelected]);
  if (row.row !== 'entry') return <li role="none" className="px-2 py-1 text-xs text-muted-foreground">{row.row === 'loading' ? copy.explorerRowReading(locale) : isFlat ? copy.explorerChangesCut(locale, { count }) : copy.explorerCut(locale, { count: explorer.state().folders[row.path]?.entries.length ?? count })}</li>;
  const { path, name, depth, within, change, holdsChanges } = row;
  const isFolder = row.kind === 'folder';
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
        <FileMark path={path} folder={isFolder} className="text-muted-foreground" />
        <span className={cn('truncate', changeColor(change))}>{name}</span>
        {within && <span className="truncate text-xs text-muted-foreground">{within}</span>}
        {change && <ChangeMark change={change} />}
        {holdsChanges && <span role="img" aria-label={copy.explorerRowHoldsChanges(locale)} className="ml-auto size-1.5 shrink-0 rounded-full bg-amber-500" />}
      </ContextMenuTrigger>
      <ContextMenuContent>
        {mention && isFolder === false && <ContextMenuItem onClick={() => mention(path)}>{copy.explorerMenuAttach(locale)}</ContextMenuItem>}
        <ContextMenuItem onClick={() => void copyPath(path)}>{copy.explorerMenuCopyPath(locale)}</ContextMenuItem>
        {openHere && <ContextMenuSeparator />}
        {openHere && <ContextMenuItem onClick={() => openHere('show', path)}>{copy.chatShowInFinder(locale)}</ContextMenuItem>}
        {openHere && isFolder === false && change !== 'D' && <ContextMenuItem onClick={() => openHere('open', path)}>{copy.explorerOpenWithSystem(locale)}</ContextMenuItem>}
      </ContextMenuContent>
    </ContextMenu>
  );
}
