import { useEffect, useMemo, useState, useSyncExternalStore } from 'react';
import { EmptyLine, EmptyState } from '@/components/EmptyState';
import { FolderGitIcon, SearchIcon } from '@/components/icons';
import { Problem } from '@/components/Notice';
import { Badge } from '@/components/ui/badge';
import { Button } from '@/components/ui/button';
import { Input } from '@/components/ui/input';
import type { Host } from '../../core/app/hosts.ts';
import { fold } from '../../core/base/fold.ts';
import * as copy from '../../core/copy/copy.generated.ts';
import { otherRepositories, repositoriesStore, repositoryIn } from '../../core/new-session/place-options.ts';
import { FolderBrowser } from './FolderBrowser.tsx';
import { Destination, Pick as PickItem, PickList } from './PickList.tsx';
import { pushedWords } from './pushed-words.ts';

const locale = navigator.language;
type Props = { host: Pick<Host, 'connection' | 'catalog'>; /** Only a clone made at once can go elsewhere: `parent` is where. */ clonesNow?: boolean; pick(repo: string, parent?: string): void };

/** The repositories of the host's GitHub login that are not projects, and any other by its address. */
export function GitHubList({ host, clonesNow = false, pick }: Props) {
  const { connection, catalog } = host;
  const repositories = useMemo(() => repositoriesStore(connection), [connection]);
  const { repos, problem, hasMore, loading } = useSyncExternalStore(repositories.subscribe, repositories.state);
  const { projects, info } = useSyncExternalStore(catalog.subscribe, catalog.state);
  const [typed, setTyped] = useState('');
  const [parent, setParent] = useState<string>();
  const [isChoosing, setChoosing] = useState(false);
  useEffect(() => void repositories.loadMore(), [repositories]);
  // a search looks at all of them
  const isSearching = typed.trim() !== '';
  useEffect(() => {
    if (isSearching && hasMore && loading === false && problem === undefined) void repositories.loadMore();
  }, [isSearching, hasMore, loading, problem, repositories]);
  if (isChoosing) return <FolderBrowser host={host} from={parent ?? info?.projectsFolder} pick={(folder) => {
    setParent(folder);
    setChoosing(false);
  }} />;
  const address = repositoryIn(typed);
  const listed = otherRepositories(repos, projects).filter(({ name, description = '' }) => fold(`${name} ${description}`).includes(fold(address ?? typed.trim())));
  const known = address === undefined ? undefined : projects.find(({ repo }) => repo?.toLowerCase() === address.toLowerCase());
  const isTyped = address !== undefined && listed.every(({ name }) => name.toLowerCase() !== address.toLowerCase());
  const path = parent ?? info?.projectsFolder ?? '~';
  return (
    <div className="flex flex-col gap-2">
      <Input type="search" autoFocus aria-label={copy.projectsSearch(locale)} placeholder={copy.projectsSearch(locale)} value={typed} onChange={({ target }) => setTyped(target.value)} />
      {problem && <Problem title={copy.projectsSheetGithubProblem(locale)} action={<Button variant="outline" size="xs" onClick={() => void repositories.loadMore()}>{copy.projectsBrowseTryAgain(locale)}</Button>}>{problem.message}</Problem>}
      <PickList>
        {isTyped && <PickItem icon={<FolderGitIcon />} stacked words={address} detail={known ? copy.projectsSheetAlreadyAt(locale, { path: known.path }) : copy.projectsSheetFromTyped(locale)} off={known !== undefined} pick={() => pick(address, parent)} />}
        {listed.map(({ name, private: isPrivate, description, pushedAt }) => (
          <PickItem key={name} icon={<FolderGitIcon />} stacked words={name} detail={[description || copy.projectsSheetNoDescription(locale), pushedWords(pushedAt, Date.now())].filter(Boolean).join(' · ')} end={isPrivate && <Badge variant="outline">{copy.projectsSheetPrivate(locale)}</Badge>} pick={() => pick(name, parent)} />
        ))}
        {loading ? <li><EmptyLine isLoading>{copy.projectsSheetLoadingRepos(locale)}</EmptyLine></li> : hasMore && problem === undefined && <li><Button variant="ghost" size="sm" onClick={() => void repositories.loadMore()}>{copy.chatSubagentResultShowMore(locale)}</Button></li>}
        {isSearching && listed.length === 0 && isTyped === false && loading === false && <li><EmptyState icon={<SearchIcon />} title={copy.projectsNothingMatches(locale)} line={copy.projectsSheetNoMatchLine(locale)} /></li>}
      </PickList>
      <Destination change={clonesNow ? () => setChoosing(true) : undefined}>{(clonesNow ? copy.projectsSheetClonesInto : copy.projectsSheetClonedInto)(locale, { path })}</Destination>
    </div>
  );
}
