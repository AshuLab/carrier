import { EmptyState } from '@/components/EmptyState';
import { ArrowLeftIcon, ArrowRightIcon, EllipsisIcon, FolderIcon, MaximizeIcon, MinimizeIcon, XIcon } from '@/components/icons';
import { useId, useMemo, useSyncExternalStore, type KeyboardEvent, type ReactNode } from 'react';
import { Problem } from '@/components/Notice';
import { Button } from '@/components/ui/button';
import { DropdownMenu, DropdownMenuCheckboxItem, DropdownMenuContent, DropdownMenuTrigger } from '@/components/ui/dropdown-menu';
import { SearchField } from '@/components/SearchField';
import { ResizableHandle, ResizablePanel, ResizablePanelGroup } from '@/components/ui/resizable';
import { Toggle } from '@/components/ui/toggle';
import * as copy from '../../../../src/client/copy/copy.generated.ts';
import { explorerRows, shownPlace, type FileExplorer } from '../../core/files/explorer.ts';
import { fileSearch } from '../../core/files/search.ts';
import { flatRows, type TreeKey } from '../../core/files/tree.ts';
import type { PreferencesStore } from '../../../../src/client/preferences/preferences.ts';
import { useResource } from '../useResource.ts';
import type { FileWays } from './file-props.ts';
import { ShownFile } from './ShownFile.tsx';
import { TreeLine } from './TreeLine.tsx';

const locale = navigator.language;
const keys: Record<string, TreeKey> = { ArrowUp: 'up', ArrowDown: 'down', ArrowLeft: 'left', ArrowRight: 'right', Home: 'home', End: 'end', Enter: 'activate', ' ': 'activate' };
const Small = ({ words, off, onClick, children }: { words: string; off?: boolean; onClick(): void; children: ReactNode }) => <Button variant="ghost" size="icon-xs" aria-label={words} title={words} disabled={off} onClick={onClick}>{children}</Button>;

/** The tree of a session's folder, what changed in it, and under it the file that is looked at. `mention` puts a name in the message. */
export function FilesPanel({ explorer, preferences, isFull, setFull, ...ways }: { explorer: FileExplorer; preferences: PreferencesStore; /** It has the whole page. */ isFull: boolean; setFull(isFull: boolean): void } & FileWays) {
  const search = useMemo(() => fileSearch(explorer.files), [explorer]);
  const state = useResource(explorer);
  const found = useSyncExternalStore(search.subscribe, search.state);
  const isSearching = found.words.trim() !== '';
  const rows = isSearching ? flatRows(found.paths, found.cut, state.changes?.files) : explorerRows(state);
  const tree = useId();
  const { root, changes, visits, selected, changedOnly, showGenerated } = state;
  const shown = shownPlace(state);
  const at = rows.findIndex((row) => row.row === 'entry' && row.path === selected);
  const press = (event: KeyboardEvent) => {
    const key = keys[event.key];
    if (key === undefined || event.metaKey || event.ctrlKey || event.altKey) return;
    event.preventDefault();
    void explorer.press(key, rows);
  };
  const isHidden = changedOnly === false && (state.folders['']?.hidden ?? 0) > 0;
  const nothing = found.searching ? <EmptyState isLoading title={copy.explorerSearchLoadingTitle(locale)} />
    : isSearching ? <EmptyState title={copy.explorerFindNone(locale)}><Button size="sm" variant="outline" onClick={() => search.type('')}>{copy.explorerFilterClear(locale)}</Button></EmptyState>
    : root === undefined ? <EmptyState isLoading title={copy.explorerLoadingTitle(locale)} line={copy.explorerLoadingLine(locale)} />
    : changedOnly ? (changes === undefined ? <EmptyState isLoading title={copy.explorerChangesLoadingTitle(locale)} line={copy.explorerChangesLoadingLine(locale)} /> : <EmptyState title={copy.explorerNoChangesTitle(locale)} line={copy.explorerNoChangesLine(locale)}><Button size="sm" variant="outline" onClick={() => explorer.setChangedOnly(false)}>{copy.explorerAllFiles(locale)}</Button></EmptyState>)
    : isHidden ? <EmptyState icon={<FolderIcon />} title={copy.explorerEmptyTitle(locale)} line={copy.explorerAllGenerated(locale)}><Button size="sm" variant="outline" onClick={() => void explorer.setShowGenerated(true)}>{copy.explorerShowGenerated(locale)}</Button></EmptyState>
    : <EmptyState icon={<FolderIcon />} title={copy.explorerEmptyTitle(locale)} line={copy.explorerEmptyLine(locale)} />;
  return (
    <aside aria-label={copy.explorerTree(locale)} className="flex min-h-0 flex-1 flex-col text-sm">
      <div className="window-bar flex h-(--bar,2.75rem) shrink-0 items-center gap-1 px-3 pt-(--bar-top,0px)">
        <h2 className="min-w-0 flex-1 truncate font-medium">{root?.name} <span className="font-normal text-muted-foreground">{root?.branch}</span></h2>
        <Small words={copy.explorerGoBack(locale)} off={visits.at <= 0} onClick={() => void explorer.back()}><ArrowLeftIcon /></Small>
        <Small words={copy.explorerGoForward(locale)} off={visits.at >= visits.places.length - 1} onClick={() => void explorer.forward()}><ArrowRightIcon /></Small>
        <DropdownMenu>
          <DropdownMenuTrigger render={<Button variant="ghost" size="icon-xs" aria-label={copy.explorerMore(locale)} title={copy.explorerMore(locale)} />}><EllipsisIcon /></DropdownMenuTrigger>
          <DropdownMenuContent align="end" className="w-48"><DropdownMenuCheckboxItem checked={showGenerated} onCheckedChange={(on) => void explorer.setShowGenerated(on)}>{copy.explorerShowGenerated(locale)}</DropdownMenuCheckboxItem></DropdownMenuContent>
        </DropdownMenu>
        <Small words={isFull ? copy.explorerUnfill(locale) : copy.explorerFill(locale)} onClick={() => setFull(!isFull)}>{isFull ? <MinimizeIcon /> : <MaximizeIcon />}</Small>
        <Small words={copy.explorerClose(locale)} onClick={() => explorer.setOpen(false)}><XIcon /></Small>
      </div>
      <div className="flex shrink-0 items-center gap-2 px-3 pb-2">
        <SearchField isSmall className="min-w-0 flex-1 shrink" label={copy.explorerFilterPrompt(locale)} query={found.words} setQuery={search.type} />
        {root?.tracked === false && <span className="shrink-0 text-xs text-muted-foreground">{copy.explorerNotTracked(locale)}</span>}
        {root?.tracked && <Toggle variant="outline" size="sm" pressed={changedOnly} onPressedChange={explorer.setChangedOnly}>{copy.explorerChangedCount(locale, { count: changes?.total ?? 0 })}</Toggle>}
      </div>
      {[state.problem?.message, found.problem?.message].map((words) => words && <Problem key={words} className="mx-3 mb-2 w-auto">{words}</Problem>)}
      <div className="min-h-0 flex-1">
        <ResizablePanelGroup key={String(isFull)} orientation={isFull ? 'horizontal' : 'vertical'}>
          <ResizablePanel id="tree" minSize={96} className="flex flex-col">
            <ul role="tree" aria-label={copy.explorerTree(locale)} tabIndex={0} aria-activedescendant={at < 0 ? undefined : `${tree}${at}`} className="max-h-full overflow-y-auto px-2 pb-2 outline-none focus-visible:inset-ring-2 focus-visible:inset-ring-ring/50" onKeyDown={press}>
              {rows.map((row, index) => <TreeLine key={`${row.row} ${row.path}`} id={`${tree}${index}`} row={row} isSelected={index === at} explorer={explorer} isFlat={isSearching || changedOnly} count={rows.length - 1} {...ways} />)}
            </ul>
            {rows.length === 0 && state.problem === undefined && nothing}
          </ResizablePanel>
          {shown && <ResizableHandle aria-label={copy.explorerTreeResize(locale)} />}
          {shown && <ResizablePanel id="file" minSize={120} defaultSize="65" className="flex min-w-0 flex-col"><ShownFile key={`${shown.path}:${shown.line ?? ''}`} state={state} explorer={explorer} preferences={preferences} {...ways} /></ResizablePanel>}
        </ResizablePanelGroup>
      </div>
    </aside>
  );
}
