import { useId, useState } from 'react';
import { shownPlace, shownTab, type ExplorerState, type FileExplorer } from '../../core/files/explorer.ts';
import { clicked, fitted, lineReference, matchesIn, moved, type Lines } from '../../core/files/lines.ts';

type Props = { state: ExplorerState; explorer: FileExplorer; mention(name: string): void };

/** With no design yet: the file or folder that is shown, or what changed in it. */
export function ShownFile({ state, explorer, mention }: Props) {
  const { path, folder, line } = shownPlace(state)!;
  const [picked, setLines] = useState<Lines | undefined>(line === undefined ? undefined : { anchor: line, head: line });
  const [words, setWords] = useState('');
  const { file, diff, fileProblem, fileChanged } = state;
  const text = file?.state === 'text' ? file.text : undefined;
  const rows = text?.split('\n') ?? [];
  const lines = text === undefined ? picked : fitted(picked, rows.length); // it can be shorter now
  const tab = shownTab(state);
  const name = lineReference(path, lines);
  return (
    <article>
      <h3>{path || '/'}</h3>
      {fileProblem && <p role="alert">{fileProblem.message}</p>}
      {fileChanged && (
        <p role="status">
          This file changed <button onClick={() => void explorer.chooseTab('changes')}>View changes</button> <button onClick={explorer.dismissChange}>Dismiss</button>
        </p>
      )}
      <button onClick={() => mention(name)}>Mention {name}</button> <button onClick={explorer.close}>Close</button>
      {folder || <button onClick={() => void explorer.chooseTab(tab === 'file' ? 'changes' : 'file')}>{tab}</button>}
      {file?.state === 'secret' && <button onClick={() => void explorer.showSecret()}>Show it</button>}
      {file && text === undefined && <p>{file.state}</p>}
      {tab === 'changes' && <pre>{diff?.note ?? diff?.rows.map(({ sign, text: changed }) => `${sign}${changed}`).join('\n')}</pre>}
      {tab === 'file' && text !== undefined && (
        <>
          <input aria-label="Find in this file" value={words} onChange={({ target }) => setWords(target.value)} /> {words && matchesIn(text, words).length}
          <LineList rows={rows} lines={lines} pick={setLines} />
        </>
      )}
    </article>
  );
}

/** The lines of a file, picked with a click or the arrows; with ⇧, from where the pick began. */
function LineList({ rows, lines, pick }: { rows: string[]; lines?: Lines; pick(lines: Lines | undefined): void }) {
  const list = useId();
  const isPicked = (line: number) => lines !== undefined && line >= Math.min(lines.anchor, lines.head) && line <= Math.max(lines.anchor, lines.head);
  return (
    <ol
      role="listbox"
      aria-label="Lines"
      aria-multiselectable
      tabIndex={0}
      aria-activedescendant={lines && `${list}${lines.head}`}
      onKeyDown={(event) => {
        if (event.key !== 'ArrowUp' && event.key !== 'ArrowDown') return;
        event.preventDefault();
        pick(moved(event.key === 'ArrowUp' ? -1 : 1, event.shiftKey, lines, rows.length));
      }}
    >
      {rows.map((text, at) => (
        <li
          key={at}
          id={`${list}${at + 1}`}
          role="option"
          aria-selected={isPicked(at + 1)}
          style={{ whiteSpace: 'pre-wrap' }}
          onClick={(event) => pick(clicked(at + 1, event.shiftKey, lines))}
        >
          {text}
        </li>
      ))}
    </ol>
  );
}
