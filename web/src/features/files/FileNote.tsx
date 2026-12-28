import { useState } from 'react';
import { FileMark } from '@/components/FileMark';
import { EmptyState } from '@/components/EmptyState';
import { Button } from '@/components/ui/button';
import * as copy from '../../../../src/client/copy/copy.generated.ts';
import type { ExplorerState } from '../../core/files/explorer.ts';
import { sizeWords } from './sizes.ts';
import { nameOf } from '../../core/files/tree.ts';

const locale = navigator.language;

/** What stands for a file that is not text: its picture, or why it is not shown. */
export function FileNote({ file, path, showSecret, openHere }: { file: ExplorerState['file']; path: string; showSecret(): void; /** Opens it with the system's app. */ openHere?(): void }) {
  const name = nameOf(path);
  if (file === undefined || file.state === 'text') return null;
  if (file.state === 'image') return <Picture address={`data:${file.mime};base64,${file.data}`} name={name} bytes={Math.floor((file.data.length * 3) / 4)} />;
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
    <EmptyState icon={<FileMark path={path} />} title={title} line={line}>
      {openHere && ['app', 'binary', 'tooLarge'].includes(file.state) && <Button size="sm" variant="outline" onClick={openHere}>{copy.explorerOpenWithSystem(locale)}</Button>}
      {file.state === 'secret' && <Button size="sm" variant="outline" onClick={showSecret}>{copy.explorerSecretShow(locale)}</Button>}
    </EmptyState>
  );
}

function Picture({ address, name, bytes }: { address: string; name: string; bytes: number }) {
  const [size, setSize] = useState<{ width: number; height: number }>();
  return (
    <figure className="flex min-h-0 flex-1 flex-col items-center gap-2 overflow-auto p-3">
      <img src={address} alt={name} className="max-w-full" onLoad={({ currentTarget: { naturalWidth: width, naturalHeight: height } }) => setSize({ width, height })} />
      {size && <figcaption className="text-xs text-muted-foreground">{copy.explorerImageCaption(locale, { ...size, size: sizeWords(bytes) })}</figcaption>}
    </figure>
  );
}
