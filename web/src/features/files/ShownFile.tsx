import { CopyIcon, MessageSquarePlusIcon, XIcon } from 'lucide-react';
import { useState } from 'react';
import { Alert, AlertAction, AlertDescription } from '@/components/ui/alert';
import { Button } from '@/components/ui/button';
import { Input } from '@/components/ui/input';
import { Tabs, TabsList, TabsTrigger } from '@/components/ui/tabs';
import * as copy from '../../core/copy/copy.generated.ts';
import { changeOfShown, shownPlace, shownTab, type ExplorerState, type FileExplorer, type FileTab } from '../../core/files/explorer.ts';
import { fitted, lineReference, linesText, matchesIn, type Lines } from '../../core/files/lines.ts';
import { ChangeList } from './ChangeList.tsx';
import { FileNote } from './FileNote.tsx';
import { LineList } from './LineList.tsx';

const locale = navigator.language;
type Props = { state: ExplorerState; explorer: FileExplorer; mention?(name: string): void };

/** The file that is looked at, or what changed in it. */
export function ShownFile({ state, explorer, mention }: Props) {
  const { path, folder, line } = shownPlace(state)!;
  const [picked, setLines] = useState<Lines | undefined>(line === undefined ? undefined : { anchor: line, head: line });
  const [words, setWords] = useState('');
  const [at, setAt] = useState(0);
  const { file, diff, fileProblem, fileChanged } = state;
  const text = file?.state === 'text' ? file.text : undefined;
  const rows = text?.split('\n') ?? [];
  const lines = text === undefined ? picked : fitted(picked, rows.length); // it can be shorter now
  const tab = shownTab(state);
  const matches = text === undefined ? [] : matchesIn(text, words);
  const match = matches[at % Math.max(1, matches.length)];
  return (
    <article className="flex min-h-0 flex-1 flex-col">
      <div className="flex shrink-0 items-center gap-1 border-b px-3 py-1.5">
        <h3 className="min-w-0 flex-1 truncate" title={path}>{path || '/'}</h3>
        {mention && <Button variant="ghost" size="icon-xs" aria-label={copy.explorerLineAttach(locale)} title={`${copy.explorerLineAttach(locale)}: ${lineReference(path, lines)}`} onClick={() => mention(lineReference(path, lines))}><MessageSquarePlusIcon /></Button>}
        {text !== undefined && <Button variant="ghost" size="icon-xs" aria-label={copy.explorerCopyContent(locale)} title={copy.explorerCopyContent(locale)} onClick={() => void navigator.clipboard.writeText(lines ? linesText(text, lines) : text)}><CopyIcon /></Button>}
        <Button variant="ghost" size="icon-xs" aria-label={copy.explorerCloseFile(locale)} title={copy.explorerCloseFile(locale)} onClick={explorer.close}><XIcon /></Button>
      </div>
      {folder || (
        <div className="flex shrink-0 items-center gap-2 px-3 py-1.5">
          {changeOfShown(state) && (
            <Tabs value={tab} onValueChange={(next) => void explorer.chooseTab(next as FileTab)}>
              <TabsList aria-label={copy.explorerTabs(locale)}><TabsTrigger value="file">{copy.explorerTabFile(locale)}</TabsTrigger><TabsTrigger value="changes">{copy.explorerTabChanges(locale)}</TabsTrigger></TabsList>
            </Tabs>
          )}
          {tab === 'file' && text !== undefined && (
            <>
              <Input
                className="h-7"
                aria-label={copy.explorerFind(locale)}
                placeholder={copy.explorerFind(locale)}
                value={words}
                onChange={({ target }) => {
                  setWords(target.value);
                  setAt(0);
                }}
                onKeyDown={({ key, shiftKey }) => key === 'Enter' && matches.length > 0 && setAt((at + (shiftKey ? matches.length - 1 : 1)) % matches.length)}
              />
              {words && <span role="status" className="shrink-0 text-xs text-muted-foreground tabular-nums">{matches.length === 0 ? copy.explorerFindNone(locale) : copy.explorerFindCount(locale, { current: at + 1, total: matches.length })}</span>}
            </>
          )}
        </div>
      )}
      {fileProblem && <Alert variant="destructive" className="m-3 w-auto"><AlertDescription>{fileProblem.message}</AlertDescription></Alert>}
      {fileChanged && (
        <Alert className="mx-3 mb-2 w-auto">
          <AlertDescription>{copy.explorerFileChangedTitle(locale)}</AlertDescription>
          <AlertAction className="flex gap-1">
            <Button size="xs" variant="outline" onClick={() => void explorer.chooseTab('changes')}>{copy.explorerFileChangedView(locale)}</Button>
            <Button size="xs" variant="ghost" onClick={explorer.dismissChange}>{copy.explorerFileChangedDismiss(locale)}</Button>
          </AlertAction>
        </Alert>
      )}
      {tab === 'changes' ? <ChangeList diff={diff} path={path} /> : text !== undefined ? <LineList rows={rows} lines={lines} pick={setLines} match={match} cut={file?.state === 'text' && file.cut} /> : <FileNote file={file} path={path} showSecret={() => void explorer.showSecret()} />}
    </article>
  );
}
