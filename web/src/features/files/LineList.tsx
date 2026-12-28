import { cn } from 'cn';
import { useEffect, useId } from 'react';
import * as copy from '../../../../src/client/copy/copy.generated.ts';
import { clicked, moved, type Lines, type Match } from '../../core/files/lines.ts';

type Props = { rows: string[]; lines?: Lines; pick(lines: Lines | undefined): void; /** Where the words that are looked for are. */ match?: Match; cut: boolean };

/** The lines of a file, picked with a click or the arrows; with ⇧, from where the pick began. */
export function LineList({ rows, lines, pick, match, cut }: Props) {
  const list = useId();
  const looked = match?.line ?? lines?.head;
  useEffect(() => void (looked !== undefined && document.getElementById(`${list}${looked}`)?.scrollIntoView({ block: 'nearest' })), [list, looked]);
  const isPicked = (line: number) => lines !== undefined && line >= Math.min(lines.anchor, lines.head) && line <= Math.max(lines.anchor, lines.head);
  return (
    <ol
      role="listbox"
      aria-label={copy.explorerTabFile(navigator.language)}
      aria-multiselectable
      tabIndex={0}
      aria-activedescendant={lines && `${list}${lines.head}`}
      className="min-h-0 flex-1 overflow-auto py-1 font-mono text-(length:--code-size) leading-(--code-line) outline-none focus-visible:inset-ring-2 focus-visible:inset-ring-ring/50"
      onKeyDown={(event) => {
        if (event.key !== 'ArrowUp' && event.key !== 'ArrowDown') return;
        event.preventDefault();
        pick(moved(event.key === 'ArrowUp' ? -1 : 1, event.shiftKey, lines, rows.length));
      }}
    >
      {rows.map((text, index) => {
        const line = index + 1;
        const found = match?.line === line ? match : undefined;
        return (
          <li key={line} id={`${list}${line}`} role="option" aria-selected={isPicked(line)} className={cn('flex w-max min-w-full [content-visibility:auto]', isPicked(line) && 'bg-accent')} onClick={({ shiftKey }) => pick(clicked(line, shiftKey, lines))}>
            <span className="w-12 shrink-0 pr-3 text-right text-muted-foreground select-none">{line}</span>
            <span className="pr-3 whitespace-pre">{found ? <>{text.slice(0, found.start)}<mark>{text.slice(found.start, found.start + found.length)}</mark>{text.slice(found.start + found.length)}</> : text || ' '}</span>
          </li>
        );
      })}
      {cut && <li role="none" className="px-3 py-2 font-sans text-muted-foreground">{copy.explorerFileCut(navigator.language)}</li>}
    </ol>
  );
}
