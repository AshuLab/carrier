import { useState, useSyncExternalStore } from 'react';
import { useAsk } from '@/components/Ask';
import { ChoiceSelect } from '@/components/ChoiceSelect';
import { Notice, Problem } from '@/components/Notice';
import { Row, RowGroup } from '@/components/Rows';
import { SaveField } from '@/components/SaveField';
import { Button } from '@/components/ui/button';
import { Switch } from '@/components/ui/switch';
import type { ListedProject } from '../../../connection/protocol.ts';
import { LOCAL, type Host } from '../../../core/app/hosts.ts';
import * as copy from '../../../core/copy/copy.generated.ts';
import { canDeleteFolder, openSessionsOf, type Projects } from '../../../core/projects/projects.ts';
import { expand } from '../../../core/projects/workspace.ts';
import { titleOf } from '../../sessions/session-words.ts';
import { useResource } from '../../useResource.ts';
import { agentChoices } from '../agent-choices.tsx';
import { ModelChoice } from '../ModelChoice.tsx';
import { useScreenTitle } from '../screen-title.ts';
import type { SettingsProps } from '../settings-props.ts';
import { useAgentOptions } from '../../useAgentOptions.ts';
import { Locate, ProjectFolder } from './ProjectFolder.tsx';
import { ProjectHero } from './ProjectHero.tsx';
import { ProjectActions } from './ProjectActions.tsx';
import { ProjectRefs } from './ProjectRefs.tsx';
import { problemOf, projectName } from './project-words.ts';

const locale = navigator.language;
type Props = SettingsProps & { host: Host; store: Projects; project: ListedProject };

/** A project: how it looks, what its sessions start with, its commands, its folder and its branches. */
export function ProjectScreen(props: Props) {
  const { host, store, project, open, ask, where } = props;
  const { path } = project;
  const { problems } = useSyncExternalStore(store.changes.subscribe, store.changes.state);
  const { sessions } = useSyncExternalStore(host.sessions.subscribe, host.sessions.state);
  const { info } = useSyncExternalStore(host.catalog.subscribe, host.catalog.state);
  const question = useAsk();
  const [isDeleting, setDeleting] = useState(false);
  const name = projectName(project);
  useScreenTitle(name, host.id === LOCAL ? copy.serversThisMac(locale) : (host.record?.name ?? host.id));
  const problem = (key: string) => problems[key] && problemOf(problems[key]);
  const leave = (done: unknown) => void (done !== undefined && open('projects'));
  const { status } = useSyncExternalStore(host.connection.subscribe, host.connection.state);
  const isDown = status !== 'connected' && status !== 'connecting';
  const isGone = project.status === 'notFound';
  const hostName = host.id === LOCAL ? copy.serversThisMac(locale) : (host.record?.name ?? host.id);
  const move = (folder: string) => store.move(path, folder).then(leave);
  const startHere = () => {
    void host.newSession.chooseFolder(path);
    where.chooseHost(host.id);
  };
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
  return (
    <>
      {isDown && <Problem action={host.id !== LOCAL && <Button size="xs" variant="secondary" onClick={() => open(`hosts/${encodeURIComponent(host.id)}`)}>{copy.projectsDetailViewHost(locale)}</Button>}>{copy.projectsDetailHostDown(locale, { host: hostName })}</Problem>}
      {isGone && isDown === false && <Notice action={<Locate {...{ host, name, move }} />}>{copy.projectsDetailFolderGone(locale, { host: hostName })}</Notice>}
      <ProjectHero {...props} {...{ hostName, problem }} status={status === 'connected' ? 'good' : isDown ? 'bad' : 'quiet'} start={isGone || isDown ? undefined : startHere} />
      <ProjectFolder host={host} project={project} problem={problem(path)} show={host.id === LOCAL && isGone === false ? () => void ask('showFile', { path: expand(path, info?.home ?? '') }).catch(() => {}) : undefined} move={move} />
      <Defaults {...props} problem={problem} />
      <ProjectActions project={project} store={store} problem={problem('actions')} />
      {project.isGit && project.status === 'ok' && <ProjectRefs host={host} store={store} project={project} preferences={props.preferences} show={host.id === LOCAL ? (folder) => void ask('showFile', { path: folder }).catch(() => {}) : undefined} />}
      {host.id === LOCAL && project.repo && <Watched {...props} repo={project.repo} />}
      <RowGroup title={copy.projectsRemoveGroup(locale)}>
        <Row title={copy.projectsRemoveFromCarrier(locale)} detail={canDeleteFolder(project) ? copy.projectsRemoveDetailDisk(locale, { name }) : copy.projectsRemoveDetail(locale)} problem={problem('remove')}>
          <Button size="sm" variant="destructive" onClick={() => void remove()}>{copy.projectsRemoveEllipsis(locale)}</Button>
          {canDeleteFolder(project) && project.status === 'ok' && <Button size="sm" variant="destructive" disabled={isDeleting} onClick={() => void deleteFolder()}>{copy.projectsAlsoDelete(locale)}</Button>}
        </Row>
      </RowGroup>
    </>
  );
}

/** What a session of this project starts with, over what every session does. */
function Defaults({ host, store, project, problem }: Props & { problem(key: string): string | undefined }) {
  const { path, defaults = {}, isGit } = project;
  const { offers } = useSyncExternalStore(host.catalog.subscribe, host.catalog.state);
  const options = useAgentOptions(host.connection, defaults.agent);
  const valuesOf = (id: string) => options.find((option) => option.id === id)?.values ?? [];
  type Changes = Parameters<typeof store.change<'updateProjectDefaults'>>[2]['changes'];
  const change = (key: string, changes: Changes) => void store.change(key, 'updateProjectDefaults', { path, changes });
  const same = copy.projectsSameAsEverywhere(locale);
  return (
    <RowGroup title={copy.projectsNewSessionsHere(locale)} note={copy.projectsFollowsSessionsDetail(locale)}>
      <Row htmlFor="project-hidden" title={copy.projectsOffer(locale)} detail={copy.projectsOfferDetail(locale, { name: projectName(project) })} problem={problem('hidden')}><Switch id="project-hidden" checked={project.hidden !== true} onCheckedChange={(isOffered) => void store.change('hidden', 'updateProject', { path, hidden: isOffered === false })} /></Row>
      <Row title={copy.projectsStartsWith(locale)} detail={copy.projectsStartsWithDetail(locale)} problem={problem('starts')}>
        <ModelChoice label={copy.projectsStartsWith(locale)} value={defaults} agents={agentChoices(offers)} models={valuesOf('model')} efforts={valuesOf('effort').map(({ id }) => id)} noAgent={same} noModel={copy.projectsDefault(locale)} noEffort={copy.projectsDefault(locale)} choose={({ agent, model, effort }) => change('starts', { agent: agent ?? null, model: model ?? null, effort: effort ?? null })} />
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
    <RowGroup title={copy.projectsWatchingGroup(locale)}>
      <Row htmlFor="project-watched" title={copy.projectsLetWatch(locale)} detail={detail} problem={problems.watch?.message}>
        {isWatched && <Button size="sm" variant="ghost" onClick={() => open(`watching/${encodeURIComponent(repo)}`)}>{copy.watchingRolesPage(locale)}</Button>}
        <Switch id="project-watched" disabled={value === undefined || value.repos === null || saving.includes('watch')} checked={isWatched} onCheckedChange={(on) => void settings.change('watch', on ? 'watchProject' : 'unwatchProject', { repo })} />
      </Row>
    </RowGroup>
  );
}
