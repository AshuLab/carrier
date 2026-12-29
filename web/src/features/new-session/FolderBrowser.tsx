import { useEffect, useMemo, useState, useSyncExternalStore, type FormEvent } from 'react';
import { EmptyLine, EmptyState } from '@/components/EmptyState';
import { FileMark } from '@/components/FileMark';
import { ArrowUpIcon, EyeIcon, EyeOffIcon, FolderGitIcon, FolderIcon, HouseIcon, SearchIcon } from '@/components/icons';
import { Problem } from '@/components/Notice';
import { Badge } from '@/components/ui/badge';
import { Button } from '@/components/ui/button';
import { Input } from '@/components/ui/input';
import type { Host } from '../../core/app/hosts.ts';
import { fold } from '../../../../src/client/base/fold.ts';
import * as copy from '../../../../src/client/copy/copy.generated.ts';
import { foldersStore } from '../../core/new-session/place-options.ts';
import { projectAt } from '../../core/projects/workspace.ts';
import { Pick, PickList } from './PickList.tsx';

const locale = navigator.language;
type Props = { host: Pick<Host, 'connection' | 'catalog'>; pick(folder: string): void; /** What the button that takes the folder says, with its name. */ words?: (locale: string, args: { name: string }) => string; from?: string };

/** A folder of the host's disk: gone to by opening the ones it is in, or by its path. */
export function FolderBrowser({ host: { connection, catalog }, pick, words = copy.projectsBrowseUse, from = '~' }: Props) {
  const folders = useMemo(() => foldersStore(connection), [connection]);
  const { listing, loading, problem, wanted } = useSyncExternalStore(folders.subscribe, folders.state);
  const { projects, info } = useSyncExternalStore(catalog.subscribe, catalog.state);
  const [typed, setTyped] = useState('');
  const [showsHidden, setShowsHidden] = useState(false);
  useEffect(() => void folders.open(from, true), [folders, from]);
  const go = (path: string) => {
    setTyped('');
    void folders.open(path);
  };
  const isPath = /^[~/]/.test(typed.trim());
  const filter = isPath ? '' : fold(typed.trim());
  const visible = listing?.entries.filter(({ hidden }) => showsHidden || hidden === false) ?? [];
  const shown = visible.filter(({ name }) => fold(name).includes(filter));
  const submit = (event: FormEvent) => {
    event.preventDefault();
    if (isPath) go(typed.trim());
    else if (shown.length === 1) go(shown[0]!.path);
  };
  const home = info?.home;
  const name = listing && (listing.path === home ? copy.projectsBrowseHome(locale) : listing.path.split('/').at(-1) || '/');
  const hiddenWords = showsHidden ? copy.projectsBrowseHideHidden(locale) : copy.projectsBrowseShowHidden(locale);
  return (
    <div className="flex flex-col gap-2">
      <form onSubmit={submit}><Input autoFocus aria-label={copy.projectsBrowseFilter(locale)} placeholder={copy.projectsBrowseFilter(locale)} value={typed} onChange={({ target }) => setTyped(target.value)} /></form>
      <div className="flex items-center gap-1">
        <Button variant="ghost" size="sm" aria-pressed={listing?.path === home} onClick={() => go('~')}><HouseIcon />{copy.projectsBrowseHome(locale)}</Button>
        {info && <Button variant="ghost" size="sm" title={info.projectsFolder} aria-pressed={listing?.path === info.projectsFolder} onClick={() => void folders.open(info.projectsFolder, true)}><FolderIcon />{copy.projectsBrowseProjects(locale)}</Button>}
        <span className="flex-1" />
        <Button variant="ghost" size="icon-sm" aria-label={copy.projectsBrowseUp(locale)} title={copy.projectsBrowseUp(locale)} disabled={!listing?.parent} onClick={() => go(listing!.parent!)}><ArrowUpIcon /></Button>
        <Button variant="ghost" size="icon-sm" aria-label={hiddenWords} title={hiddenWords} aria-pressed={showsHidden} onClick={() => setShowsHidden(showsHidden === false)}>{showsHidden ? <EyeIcon /> : <EyeOffIcon />}</Button>
      </div>
      {problem && <Problem action={wanted && <Button variant="outline" size="xs" onClick={() => void folders.open(wanted)}>{copy.projectsBrowseTryAgain(locale)}</Button>}>{problem.message}</Problem>}
      <PickList>
        {listing === undefined && loading && <li><EmptyLine isLoading>{copy.explorerRowReading(locale)}</EmptyLine></li>}
        {shown.map((folder) => {
          const isProject = projectAt(projects, folder.path, home ?? '') !== undefined;
          return <Pick key={folder.path} icon={folder.git ? <FolderGitIcon /> : <FileMark path={folder.name} folder />} words={folder.name} end={(isProject || folder.git) && <Badge variant="outline" title={isProject ? undefined : copy.projectsBrowseGitLabel(locale)}>{isProject ? copy.projectsBrowseProject(locale) : copy.projectsBrowseGit(locale)}</Badge>} pick={() => go(folder.path)} />;
        })}
        {listing && visible.length === 0 && <li><EmptyLine>{listing.entries.length === 0 ? copy.projectsBrowseEmpty(locale) : copy.projectsBrowseOnlyHidden(locale, { count: listing.entries.length })}</EmptyLine></li>}
        {visible.length > 0 && shown.length === 0 && <li><EmptyState icon={<SearchIcon />} title={copy.projectsNothingMatches(locale)}><Button variant="outline" size="sm" onClick={() => setTyped('')}>{copy.explorerFilterClear(locale)}</Button></EmptyState></li>}
      </PickList>
      <div className="flex items-center gap-2">
        <p aria-label={copy.projectsBrowseChosen(locale)} className="min-w-0 flex-1 truncate font-mono text-xs" title={listing?.path}>{listing?.path}</p>
        <Button size="sm" className="max-w-72" disabled={listing === undefined} onClick={() => pick(listing!.path)}><span className="truncate">{words(locale, { name: name ?? '…' })}</span></Button>
      </div>
    </div>
  );
}
