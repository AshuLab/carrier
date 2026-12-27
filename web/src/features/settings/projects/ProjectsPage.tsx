import { FolderIcon, PinIcon, PlusIcon, XIcon } from '@/components/icons';
import { useEffect, useMemo, useState, useSyncExternalStore } from 'react';
import { EmptyState } from '@/components/EmptyState';
import { LinkRow } from '@/components/LinkRow';
import { Row, RowGroup } from '@/components/Rows';
import { Badge } from '@/components/ui/badge';
import { Button } from '@/components/ui/button';
import { Dialog, DialogContent, DialogHeader, DialogTitle } from '@/components/ui/dialog';
import { Input } from '@/components/ui/input';
import { Spinner } from '@/components/ui/spinner';
import { Tabs, TabsContent, TabsList, TabsTrigger } from '@/components/ui/tabs';
import { LOCAL, shownHosts, type Host } from '../../../core/app/hosts.ts';
import { fold } from '../../../core/base/fold.ts';
import * as copy from '../../../core/copy/copy.generated.ts';
import { lastActiveOf, projectsStore, type Projects } from '../../../core/projects/projects.ts';
import { expand } from '../../../core/projects/workspace.ts';
import { timeWords } from '../../../core/preferences/time.ts';
import { FolderList, GitHubList, NewProject } from '../../new-session/place-lists.tsx';
import { ProjectIcon } from '../../projects/ProjectIcon.tsx';
import { useResource } from '../../useResource.ts';
import { usePreferences } from '../preference-rows.tsx';
import type { SettingsProps } from '../settings-props.ts';
import { ProjectScreen } from './ProjectScreen.tsx';
import { projectName, problemOf, sizeWords } from './project-words.ts';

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
      <Input type="search" aria-label={copy.projectsSearch(locale)} placeholder={copy.projectsSearch(locale)} value={typed} onChange={({ target }) => setTyped(target.value)} />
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
  return (
    <RowGroup title={isOnly ? copy.projectsSheetProjects(locale) : (host.record?.name ?? copy.serversThisMac(locale))} action={<Button size="sm" variant="outline" onClick={() => setAsking('project')}><PlusIcon />{copy.projectsAddProject(locale)}</Button>}>
      {projectsRefused && <p role="alert" className="px-4 py-3 text-sm text-destructive">{projectsRefused.message} {copy.projectsProblemsFooter(locale)}</p>}
      {clones.map(({ repo, state, progress, error }) => state !== 'alreadyProject' && (
        <Row key={repo} icon={state === 'failed' ? <XIcon /> : <Spinner />} title={repo} detail={state === 'failed' ? undefined : (progress ?? copy.projectsCloning(locale))} problem={state === 'failed' ? (error ?? copy.projectsCloneFailed(locale)) : undefined}>
          {state === 'failed' && <Button size="sm" variant="outline" aria-label={copy.projectsDismissClone(locale, { repo })} onClick={() => void store.dismissClone(repo)}>{copy.projectsDismiss(locale)}</Button>}
        </Row>
      ))}
      {shown.map((project) => {
        const chips = [...(project.tags ?? []).slice(0, 3).map((tag) => <Badge key={tag} variant="secondary">{tag}</Badge>), project.hidden && <Badge key="hidden" variant="outline">{copy.projectsHidden(locale)}</Badge>, project.status === 'notFound' && <Badge key="gone" variant="destructive">{copy.projectsFolderNotFound(locale)}</Badge>, project.pinned && <PinIcon key="pin" aria-label={copy.projectsPinned(locale)} className="size-3.5" />];
        return <LinkRow key={project.path} icon={<ProjectIcon host={host} project={project} path={project.path} name={projectName(project)} />} title={projectName(project)} detail={<>{project.repo ? `${project.repo} · ${project.path}` : project.path}<br />{meta(project.path)}</>} value={<>{chips}</>} open={() => open(place(project.path))} />;
      })}
      {shown.length === 0 && clones.length === 0 && <EmptyState icon={<FolderIcon />} title={projects.length === 0 ? copy.projectsNoneYet(locale) : copy.projectsNothingMatches(locale)} line={projects.length === 0 ? copy.projectsNoneYetLine(locale) : copy.projectsNothingMatchesLine(locale)} />}
      <Row title={copy.projectsClonesGoTo(locale)} detail={info?.projectsFolder} problem={problems.folder?.message}><Button size="sm" variant="outline" title={copy.projectsChangeHelp(locale)} onClick={() => setAsking('folder')}>{copy.projectsChange(locale)}</Button></Row>
      <Dialog open={asking !== undefined} onOpenChange={(isOpen) => isOpen || close()}>
        <DialogContent className="sm:max-w-xl">
          {asking === 'folder' && <><DialogHeader><DialogTitle>{copy.projectsClonesGoTo(locale)}</DialogTitle></DialogHeader><FolderList host={host} pick={(folder) => void store.change('folder', 'setProjectsFolder', { folder }).then((done) => done && (close(), host.catalog.refresh()))} /></>}
          {asking === 'project' && <AddProject host={host} store={store} close={close} problem={problems.add ?? problems.new} />}
        </DialogContent>
      </Dialog>
    </RowGroup>
  );
}

function AddProject({ host, store, close, problem }: { host: Host; store: Projects; close(): void; problem?: Error }) {
  const done = (made: Promise<unknown>) => void made.then((answer) => answer !== undefined && close());
  return (
    <>
      <DialogHeader><DialogTitle>{copy.projectsSheetTitleSettings(locale)}</DialogTitle></DialogHeader>
      {problem && <p role="alert" className="text-sm text-destructive">{problemOf(problem)}</p>}
      <Tabs defaultValue="folder">
        <TabsList>
          <TabsTrigger value="folder">{copy.projectsOpenFolderTitle(locale)}</TabsTrigger>
          <TabsTrigger value="github">{copy.projectsGitHub(locale)}</TabsTrigger>
          <TabsTrigger value="new">{copy.projectsNewTitle(locale)}</TabsTrigger>
        </TabsList>
        <TabsContent value="folder"><FolderList host={host} words={copy.projectsSheetAdd(locale)} pick={(folder) => done(store.add(folder))} /></TabsContent>
        <TabsContent value="github"><GitHubList host={host} pick={(repo) => done(store.clone(repo))} /></TabsContent>
        <TabsContent value="new"><NewProject host={host} pick={(name) => done(store.create(name))} /></TabsContent>
      </Tabs>
    </>
  );
}
