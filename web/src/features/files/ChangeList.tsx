import { cn } from 'cn';
import * as copy from '../../core/copy/copy.generated.ts';
import type { ExplorerState } from '../../core/files/explorer.ts';
import { nameOf } from '../../core/files/tree.ts';

const locale = navigator.language;
const colors = { '+': 'bg-green-500/15', '-': 'bg-red-500/15', '@': 'text-muted-foreground', ' ': '' };

/** What changed in a file since the session began. */
export function ChangeList({ diff, path }: { diff: ExplorerState['diff']; path: string }) {
  if (diff === undefined || diff.rows.length === 0) return <p className="p-3 text-muted-foreground">{diff === undefined ? copy.explorerDiffLoadingTitle(locale) : (diff.note ?? copy.explorerDiffNoChangesLine(locale, { name: nameOf(path) }))}</p>;
  return (
    <div className="min-h-0 flex-1 overflow-auto py-1 font-mono text-(length:--code-size) leading-(--code-line)" tabIndex={0}>
      {diff.rows.map(({ sign, text }, at) => <div key={at} className={cn('w-max min-w-full px-3 whitespace-pre [content-visibility:auto]', colors[sign])}><span className="inline-block w-4 select-none">{sign === '@' ? '' : sign}</span>{text}</div>)}
      {diff.truncated && <p className="px-3 py-2 font-sans text-muted-foreground">{copy.explorerDiffCut(locale)}</p>}
    </div>
  );
}
