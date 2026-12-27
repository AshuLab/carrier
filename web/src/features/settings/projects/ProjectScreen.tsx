import { PinIcon, XIcon } from '@/components/icons';
import { useRef, useState, useSyncExternalStore } from 'react';
import { useAsk } from '@/components/Ask';
import { ChoiceSelect } from '@/components/ChoiceSelect';
import { colorMark, iconMark } from '@/components/mark-choices';
import { Row, RowGroup } from '@/components/Rows';
import { SaveField } from '@/components/SaveField';
import { Badge } from '@/components/ui/badge';
import { Button } from '@/components/ui/button';
import { Dialog, DialogContent, DialogHeader, DialogTitle } from '@/components/ui/dialog';
import { Input } from '@/components/ui/input';
import { Switch } from '@/components/ui/switch';
import type { ListedProject } from '../../../connection/protocol.ts';
import { LOCAL, type Host } from '../../../core/app/hosts.ts';
import * as copy from '../../../core/copy/copy.generated.ts';
import { canDeleteFolder, openSessionsOf, type Projects } from '../../../core/projects/projects.ts';
import { expand } from '../../../core/projects/workspace.ts';
import { iconOf } from '../../../platform/project-icon.ts';
import { FolderList } from '../../new-session/place-lists.tsx';
import { ProjectIcon } from '../../projects/ProjectIcon.tsx';
import { titleOf } from '../../sessions/session-words.ts';
import { useResource } from '../../useResource.ts';
import { ModelChoice } from '../ModelChoice.tsx';
import type { SettingsProps } from '../settings-props.ts';
import { useAgentOptions } from '../../useAgentOptions.ts';
import { ProjectActions } from './ProjectActions.tsx';
import { ProjectRefs } from './ProjectRefs.tsx';
import { markWords, problemOf, projectName } from './project-words.ts';

const locale = navigator.language;
const colors = ['red', 'orange', 'yellow', 'green', 'teal', 'blue', 'purple', 'pink'] as const;
type Props = SettingsProps & { host: Host; store: Projects; project: ListedProject };

/** A project: how it looks, what its sessions start with, its commands, its folder and its branches. */
export function ProjectScreen(props: Props) {
  const { host, store, project, open, ask } = props;
  const { path } = project;
  const { problems } = useSyncExternalStore(store.changes.subscribe, store.changes.state);
  const { sessions } = useSyncExternalStore(host.sessions.subscribe, host.sessions.state);
  const { info } = useSyncExternalStore(host.catalog.subscribe, host.catalog.state);
  const question = useAsk();
  const [isMoving, setMoving] = useState(false);
  const [isDeleting, setDeleting] = useState(false);
  const picture = useRef<HTMLInputElement>(null);
  const [iconProblem, setIconProblem] = useState<string>();
  const name = projectName(project);
  const problem = (key: string) => problems[key] && problemOf(problems[key]);
  const leave = (done: unknown) => void (done !== undefined && open('projects'));
  const remove = async () => {
    const said = await question({ title: copy.projectsRemoveQuestion(locale, { name }), detail: copy.projectsRemovalWords(locale), action: copy.projectsRemoveFromCarrier(locale), destructive: true });
    if (said !== undefined) leave(await store.change('remove', 'removeProject', { path }));
  };
  const deleteFolder = async () => {
    const busy = openSessionsOf(sessions, path, info?.home ?? '');
    const said = await question({
      title: copy.projectsRemoveDialog(locale, { name }), action: copy.projectsAlsoDelete(locale), destructive: true,
      detail: [copy.projectsDeleteOnDisk(locale, { path }), ...busy.map((one) => copy.projectsDeleteSessionOpen(locale, { name: titleOf(one) }))].join('\n'),
    });
    if (said === undefined) return;
    setDeleting(true);
    leave(await store.deleteFolder(path));
    setDeleting(false);
  };
  const choosePicture = async (file: File | undefined) => {
    setIconProblem(undefined);
    if (file === undefined) return;
    try {
      await store.change('icon', 'setProjectIconImage', { path, ...(await iconOf(file)) });
    } catch (error) {
      setIconProblem((error as Error).message === 'tooDetailed' ? copy.projectsImageTooDetailed(locale) : copy.projectsImageUnreadable(locale));
    }
  };
  const { icon, tags = [] } = project;
  return (
    <>
      <RowGroup title={name} action={<Button size="sm" variant="outline" aria-pressed={project.pinned === true} onClick={() => void store.change('pin', 'updateProject', { path, pinned: project.pinned !== true })}><PinIcon />{project.pinned ? copy.projectsUnpinHelp(locale) : copy.projectsPinHelp(locale)}</Button>}>
        <Row title={copy.projectsName(locale)} problem={problem('name')}><SaveField label={copy.projectsName(locale)} className="w-56" value={project.name ?? ''} placeholder={name} save={(next) => void store.change('name', 'updateProject', { path, name: next.trim() || null })} /></Row>
        <Row title={copy.projectsMark(locale)} detail={icon?.image ? copy.projectsIconCustom(locale) : undefined} problem={iconProblem ?? problem('icon')}>
          <ProjectIcon host={host} project={project} path={path} name={name} />
          <ChoiceSelect label={copy.projectsMark(locale)} value={icon?.mark ?? ''} choices={[{ value: '', words: copy.rolesInitials(locale) }, ...Object.entries(markWords).map(([value, words]) => ({ value, words, mark: iconMark(value) }))]} choose={(mark) => void store.change('icon', 'updateProjectIcon', { path, changes: { mark: mark || null } })} />
          <ChoiceSelect label={copy.projectsColor(locale)} value={icon?.color ?? ''} choices={[{ value: '', words: copy.projectsIconAutoColor(locale) }, ...colors.map((which) => ({ value: which as string, words: copy.providersColorName(locale, { which }), mark: colorMark(which) }))]} choose={(color) => void store.change('icon', 'updateProjectIcon', { path, changes: { color: color || null } })} />
          <input ref={picture} type="file" accept="image/*" hidden onChange={({ target }) => {
            void choosePicture(target.files?.[0]);
            target.value = '';
          }} />
          <Button size="sm" variant="outline" onClick={() => picture.current?.click()}>{copy.projectsChooseImage(locale)}</Button>
          {icon && <Button size="sm" variant="ghost" onClick={() => void store.change('icon', 'updateProjectIcon', { path, changes: { color: null, mark: null, image: null } })}>{copy.projectsReset(locale)}</Button>}
        </Row>
        <Row title={copy.projectsAddTag(locale)} problem={problem('tags')} below={tags.length > 0 && <div className="flex flex-wrap gap-1.5">{tags.map((tag) => <Badge key={tag} variant="secondary">{tag}<Button variant="ghost" size="icon-xs" className="-mr-1 size-4" aria-label={copy.projectsRemoveTagLabel(locale, { tag })} onClick={() => void store.change('tags', 'updateProjectTags', { path, add: [], remove: [tag] })}><XIcon /></Button></Badge>)}</div>}>
          <form onSubmit={(event) => {
            event.preventDefault();
            const form = event.currentTarget;
            const tag = String(new FormData(form).get('tag')).trim().toLowerCase();
            if (tag !== '') void store.change('tags', 'updateProjectTags', { path, add: [tag], remove: [] }).then((done) => done && form.reset());
          }}><Input name="tag" aria-label={copy.projectsAddTag(locale)} className="w-40" maxLength={40} /></form>
        </Row>
        <Row htmlFor="project-hidden" title={copy.projectsHidden(locale)} problem={problem('hidden')}><Switch id="project-hidden" checked={project.hidden === true} onCheckedChange={(hidden) => void store.change('hidden', 'updateProject', { path, hidden })} /></Row>
      </RowGroup>
      <Defaults {...props} problem={problem} />
      <ProjectActions project={project} store={store} problem={problem('actions')} />
      {host.id === LOCAL && project.repo && <Watched {...props} repo={project.repo} />}
      <RowGroup title={copy.projectsFolder(locale)}>
        <Row title={copy.projectsFolder(locale)} detail={<span className="font-mono">{path}</span>} problem={project.status === 'notFound' ? copy.projectsFolderNotFound(locale) : problem(path)}>
          {host.id === LOCAL && project.status === 'ok' && <Button size="sm" variant="outline" onClick={() => void ask('showFile', { path: expand(path, info?.home ?? '') }).catch(() => {})}>{copy.watchingReveal(locale)}</Button>}
          <Button size="sm" variant="outline" onClick={() => setMoving(true)}>{copy.projectsLocate(locale)}</Button>
        </Row>
        {project.repo && <Row title={copy.projectsGitHub(locale)} detail={project.repo}><Button size="sm" variant="outline" nativeButton={false} render={<a href={`https://github.com/${project.repo}`} target="_blank" rel="noreferrer noopener" />}>{copy.projectsOpenGitHub(locale)}</Button></Row>}
      </RowGroup>
      {project.isGit && project.status === 'ok' && <ProjectRefs host={host} store={store} project={project} preferences={props.preferences} show={host.id === LOCAL ? (folder) => void ask('showFile', { path: folder }).catch(() => {}) : undefined} />}
      <RowGroup>
        <Row title={copy.projectsRemove(locale)} detail={canDeleteFolder(project) ? copy.projectsRemoveDetailDisk(locale, { name }) : copy.projectsRemoveDetail(locale)} problem={problem('remove')}>
          <Button size="sm" variant="outline" onClick={() => void remove()}>{copy.projectsRemoveEllipsis(locale)}</Button>
          {canDeleteFolder(project) && project.status === 'ok' && <Button size="sm" variant="destructive" disabled={isDeleting} onClick={() => void deleteFolder()}>{copy.projectsAlsoDelete(locale)}</Button>}
        </Row>
      </RowGroup>
      <Dialog open={isMoving} onOpenChange={setMoving}>
        <DialogContent className="sm:max-w-xl">
          <DialogHeader><DialogTitle>{copy.projectsLocateMessage(locale, { name })}</DialogTitle></DialogHeader>
          <FolderList host={host} pick={(folder) => void store.move(path, folder).then((moved) => {
            setMoving(false);
            leave(moved);
          })} />
        </DialogContent>
      </Dialog>
    </>
  );
}

/** What opens a file takes a whole path, and a project can be kept from the home folder. */

/** What a session of this project starts with, over what every session does. */
function Defaults({ host, store, project: { path, defaults = {}, isGit }, problem }: Props & { problem(key: string): string | undefined }) {
  const { offers } = useSyncExternalStore(host.catalog.subscribe, host.catalog.state);
  const options = useAgentOptions(host.connection, defaults.agent);
  const valuesOf = (id: string) => options.find((option) => option.id === id)?.values ?? [];
  type Changes = Parameters<typeof store.change<'updateProjectDefaults'>>[2]['changes'];
  const change = (key: string, changes: Changes) => void store.change(key, 'updateProjectDefaults', { path, changes });
  const same = copy.projectsSameAsEverywhere(locale);
  return (
    <RowGroup title={copy.projectsNewSessionsHere(locale)} note={copy.projectsFollowsSessionsDetail(locale)}>
      <Row title={copy.projectsStartsWith(locale)} detail={copy.projectsStartsWithDetail(locale)} problem={problem('starts')}>
        <ModelChoice label={copy.projectsStartsWith(locale)} value={defaults} agents={(offers?.agents ?? []).map(({ name, found }) => ({ value: name, words: name, disabled: !found }))} models={valuesOf('model')} efforts={valuesOf('effort').map(({ id }) => id)} noAgent={same} noModel={copy.projectsDefault(locale)} noEffort={copy.projectsDefault(locale)} choose={({ agent, model, effort }) => change('starts', { agent: agent ?? null, model: model ?? null, effort: effort ?? null })} />
      </Row>
      {isGit && (
        <>
          <Row title={copy.projectsWorkIn(locale)} detail={copy.projectsWorkInDetail(locale)} problem={problem('workIn')}><ChoiceSelect label={copy.projectsWorkIn(locale)} value={defaults.workIn ?? ''} choices={[{ value: '', words: same }, { value: 'baseFolder', words: copy.projectsWorkInBaseFolder(locale) }, { value: 'worktree', words: copy.projectsWorkInNewWorktree(locale) }]} choose={(next) => change('workIn', { workIn: next || null })} /></Row>
          <Row title={copy.projectsBaseBranch(locale)} detail={copy.projectsBaseBranchDetail(locale)} problem={problem('baseBranch')}><SaveField label={copy.projectsBaseBranch(locale)} className="w-48" placeholder={copy.projectsDefaultBranch(locale)} value={defaults.baseBranch ?? ''} save={(branch) => change('baseBranch', { baseBranch: branch.trim() || null })} /></Row>
        </>
      )}
    </RowGroup>
  );
}

function Watched({ settings, repo, open }: Props & { repo: string }) {
  const { value } = useResource(settings.watched);
  const { saving, problems } = useSyncExternalStore(settings.changes.subscribe, settings.changes.state);
  const isWatched = value?.repos?.includes(repo) === true;
  const detail = value?.repos === null ? copy.fleetNotSetUpTitle(locale) : isWatched ? copy.settingsPageWatchingDetail(locale) : value?.engineRunning ? copy.projectsWatchOff(locale, { repo }) : copy.projectsWatchOffStopped(locale, { repo });
  return (
    <RowGroup title={copy.settingsGroupFleet(locale)}>
      <Row htmlFor="project-watched" title={copy.projectsLetWatch(locale)} detail={detail} problem={problems.watch?.message}>
        {isWatched && <Button size="sm" variant="ghost" onClick={() => open(`watching/${encodeURIComponent(repo)}`)}>{copy.watchingRolesPage(locale)}</Button>}
        <Switch id="project-watched" disabled={value === undefined || value.repos === null || saving.includes('watch')} checked={isWatched} onCheckedChange={(on) => void settings.change('watch', on ? 'watchProject' : 'unwatchProject', { repo })} />
      </Row>
    </RowGroup>
  );
}
