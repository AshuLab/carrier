import { CornerLeftUpIcon, FlaskConicalIcon, FolderGitIcon, FolderIcon } from 'lucide-react';
import { useEffect, useMemo, useState, useSyncExternalStore, type FormEvent, type ReactNode } from 'react';
import { Button } from '@/components/ui/button';
import { Field, FieldDescription, FieldError, FieldLabel } from '@/components/ui/field';
import { Input } from '@/components/ui/input';
import type { Host } from '../../core/app/hosts.ts';
import * as copy from '../../core/copy/copy.generated.ts';
import { foldersStore, otherRepositories, projectNameProblem, repositoriesStore } from '../../core/new-session/place-options.ts';

const locale = navigator.language;
type Props = { host: Host; chosen(): void };
/** The ones another screen has too: what is done with what was picked is its own. */
type PickProps = { host: Pick<Host, 'connection' | 'catalog'>; pick(place: string): void };

const List = ({ children }: { children: ReactNode }) => <ul className="mt-2 h-80 overflow-y-auto">{children}</ul>;
function Choice({ icon, words, detail, off, pick }: { icon: ReactNode; words: string; detail?: string; off?: boolean; pick(): void }) {
  return (
    <li>
      <button className="flex w-full items-center gap-2 rounded-md px-2 py-1.5 text-left text-sm outline-none hover:bg-accent focus-visible:bg-accent disabled:opacity-50 [&_svg]:size-4 [&_svg]:shrink-0" disabled={off} onClick={pick}>
        {icon}<span className="truncate">{words}</span><span className="ml-auto truncate text-xs text-muted-foreground">{detail}</span>
      </button>
    </li>
  );
}
const Problem = ({ error }: { error?: Error }) => error && <p role="alert" className="mt-2 text-sm text-destructive">{error.message}</p>;

export function ProjectList({ host: { catalog, images, newSession: store }, chosen }: Props) {
  const { projects, projectsRefused, offers } = useSyncExternalStore(catalog.subscribe, catalog.state);
  useSyncExternalStore(images.subscribe, images.state);
  useEffect(() => void images.ask(projects), [images, projects]);
  const [words, setWords] = useState('');
  const shown = projects.filter(({ hidden, name, repo }) => hidden !== true && [name, repo].some((one) => one?.toLowerCase().includes(words.trim().toLowerCase())));
  const pick = (choose: () => unknown) => () => {
    void choose();
    chosen();
  };
  return (
    <>
      <Input type="search" aria-label={copy.projectsSearch(locale)} placeholder={copy.projectsSearch(locale)} value={words} onChange={({ target }) => setWords(target.value)} />
      <Problem error={projectsRefused} />
      <List>
        {offers?.scratch && words === '' && <Choice icon={<FlaskConicalIcon />} words={copy.sessionScratch(locale)} detail={copy.newSessionScratchNote(locale)} pick={pick(store.chooseScratch)} />}
        {shown.map((project) => {
          const image = images.find(project);
          return <Choice key={project.path} icon={image ? <img src={image} alt="" className="size-4 rounded-sm" /> : <FolderGitIcon />} words={project.name ?? project.path} detail={project.repo ?? project.path} off={project.status === 'notFound'} pick={pick(() => store.chooseFolder(project.path))} />;
        })}
      </List>
    </>
  );
}

export function FolderList({ host: { connection }, pick, words = copy.projectsSheetUseThisFolder(locale) }: PickProps & { words?: string }) {
  const folders = useMemo(() => foldersStore(connection), [connection]);
  const { listing, problem } = useSyncExternalStore(folders.subscribe, folders.state);
  useEffect(() => void folders.open('~'), [folders]);
  return (
    <>
      <div className="flex items-center gap-2">
        <p className="min-w-0 flex-1 truncate font-mono text-xs">{listing?.path}</p>
        <Button size="sm" disabled={listing === undefined} onClick={() => pick(listing!.path)}>{words}</Button>
      </div>
      <Problem error={problem} />
      <List>
        {listing?.parent && <Choice icon={<CornerLeftUpIcon />} words=".." pick={() => void folders.open(listing.parent!)} />}
        {listing?.entries.filter(({ hidden }) => hidden === false).map(({ path, name, git }) => <Choice key={path} icon={git ? <FolderGitIcon /> : <FolderIcon />} words={name} pick={() => void folders.open(path)} />)}
      </List>
    </>
  );
}

export function GitHubList({ host: { connection, catalog }, pick }: PickProps) {
  const repositories = useMemo(() => repositoriesStore(connection), [connection]);
  const { repos, problem, hasMore, loading } = useSyncExternalStore(repositories.subscribe, repositories.state);
  const { projects } = useSyncExternalStore(catalog.subscribe, catalog.state);
  useEffect(() => void repositories.loadMore(), [repositories]);
  return (
    <>
      <Problem error={problem} />
      <List>
        {otherRepositories(repos, projects).map(({ name }) => <Choice key={name} icon={<FolderGitIcon />} words={name} pick={() => pick(name)} />)}
        {hasMore && <li><Button variant="ghost" size="sm" disabled={loading} onClick={() => void repositories.loadMore()}>{loading ? copy.epicsToolbarChecking(locale) : problem ? copy.epicsTryAgain(locale) : copy.chatSubagentResultShowMore(locale)}</Button></li>}
      </List>
    </>
  );
}

const nameProblems = { invalid: 'That name cannot be used.', taken: 'There is a folder with that name.' };
export function NewProject({ host: { connection, catalog }, pick }: PickProps) {
  const { info } = useSyncExternalStore(catalog.subscribe, catalog.state);
  const [name, setName] = useState('');
  const [problem, setProblem] = useState('');
  const make = async () => {
    const why = await projectNameProblem(connection, info!.projectsFolder, name);
    setProblem(why ? nameProblems[why] : '');
    if (why !== undefined) return;
    pick(name);
  };
  const submit = (event: FormEvent) => {
    event.preventDefault();
    make().catch((error: Error) => setProblem(error.message));
  };
  return (
    <form className="flex h-80 flex-col gap-3" onSubmit={submit}>
      <Field data-invalid={problem !== ''}>
        <FieldLabel htmlFor="project-name">{copy.projectsNewNameLabel(locale)}</FieldLabel>
        <Input id="project-name" value={name} aria-invalid={problem !== ''} onChange={({ target }) => setName(target.value)} />
        <FieldDescription>{copy.newSessionProjectNote(locale, { folder: `${info?.projectsFolder ?? '~'}/local/${name || '…'}` })}</FieldDescription>
        {problem && <FieldError>{problem}</FieldError>}
      </Field>
      <Button type="submit" className="self-start" disabled={info === undefined || name === ''}>{copy.projectsNewTitle(locale)}</Button>
    </form>
  );
}
