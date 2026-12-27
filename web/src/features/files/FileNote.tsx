import { Button } from '@/components/ui/button';
import { Empty, EmptyContent, EmptyDescription, EmptyHeader, EmptyTitle } from '@/components/ui/empty';
import * as copy from '../../core/copy/copy.generated.ts';
import type { ExplorerState } from '../../core/files/explorer.ts';
import { nameOf } from '../../core/files/tree.ts';

const locale = navigator.language;
const sizeWords = (bytes: number) => new Intl.NumberFormat(locale, { style: 'unit', unit: 'megabyte', maximumFractionDigits: 1 }).format(bytes / 1_000_000);

/** What stands for a file that is not text: its picture, or why it is not shown. */
export function FileNote({ file, path, showSecret }: { file: ExplorerState['file']; path: string; showSecret(): void }) {
  const name = nameOf(path);
  if (file === undefined || file.state === 'text') return null;
  if (file.state === 'image') return <div className="min-h-0 flex-1 overflow-auto p-3"><img src={`data:${file.mime};base64,${file.data}`} alt={name} className="max-w-full" /></div>;
  const [title, line] = {
    secret: [copy.explorerSecretTitle(locale), copy.explorerSecretLine(locale, { name })],
    app: [copy.explorerAppTitle(locale), copy.explorerAppLine(locale)],
    binary: [copy.explorerBinaryTitle(locale), copy.explorerBinaryLine(locale)],
    tooLarge: [copy.explorerTooLargeTitle(locale), copy.explorerTooLargeLine(locale, { size: sizeWords(file.size ?? 0) })],
    empty: [copy.explorerFileEmptyTitle(locale), copy.explorerFileEmptyLine(locale, { name })],
    missing: [copy.explorerMissingTitle(locale), copy.explorerMissingLine(locale)],
    outside: [copy.explorerOutsideTitle(locale), copy.explorerOutsideLine(locale)],
  }[file.state];
  return (
    <Empty>
      <EmptyHeader><EmptyTitle>{title}</EmptyTitle><EmptyDescription>{line}</EmptyDescription></EmptyHeader>
      {file.state === 'secret' && <EmptyContent><Button size="sm" variant="outline" onClick={showSecret}>{copy.explorerSecretShow(locale)}</Button></EmptyContent>}
    </Empty>
  );
}
