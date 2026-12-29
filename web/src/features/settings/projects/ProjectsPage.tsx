import { CloudOffIcon, FolderIcon, FolderPlusIcon, PinIcon, SearchIcon, ServerIcon } from '@/components/icons';
import { useEffect, useMemo, useState, useSyncExternalStore } from 'react';
import { EmptyState } from '@/components/EmptyState';
import { LinkRow } from '@/components/LinkRow';
import { Row, RowGroup } from '@/components/Rows';
import { ProjectTile } from '@/components/ProjectTile';
import { markOf } from '@/components/marks';
import { SearchField } from '@/components/SearchField';
import { StateWords } from '@/components/StateWords';
import { Badge } from '@/components/ui/badge';
import { Button } from '@/components/ui/button';
import { DropdownMenu, DropdownMenuContent, DropdownMenuItem, DropdownMenuTrigger } from '@/components/ui/dropdown-menu';
import { Dialog, DialogContent, DialogHeader, DialogTitle } from '@/components/ui/dialog';
import { LOCAL, shownHosts, type Host } from '../../../core/app/hosts.ts';
import { fold } from '../../../../../src/client/base/fold.ts';
import * as copy from '../../../../../src/client/copy/copy.generated.ts';
import { lastActiveOf, projectsStore, type Projects } from '../../../core/projects/projects.ts';
import { expand, shorten } from '../../../core/projects/workspace.ts';
import { timeWords } from '../../../core/preferences/time.ts';
import { FolderBrowser } from '../../new-session/FolderBrowser.tsx';
import { AddProject } from './AddProject.tsx';
import { ProjectIcon } from '../../projects/ProjectIcon.tsx';
import { useResource } from '../../useResource.ts';
import { usePreferences } from '../preference-rows.tsx';
import { HeaderActions } from '../header-actions.tsx';
import type { SettingsProps } from '../settings-props.ts';
import { ProjectScreen } from './ProjectScreen.tsx';
import { projectName, sizeWords } from './project-words.ts';

const locale = navigator.language;
const NEW = '+';
const nameOf = ({ id, record }: Host) => (id === LOCAL ? copy.serversThisMac(locale) : (record?.name ?? id));

/** The projects of every host. The place of one is its folder, with its host after it when that is another machine. */
export function ProjectsPage(props: SettingsProps) {
  const { hosts, inside: [path, hostId = LOCAL] } = props;
  const shown = shownHosts(useSyncExternalStore(hosts.subscribe, hosts.state).hosts);
  const [typed, setTyped] = useState('');
  const [adding, setAdding] = useState(path === NEW ? LOCAL : undefined);
  const chosen = shown.find(({ id }) => id === hostId);
  if (path !== undefined && path !== NEW && chosen) return <OneProject key={hostId + path} {...props} host={chosen} path={path} />;
  return (
    <>
      <HeaderActions>
        {shown.length === 1 ? <Button size="sm" variant="secondary" onClick={() => setAdding(LOCAL)}><FolderPlusIcon />{copy.projectsAddProject(locale)}</Button> : (
          <DropdownMenu>
            <DropdownMenuTrigger render={<Button size="sm" variant="secondary" />}><FolderPlusIcon />{copy.projectsAddProject(locale)}</DropdownMenuTrigger>
            <DropdownMenuContent align="end" className="w-auto">{shown.map((host) => <DropdownMenuItem key={host.id} onClick={() => setAdding(host.id)}>{nameOf(host)}</DropdownMenuItem>)}</DropdownMenuContent>
          </DropdownMenu>
        )}
      </HeaderActions>
      <SearchField label={copy.projectsSearch(locale)} query={typed} setQuery={setTyped} />
      {shown.map((host) => <HostProjects key={host.id} {...props} host={host} isOnly={shown.length === 1} words={fold(typed.trim())} clear={() => setTyped('')} isAdding={adding === host.id} setAdding={(on) => setAdding(on ? host.id : undefined)} />)}
    </>
  );
}

function useProjects({ connection, catalog }: Host): Projects {
  const store = useMemo(() => projectsStore(connection, catalog), [connection, catalog]);
  useResource(store);
  return store;
}

function OneProject({ path, host, ...props }: SettingsProps & { host: Host; path: string }) {
  const store = useProjects(host);
  const { projects } = useSyncExternalStore(host.catalog.subscribe, host.catalog.state);
  const project = projects.find((one) => one.path === path);
  return project ? <ProjectScreen {...props} host={host} store={store} project={project} /> : <p role="status" className="text-sm text-muted-foreground">{copy.projectsNothingMatches(locale)}</p>;
}

function HostProjects({ host, isOnly, words, clear, isAdding, setAdding, open, preferences }: SettingsProps & { host: Host; isOnly: boolean; words: string; clear(): void; isAdding: boolean; setAdding(on: boolean): void }) {
  const store = useProjects(host);
  const { clones, disk } = store.state();
  const { sessions } = useSyncExternalStore(host.sessions.subscribe, host.sessions.state);
  const chosen = usePreferences(preferences);
  const { projects, info, projectsRefused } = useSyncExternalStore(host.catalog.subscribe, host.catalog.state);
  const { problems } = useSyncExternalStore(store.changes.subscribe, store.changes.state);
  const paths = projects.filter(({ status }) => status === 'ok').map(({ path }) => path).join('\n');
  useEffect(() => void store.measure(paths === '' ? [] : paths.split('\n')).catch(() => {}), [store, paths]); // with no figure there is none to show
  const meta = (path: string) => {
    const at = lastActiveOf(sessions, path, info?.home ?? '');
    const bytes = disk[expand(path, info?.home ?? '')]?.bytes;
    return [copy.projectsMetaLastActive(locale, { when: at === undefined ? copy.projectsNever(locale) : timeWords(at, Date.now(), chosen, locale) }), bytes != null && copy.projectsMetaSize(locale, { size: sizeWords(bytes) })].filter(Boolean).join(' · ');
  };
  const [isMoving, setMoving] = useState(false);
  const shown = projects
    .filter((one) => fold([one.name, one.path, one.repo, ...(one.tags ?? [])].join('\n')).includes(words))
    .toSorted((a, b) => Number(b.pinned === true) - Number(a.pinned === true) || projectName(a).localeCompare(projectName(b), undefined, { sensitivity: 'base' }));
  const place = (path: string) => `projects/${encodeURIComponent(path)}${host.id === LOCAL ? '' : `/${encodeURIComponent(host.id)}`}`;
  const close = () => (setAdding(false), setMoving(false));
  const { status } = useSyncExternalStore(host.connection.subscribe, host.connection.state);
  const hostName = nameOf(host);
  const Mark = markOf(host.record?.icon) ?? ServerIcon;
  const title = isOnly ? undefined : <span className="flex items-center gap-2"><Mark aria-hidden className="size-4 text-muted-foreground" />{hostName}</span>;
  const isDown = status !== 'connected' && status !== 'connecting';
  const again = <Button variant="secondary" size="sm" aria-label={copy.projectsHostProblemTryAgainLabel(locale, { host: hostName })} onClick={() => host.connection.again()}>{copy.projectsHostProblemTryAgain(locale)}</Button>;
  const state = <StateWords tone={isDown ? 'bad' : status === 'connected' ? 'good' : 'quiet'}>{isDown ? copy.serversReachUnreachable(locale) : status === 'connected' ? copy.projectsHostCount(locale, { count: projects.length }) : copy.chatLoading(locale)}</StateWords>;
  if (isDown && projects.length === 0) return (
    <RowGroup title={title} action={!isOnly && state}>
      <EmptyState icon={<CloudOffIcon />} title={copy.projectsHostProblemUnreachableTitle(locale)} line={copy.projectsHostProblemUnreachableLine(locale, { host: hostName })}><span className="flex gap-2">{again}{host.id !== LOCAL && <Button variant="secondary" size="sm" onClick={() => open(`hosts/${encodeURIComponent(host.id)}`)}>{copy.projectsDetailViewHost(locale)}</Button>}</span></EmptyState>
    </RowGroup>
  );
  return (
    <RowGroup title={title} action={!isOnly && state}>
      {projectsRefused && <p role="alert" className="px-4 py-3 text-sm text-destructive">{projectsRefused.message} {copy.projectsProblemsFooter(locale)}</p>}
      {clones.map(({ repo, state, progress, error }) => state !== 'alreadyProject' && (
        <Row key={repo} avatar={<ProjectTile path={repo} name={repo.split('/').at(-1)!} />} title={<>{repo.split('/').at(-1)}<Badge variant={state === 'failed' ? 'warning' : 'info'}>{state === 'failed' ? copy.projectsCloneFailed(locale) : copy.projectsCloning(locale)}</Badge></>} detail={state === 'failed' ? undefined : (progress ?? repo)} problem={state === 'failed' ? (error ?? repo) : undefined}>
          {state === 'failed' && <Button size="sm" variant="secondary" aria-label={copy.projectsDismissClone(locale, { repo })} onClick={() => void store.dismissClone(repo)}>{copy.projectsDismiss(locale)}</Button>}
        </Row>
      ))}
      {shown.map((project) => {
        const { path, repo, tags = [], pinned, hidden, status: found } = project;
        const name = <><span className="truncate">{projectName(project)}</span>{tags.map((tag) => <Badge key={tag} variant="secondary">{tag}</Badge>)}{hidden && <Badge variant="secondary">{copy.projectsHidden(locale)}</Badge>}{found === 'notFound' && <Badge variant="warning">{copy.projectsFolderNotFound(locale)}</Badge>}</>;
        return <div key={path} className={hidden ? 'opacity-55' : undefined}><LinkRow avatar={<ProjectIcon host={host} project={project} path={path} name={projectName(project)} />} title={name} detail={meta(path)} note={[repo, shorten(expand(path, info?.home ?? ''), info?.home ?? '')].filter(Boolean).join(' · ')} value={pinned && <PinIcon role="img" aria-label={copy.projectsPinned(locale)} className="size-3.5" />} open={() => open(place(path))} /></div>;
      })}
      {shown.length === 0 && clones.length === 0 && (projects.length > 0
        ? <EmptyState icon={<SearchIcon />} title={copy.projectsNothingMatches(locale)} line={copy.projectsNothingMatchesLine(locale)}><Button size="sm" variant="secondary" onClick={clear}>{copy.projectsClearSearch(locale)}</Button></EmptyState>
        : <EmptyState icon={<FolderIcon />} title={isOnly ? copy.projectsNoneYet(locale) : copy.projectsHostEmpty(locale)} line={isOnly ? copy.projectsNoneYetLine(locale) : copy.projectsHostEmptyLine(locale)}><Button size="sm" onClick={() => setAdding(true)}><FolderPlusIcon />{copy.projectsAddProject(locale)}</Button></EmptyState>)}
      {info?.projectsFolder && <Row title={copy.projectsClonesGoTo(locale)} detail={copy.projectsChangeHelp(locale)} note={shorten(info.projectsFolder, info.home)} problem={problems.folder?.message}><Button size="sm" variant="secondary" onClick={() => setMoving(true)}>{copy.projectsChange(locale)}</Button></Row>}
      <Dialog open={isAdding || isMoving} onOpenChange={(isOpen) => isOpen || close()}>
        <DialogContent className="sm:max-w-xl">
          {isMoving && <><DialogHeader><DialogTitle>{copy.projectsClonesGoTo(locale)}</DialogTitle></DialogHeader><FolderBrowser host={host} from={info?.projectsFolder} pick={(folder) => void store.change('folder', 'setProjectsFolder', { folder }).then((done) => done && (close(), host.catalog.refresh()))} /></>}
          {isAdding && <AddProject host={host} store={store} close={close} otherHost={host.id === LOCAL ? undefined : hostName} problem={problems.add ?? problems.new ?? Object.entries(problems).find(([key]) => key.startsWith('clone:'))?.[1]} />}
        </DialogContent>
      </Dialog>
    </RowGroup>
  );
}
