import { useId, useMemo, useSyncExternalStore } from 'react';
import { explorerRows, shownPlace, type FileExplorer } from '../../core/files/explorer.ts';
import { fileSearch } from '../../core/files/search.ts';
import { flatRows, type TreeKey, type TreeRow } from '../../core/files/tree.ts';
import { useResource } from '../useResource.ts';
import { ShownFile } from './ShownFile.tsx';

// With no design yet: the tree of a session's folder, what changed in it, and a file.

const keys: Record<string, TreeKey> = { ArrowUp: 'up', ArrowDown: 'down', ArrowLeft: 'left', ArrowRight: 'right', Home: 'home', End: 'end', Enter: 'activate', ' ': 'activate' };

export function FilesPanel({ explorer, mention }: { explorer: FileExplorer; /** Puts a name in the message. */ mention(name: string): void }) {
  const search = useMemo(() => fileSearch(explorer.files), [explorer]);
  const state = useResource(explorer);
  const found = useSyncExternalStore(search.subscribe, search.state);
  const rows = found.words.trim() === '' ? explorerRows(state) : flatRows(found.paths, found.cut, state.changes?.files);
  const tree = useId();
  const shown = shownPlace(state);
  const at = rows.findIndex((row) => row.row === 'entry' && row.path === state.selected);
  const press = (event: React.KeyboardEvent) => {
    const key = keys[event.key];
    if (key === undefined || event.metaKey || event.ctrlKey || event.altKey) return;
    event.preventDefault();
    void explorer.press(key, rows);
  };
  return (
    <aside>
      <h2>Files {state.root?.name} {state.root?.branch}</h2>
      {[state.problem?.message, found.problem?.message].map((words) => words && <p role="alert" key={words}>{words}</p>)}
      <button onClick={() => void explorer.back()}>Back</button> <button onClick={() => void explorer.forward()}>Forward</button>
      <input type="search" aria-label="Find a file" value={found.words} onChange={({ target }) => search.type(target.value)} />
      {state.root?.tracked && <label><input type="checkbox" checked={state.changedOnly} onChange={({ target }) => explorer.setChangedOnly(target.checked)} />Only what changed ({state.changes?.total ?? 0})</label>}
      <label><input type="checkbox" checked={state.showGenerated} onChange={({ target }) => void explorer.setShowGenerated(target.checked)} />Generated files too</label>
      <ul role="tree" aria-label="Files" tabIndex={0} aria-activedescendant={at < 0 ? undefined : `${tree}${at}`} onKeyDown={press}>
        {rows.map((row, index) => <Row key={`${row.row} ${row.path}`} id={`${tree}${index}`} row={row} selected={index === at} explorer={explorer} />)}
      </ul>
      {shown && <ShownFile key={`${shown.path}:${shown.line ?? ''}`} state={state} explorer={explorer} mention={mention} />}
    </aside>
  );
}

function Row({ id, row, selected, explorer }: { id: string; row: TreeRow; selected: boolean; explorer: FileExplorer }) {
  if (row.row !== 'entry') return <li role="none">{row.row === 'loading' ? 'Loading…' : 'There are more'}</li>;
  const isFolder = row.kind === 'folder';
  return (
    <li id={id} role="treeitem" aria-level={row.depth + 1} aria-selected={selected} aria-expanded={isFolder ? row.open : undefined}>
      <button tabIndex={-1} style={{ marginLeft: `${row.depth}em` }} onClick={() => void (isFolder ? explorer.toggle(row.path) : explorer.show(row.path))}>
        {row.name}{isFolder && '/'} {row.within} {row.change} {row.holdsChanges && '•'}
      </button>
    </li>
  );
}
