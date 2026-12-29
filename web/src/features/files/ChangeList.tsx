import { cn } from 'cn';
import { useContext } from 'react';
import { EmptyState } from '@/components/EmptyState';
import { FileMark } from '@/components/FileMark';
import { CodeReading } from '@/components/CodeText';
import { PieceLook } from '@/components/look';
import { Button } from '@/components/ui/button';
import * as copy from '../../../../src/client/copy/copy.generated.ts';
import { diffPairs, type DiffLine } from '../../core/files/diff-pairs.ts';
import type { ExplorerState } from '../../core/files/explorer.ts';
import { nameOf } from '../../core/files/tree.ts';

const locale = navigator.language;
const colors = { '+': 'bg-green-500/15', '-': 'bg-red-500/15', '@': 'text-muted-foreground', ' ': '' };
const wrapped = 'whitespace-pre-wrap wrap-anywhere';
const names = { '+': copy.explorerRowAdded(locale), '-': copy.explorerRowDeleted(locale) };

/** What changed in a file since the session began, in one column or side by side, where a half is narrow and its lines always wrap. */
export function ChangeList({ diff, path, showSecret }: { diff: ExplorerState['diff']; path: string; /** Asks for changes held back because they can have a secret. */ showSecret?(): void }) {
  const { diffs } = useContext(PieceLook);
  const { wrap } = useContext(CodeReading);
  if (diff === undefined) return <EmptyState isLoading title={copy.explorerDiffLoadingTitle(locale)} line={copy.explorerDiffLoadingLine(locale)} />;
  if (diff.rows.length === 0) {
    const name = nameOf(path);
    const [title, line] = {
      binary: [copy.explorerDiffBinaryTitle(locale), copy.explorerDiffBinaryLine(locale)],
      'too-big': [copy.explorerDiffTooBigTitle(locale), copy.explorerDiffTooBigLine(locale)],
      secret: [copy.explorerDiffSecretTitle(locale), copy.explorerDiffSecretLine(locale, { name })],
      'no-changes': [copy.explorerDiffNoChangesTitle(locale), copy.explorerDiffNoChangesLine(locale, { name })],
    }[diff.note ?? 'no-changes'];
    return <EmptyState icon={<FileMark path={path} />} title={title} line={line}>{diff.note === 'secret' && showSecret && <Button size="sm" variant="outline" onClick={showSecret}>{copy.explorerSecretShow(locale)}</Button>}</EmptyState>;
  }
  return (
    <div className="min-h-0 flex-1 overflow-auto py-1 font-mono text-(length:--code-size) leading-(--code-line)" tabIndex={0}>
      {diffs === 'unified' ? diff.rows.map((row, at) => <Line key={at} row={row} className={cn('[content-visibility:auto]', wrap ? wrapped : 'w-max min-w-full')} />) : (
        <div className="grid grid-cols-2">
          {diffPairs(diff.rows).map(({ left, right }, at) => (left?.sign === '@' ? <Line key={at} row={left} className="col-span-2" /> : (
            <div key={at} className="col-span-2 grid grid-cols-subgrid"><Line row={left} className={wrapped} /><Line row={right} className={cn(wrapped, 'border-l')} /></div>
          )))}
        </div>
      )}
      {diff.truncated && <p className="px-3 py-2 font-sans text-muted-foreground">{copy.explorerDiffCut(locale)}</p>}
    </div>
  );
}

/** With no line, the empty side of one that has no match. */
function Line({ row, className }: { row?: DiffLine; className?: string }) {
  if (row === undefined) return <div className={cn('bg-muted/40', className)} />;
  const { sign, text } = row;
  return (
    <div className={cn('px-3 whitespace-pre', colors[sign], className)}>
      <span aria-hidden className="inline-block w-4 select-none">{sign === '@' ? '' : sign}</span>
      {(sign === '+' || sign === '-') && <span className="sr-only select-none">{names[sign]} </span>}{text}
    </div>
  );
}
