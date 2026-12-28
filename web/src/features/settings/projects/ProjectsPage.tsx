import { FolderIcon, PinIcon, PlusIcon, ServerIcon } from '@/components/icons';
import { useEffect, useMemo, useState, useSyncExternalStore } from 'react';
import { EmptyState } from '@/components/EmptyState';
import { LinkRow } from '@/components/LinkRow';
import { Row, RowGroup } from '@/components/Rows';
import { ProjectTile } from '@/components/ProjectTile';
import { SearchField } from '@/components/SearchField';
import { Badge } from '@/components/ui/badge';
import { Button } from '@/components/ui/button';
import { Dialog, DialogContent, DialogHeader, DialogTitle } from '@/components/ui/dialog';
import { LOCAL, shownHosts, type Host } from '../../../core/app/hosts.ts';
import { fold } from '../../../core/base/fold.ts';
import * as copy from '../../../core/copy/copy.generated.ts';
import { lastActiveOf, projectsStore, type Projects } from '../../../core/projects/projects.ts';
import { expand } from '../../../core/projects/workspace.ts';
import { timeWords } from '../../../core/preferences/time.ts';
import { FolderBrowser } from '../../new-session/FolderBrowser.tsx';
import { AddProject } from './AddProject.tsx';
import { ProjectIcon } from '../../projects/ProjectIcon.tsx';
import { useResource } from '../../useResource.ts';
import { usePreferences } from '../preference-rows.tsx';
import type { SettingsProps } from '../settings-props.ts';
import { ProjectScreen } from './ProjectScreen.tsx';
import { projectName, sizeWords } from './project-words.ts';

const locale = navigator.language;
const NEW = '+';

/** The projects of every host. The place of one is its folder, with its host after it when that is another machine. */
export function ProjectsPage(props: SettingsProps) {
  const { hosts, inside: [path, hostId = LOCAL] } = props;
  const shown = shownHosts(useSyncExternalStore(hosts.subscribe, hosts.state).hosts);
  const [typed, setTyped] = useState('');
  const chosen = shown.find(({ id }) => id === hostId);
  if (path !== undefined && path !== NEW && chosen) return <OneProject key={hostId + path} {...props} host={chosen} path={path} />;
  return (
    <>
      <SearchField label={copy.projectsSearch(locale)} query={typed} setQuery={setTyped} />
      {shown.map((host) => <HostProjects key={host.id} {...props} host={host} isOnly={shown.length === 1} words={fold(typed.trim())} startsAdding={path === NEW && host.id === LOCAL} />)}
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

function HostProjects({ host, isOnly, words, startsAdding, open, preferences }: SettingsProps & { host: Host; isOnly: boolean; words: string; startsAdding: boolean }) {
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
  const [asking, setAsking] = useState<'project' | 'folder' | undefined>(startsAdding ? 'project' : undefined);
  const shown = projects
    .filter((one) => fold([one.name, one.path, one.repo, ...(one.tags ?? [])].join('\n')).includes(words))
    .toSorted((a, b) => Number(b.pinned === true) - Number(a.pinned === true) || projectName(a).localeCompare(projectName(b), undefined, { sensitivity: 'base' }));
  const place = (path: string) => `projects/${encodeURIComponent(path)}${host.id === LOCAL ? '' : `/${encodeURIComponent(host.id)}`}`;
  const close = () => setAsking(undefined);
  const { status } = useSyncExternalStore(host.connection.subscribe, host.connection.state);
  const hostName = host.id === LOCAL ? copy.serversThisMac(locale) : (host.record?.name ?? host.id);
  if (status !== 'connected' && status !== 'connecting' && projects.length === 0) return (
    <RowGroup title={hostName}>
      <EmptyState icon={<ServerIcon />} title={copy.projectsHostProblemUnreachableTitle(locale)} line={copy.projectsHostProblemUnreachableLine(locale, { host: hostName })}><Button variant="secondary" size="sm" aria-label={copy.projectsHostProblemTryAgainLabel(locale, { host: hostName })} onClick={() => host.connection.again()}>{copy.projectsHostProblemTryAgain(locale)}</Button></EmptyState>
    </RowGroup>
  );
  return (
    <RowGroup title={<>{isOnly ? copy.projectsSheetProjects(locale) : hostName} {projects.length > 0 && <span className="font-normal text-muted-foreground">{copy.projectsHostCount(locale, { count: projects.length })}</span>}</>} action={<Button size="sm" variant="secondary" onClick={() => setAsking('project')}><PlusIcon />{copy.projectsAddProject(locale)}</Button>}>
      {projectsRefused && <p role="alert" className="px-4 py-3 text-sm text-destructive">{projectsRefused.message} {copy.projectsProblemsFooter(locale)}</p>}
      {clones.map(({ repo, state, progress, error }) => state !== 'alreadyProject' && (
        <Row key={repo} avatar={<ProjectTile path={repo} name={repo.split('/').at(-1)!} />} title={<>{repo.split('/').at(-1)}<Badge variant={state === 'failed' ? 'warning' : 'info'}>{state === 'failed' ? copy.projectsCloneFailed(locale) : copy.projectsCloning(locale)}</Badge></>} detail={state === 'failed' ? undefined : (progress ?? repo)} problem={state === 'failed' ? (error ?? repo) : undefined}>
          {state === 'failed' && <Button size="sm" variant="secondary" aria-label={copy.projectsDismissClone(locale, { repo })} onClick={() => void store.dismissClone(repo)}>{copy.projectsDismiss(locale)}</Button>}
        </Row>
      ))}
      {shown.map((project) => {
        const { path, repo, tags = [], pinned, hidden, status: found } = project;
        const name = <><span className="truncate">{projectName(project)}</span>{tags.map((tag) => <Badge key={tag} variant="secondary">{tag}</Badge>)}{hidden && <Badge variant="secondary">{copy.projectsHidden(locale)}</Badge>}{found === 'notFound' && <Badge variant="warning">{copy.projectsFolderNotFound(locale)}</Badge>}</>;
        return <LinkRow key={path} avatar={<ProjectIcon host={host} project={project} path={path} name={projectName(project)} />} title={name} detail={meta(path)} note={repo ? `${repo} · ${path}` : path} value={pinned && <PinIcon role="img" aria-label={copy.projectsPinned(locale)} className="size-3.5" />} open={() => open(place(path))} />;
      })}
      {shown.length === 0 && clones.length === 0 && <EmptyState icon={<FolderIcon />} title={projects.length === 0 ? (isOnly ? copy.projectsNoneYet(locale) : copy.projectsHostEmpty(locale)) : copy.projectsNothingMatches(locale)} line={projects.length === 0 ? (isOnly ? copy.projectsNoneYetLine(locale) : copy.projectsHostEmptyLine(locale)) : copy.projectsNothingMatchesLine(locale)} />}
      <Row title={copy.projectsClonesGoTo(locale)} detail={copy.projectsChangeHelp(locale)} note={info?.projectsFolder} problem={problems.folder?.message}><Button size="sm" variant="secondary" title={copy.projectsChangeHelp(locale)} onClick={() => setAsking('folder')}>{copy.projectsChange(locale)}</Button></Row>
      <Dialog open={asking !== undefined} onOpenChange={(isOpen) => isOpen || close()}>
        <DialogContent className="sm:max-w-xl">
          {asking === 'folder' && <><DialogHeader><DialogTitle>{copy.projectsClonesGoTo(locale)}</DialogTitle></DialogHeader><FolderBrowser host={host} from={info?.projectsFolder} pick={(folder) => void store.change('folder', 'setProjectsFolder', { folder }).then((done) => done && (close(), host.catalog.refresh()))} /></>}
          {asking === 'project' && <AddProject host={host} store={store} close={close} otherHost={host.id === LOCAL ? undefined : hostName} problem={problems.add ?? problems.new ?? Object.entries(problems).find(([key]) => key.startsWith('clone:'))?.[1]} />}
        </DialogContent>
      </Dialog>
    </RowGroup>
  );
}
