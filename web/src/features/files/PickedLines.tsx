import { CopyIcon, MessageSquarePlusIcon, XIcon } from '@/components/icons';
import { Button } from '@/components/ui/button';
import { toast } from '@/components/ui/toast';
import * as copy from '../../../../src/client/copy/copy.generated.ts';
import { lineReference, linesText, type Lines } from '../../core/files/lines.ts';

const locale = navigator.language;

/** Under a file, the lines that are picked and what can be done with them. */
export function PickedLines({ text, path, lines, clear, mention }: { text: string; path: string; lines: Lines; clear(): void; mention?(name: string): void }) {
  const [first, last] = [Math.min(lines.anchor, lines.head), Math.max(lines.anchor, lines.head)];
  const count = last - first + 1;
  const copyLines = () => void navigator.clipboard.writeText(linesText(text, lines)).then(() => toast.add({ title: copy.explorerLinesCopied(locale, { count }) }));
  return (
    <div role="group" aria-label={copy.explorerLinesSelected(locale)} className="flex shrink-0 flex-wrap items-center gap-1 border-t px-3 py-1.5">
      <span role="status" className="mr-auto text-xs text-muted-foreground tabular-nums">{count === 1 ? copy.explorerLinesOne(locale, { line: first }) : copy.explorerLinesMany(locale, { count, first, last })}</span>
      <Button variant="ghost" size="xs" onClick={copyLines}><CopyIcon />{copy.explorerLineCopy(locale)}</Button>
      {mention && <Button variant="outline" size="xs" onClick={() => mention(lineReference(path, lines))}><MessageSquarePlusIcon />{copy.explorerLineAttach(locale)}</Button>}
      <Button variant="ghost" size="icon-xs" aria-label={copy.explorerLineClear(locale)} title={copy.explorerLineClear(locale)} onClick={clear}><XIcon /></Button>
    </div>
  );
}
