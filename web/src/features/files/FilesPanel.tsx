import { useMemo, useState, useSyncExternalStore } from 'react';
import { explorerRows, shownPlace, shownTab, type ExplorerState, type FileExplorer } from '../../core/files/explorer.ts';
import { clicked, lineReference, matchesIn, type Lines } from '../../core/files/lines.ts';
import { fileSearch } from '../../core/files/search.ts';
import { flatRows, type TreeKey, type TreeRow } from '../../core/files/tree.ts';
import { useResource } from '../useResource.ts';

// With no design yet: the tree of a session's folder, what changed in it, and a file.

const keys: Record<string, TreeKey> = { ArrowUp: 'up', ArrowDown: 'down', ArrowLeft: 'left', ArrowRight: 'right', Home: 'home', End: 'end', Enter: 'activate', ' ': 'activate' };

export function FilesPanel({ explorer, mention }: { explorer: FileExplorer; /** Puts a name in the message. */ mention(name: string): void }) {
  const search = useMemo(() => fileSearch(explorer.files), [explorer]);
  const state = useResource(explorer);
  const found = useSyncExternalStore(search.subscribe, search.state);
  const rows = found.words.trim() === '' ? explorerRows(state) : flatRows(found.paths, found.cut, state.changes?.files);
  const press = (event: React.KeyboardEvent) => {
    const key = keys[event.key];
    if (key === undefined) return;
    event.preventDefault();
    void explorer.press(key);
  };
  return (
    <aside>
      <h2>Files {state.root?.name} {state.root?.branch}</h2>
      {[state.problem?.message, found.problem?.message].map((words) => words && <p role="alert" key={words}>{words}</p>)}
      <button onClick={() => void explorer.back()}>Back</button> <button onClick={() => void explorer.forward()}>Forward</button>
      <input type="search" aria-label="Find a file" value={found.words} onChange={({ target }) => search.type(target.value)} />
      {state.root?.tracked && <label><input type="checkbox" checked={state.changedOnly} onChange={({ target }) => explorer.setChangedOnly(target.checked)} />Only what changed ({state.changes?.total ?? 0})</label>}
      <label><input type="checkbox" checked={state.showGenerated} onChange={({ target }) => void explorer.setShowGenerated(target.checked)} />Generated files too</label>
      <ul role="tree" aria-label="Files" tabIndex={0} onKeyDown={press}>
        {rows.map((row) => <Row key={`${row.row} ${row.path}`} row={row} selected={row.path === state.selected} explorer={explorer} />)}
      </ul>
      {shownPlace(state) && <Shown key={shownPlace(state)!.path} state={state} explorer={explorer} mention={mention} />}
    </aside>
  );
}

function Row({ row, selected, explorer }: { row: TreeRow; selected: boolean; explorer: FileExplorer }) {
  if (row.row !== 'entry') return <li role="none">{row.row === 'loading' ? 'Loading…' : 'There are more'}</li>;
  const isFolder = row.kind === 'folder';
  return (
    <li role="treeitem" aria-level={row.depth + 1} aria-selected={selected} aria-expanded={isFolder ? row.open : undefined}>
      <button tabIndex={-1} style={{ marginLeft: `${row.depth}em` }} onClick={() => void (isFolder ? explorer.toggle(row.path) : explorer.show(row.path))}>
        {row.name}{isFolder && '/'} {row.within} {row.change} {row.holdsChanges && '•'}
      </button>
    </li>
  );
}

function Shown({ state, explorer, mention }: { state: ExplorerState; explorer: FileExplorer; mention(name: string): void }) {
  const [lines, setLines] = useState<Lines>();
  const [words, setWords] = useState('');
  const { path, folder } = shownPlace(state)!;
  const { file, diff, fileProblem } = state;
  const text = file?.state === 'text' ? file.text : undefined;
  const tab = shownTab(state);
  return (
    <article>
      <h3>{path || '/'}</h3>
      {fileProblem && <p role="alert">{fileProblem.message}</p>}
      <button onClick={() => mention(lineReference(path, lines))}>Mention {lineReference(path, lines)}</button> <button onClick={explorer.close}>Close</button>
      {folder || <button onClick={() => void explorer.chooseTab(tab === 'file' ? 'changes' : 'file')}>{tab}</button>}
      {file?.state === 'secret' && <button onClick={() => void explorer.showSecret()}>Show it</button>}
      {file && text === undefined && <p>{file.state}</p>}
      {tab === 'changes' && <pre>{diff?.note ?? diff?.rows.map(({ sign, text: line }) => `${sign}${line}`).join('\n')}</pre>}
      {tab === 'file' && text !== undefined && (
        <>
          <input aria-label="Find in this file" value={words} onChange={({ target }) => setWords(target.value)} /> {words && matchesIn(text, words).length}
          <ol>{text.split('\n').map((line, at) => <li key={at} style={{ whiteSpace: 'pre-wrap' }} onClick={(event) => setLines(clicked(at + 1, event.shiftKey, lines))}>{line}</li>)}</ol>
        </>
      )}
    </article>
  );
}
