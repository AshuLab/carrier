import { CopyIcon, EllipsisIcon, XIcon } from '@/components/icons';
import { useContext, useState } from 'react';
import { EmptyState } from '@/components/EmptyState';
import { LineCounts } from '@/components/LineCounts';
import { PieceLook } from '@/components/look';
import { Notice, Problem } from '@/components/Notice';
import { Segmented } from '@/components/Segmented';
import { Button } from '@/components/ui/button';
import { DropdownMenu, DropdownMenuContent, DropdownMenuItem, DropdownMenuTrigger } from '@/components/ui/dropdown-menu';
import { Tabs, TabsList, TabsTrigger } from '@/components/ui/tabs';
import * as copy from '../../../../src/client/copy/copy.generated.ts';
import { changeOfShown, shownPlace, shownTab, type ExplorerState, type FileExplorer, type FileTab } from '../../core/files/explorer.ts';
import { fitted, matchesIn, type Lines } from '../../core/files/lines.ts';
import { nameOf } from '../../core/files/tree.ts';
import type { PreferencesStore } from '../../../../src/client/preferences/preferences.ts';
import { Markdown } from '../chat/Markdown.tsx';
import { ChangeList } from './ChangeList.tsx';
import { diffWords } from './diff-words.ts';
import { copyPath } from './copy-path.ts';
import type { FileWays } from './file-props.ts';
import { FileNote } from './FileNote.tsx';
import { FilePath } from './FilePath.tsx';
import { FindInFile } from './FindInFile.tsx';
import { FolderList } from './FolderList.tsx';
import { LineList } from './LineList.tsx';
import { PickedLines } from './PickedLines.tsx';

const locale = navigator.language;
type Props = { state: ExplorerState; explorer: FileExplorer; preferences: PreferencesStore } & FileWays;

/** The file that is looked at, or what changed in it. */
export function ShownFile({ state, explorer, preferences, mention, openHere }: Props) {
  const { path, folder, line } = shownPlace(state)!;
  const [picked, setLines] = useState<Lines | undefined>(line === undefined ? undefined : { anchor: line, head: line });
  const [words, setWords] = useState('');
  const [at, setAt] = useState(0);
  const [showsSource, setShowsSource] = useState(line !== undefined); // a line is of the text as it is written
  const { file, diff, fileProblem, fileChanged } = state;
  const text = file?.state === 'text' ? file.text : undefined;
  const rows = text?.split('\n') ?? [];
  const lines = text === undefined ? picked : fitted(picked, rows.length); // it can be shorter now
  const tab = shownTab(state);
  const { diffs } = useContext(PieceLook);
  const signed = (sign: '+' | '-') => diff!.rows.filter((row) => row.sign === sign).length;
  const matches = text === undefined ? [] : matchesIn(text, words);
  const match = matches[at % Math.max(1, matches.length)];
  const isMarkdown = text !== undefined && /\.(md|markdown|mdx)$/i.test(path);
  const isDrawn = isMarkdown && showsSource === false && words === '';
  const [name, root] = [nameOf(path) || (state.root?.name ?? '/'), state.root?.name ?? '/'];
  const isCut = file?.state === 'text' && file.cut;
  const named = (label: string) => ({ 'aria-label': label, title: label });
  return (
    <article className="flex min-h-0 flex-1 flex-col">
      <div className="flex shrink-0 items-center gap-1 border-b px-3 py-1.5">
        <FilePath path={path} root={root} open={(above) => void explorer.show(above, true)} />
        {text !== undefined && <Button variant="ghost" size="icon-xs" {...named(isCut ? copy.explorerCopyContentCut(locale) : copy.explorerCopyContent(locale))} onClick={() => void navigator.clipboard.writeText(text)}><CopyIcon /></Button>}
        <DropdownMenu>
          <DropdownMenuTrigger render={<Button variant="ghost" size="icon-xs" {...named(copy.explorerMore(locale))} />}><EllipsisIcon /></DropdownMenuTrigger>
          <DropdownMenuContent align="end" className="w-60">
            {mention && <DropdownMenuItem onClick={() => mention(path)}>{copy.explorerMenuAttach(locale)}</DropdownMenuItem>}
            <DropdownMenuItem onClick={() => void copyPath(path)}>{copy.explorerMenuCopyPath(locale)}</DropdownMenuItem>
            {openHere && <DropdownMenuItem onClick={() => openHere('show', path)}>{copy.chatShowInFinder(locale)}</DropdownMenuItem>}
            {openHere && folder !== true && <DropdownMenuItem onClick={() => openHere('open', path)}>{copy.explorerOpenWithSystem(locale)}</DropdownMenuItem>}
          </DropdownMenuContent>
        </DropdownMenu>
        <Button variant="ghost" size="icon-xs" {...named(copy.explorerCloseFile(locale))} onClick={explorer.close}><XIcon /></Button>
      </div>
      {folder || (
        <div className="flex shrink-0 flex-wrap items-center gap-2 px-3 py-1.5">
          {changeOfShown(state) && (
            <Tabs value={tab} onValueChange={(next) => void explorer.chooseTab(next as FileTab)}>
              <TabsList aria-label={copy.explorerTabs(locale)}><TabsTrigger value="file">{copy.explorerTabFile(locale)}</TabsTrigger><TabsTrigger value="changes">{copy.explorerTabChanges(locale)}</TabsTrigger></TabsList>
            </Tabs>
          )}
          {tab === 'changes' && diff !== undefined && diff.rows.length > 0 && (
            <>
              <LineCounts added={signed('+')} removed={signed('-')} />
              <div className="ml-auto"><Segmented label={copy.chatSettingsDiffStyle(locale)} value={diffs} choices={(['unified', 'split'] as const).map((value) => ({ value, words: diffWords[value] }))} choose={(next) => preferences.set('chat.diffStyle', next)} /></div>
            </>
          )}
          {tab === 'file' && isMarkdown && <Segmented label={copy.explorerTabs(locale)} value={showsSource ? 'source' : 'preview'} choices={[{ value: 'preview' as const, words: copy.explorerViewPreview(locale) }, { value: 'source' as const, words: copy.explorerViewSource(locale) }]} choose={(next) => setShowsSource(next === 'source')} />}
          {tab === 'file' && text !== undefined && <div className="flex min-w-48 flex-1 items-center gap-1"><FindInFile name={name} words={words} at={matches.length === 0 ? 0 : at % matches.length} total={matches.length} go={setAt} setWords={(next) => {
            setWords(next);
            setAt(0);
          }} /></div>}
        </div>
      )}
      {fileProblem && <Problem title={copy.explorerFileFailedTitle(locale)} className="m-3 w-auto">{fileProblem.message}</Problem>}
      {fileChanged && (
        <Notice
          className="mx-3 mb-2 w-auto"
          action={<>
            <Button size="xs" variant="outline" onClick={() => void explorer.chooseTab('changes')}>{copy.explorerFileChangedView(locale)}</Button>
            <Button size="xs" variant="ghost" onClick={explorer.dismissChange}>{copy.explorerFileChangedDismiss(locale)}</Button>
          </>}
        >{copy.explorerFileChangedTitle(locale)}</Notice>
      )}
      {folder ? <FolderList path={path} state={state} explorer={explorer} />
        : tab === 'changes' ? <ChangeList diff={diff} path={path} showSecret={() => void explorer.showSecret()} />
        : isDrawn ? <div className="min-h-0 flex-1 overflow-y-auto p-4"><Markdown text={text} /></div>
        : text !== undefined ? <LineList rows={rows} lines={lines} pick={setLines} match={match} cut={isCut === true} />
        : file === undefined && fileProblem === undefined ? <EmptyState isLoading title={copy.explorerFileLoadingTitle(locale)} line={copy.explorerFileLoadingLine(locale)} />
        : <FileNote file={file} path={path} showSecret={() => void explorer.showSecret()} openHere={openHere && (() => openHere('open', path))} />}
      {tab === 'file' && isDrawn === false && text !== undefined && lines && <PickedLines text={text} path={path} lines={lines} clear={() => setLines(undefined)} mention={mention} />}
    </article>
  );
}
