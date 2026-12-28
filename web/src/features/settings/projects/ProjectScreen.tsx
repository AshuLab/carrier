import { useEffect, useMemo, useState, useSyncExternalStore, type ReactNode } from 'react';
import { OTHER, useAsk } from '@/components/Ask';
import { ChoiceSelect } from '@/components/ChoiceSelect';
import { ServerIcon } from '@/components/icons';
import { Notice, Problem } from '@/components/Notice';
import { Row, RowGroup } from '@/components/Rows';
import { LinkRow } from '@/components/LinkRow';
import { LONG_LIST, SearchSelect } from '@/components/SearchSelect';
import { Button } from '@/components/ui/button';
import { Switch } from '@/components/ui/switch';
import type { ListedProject } from '../../../../../src/client/connection/protocol.ts';
import { LOCAL, type Host } from '../../../core/app/hosts.ts';
import * as copy from '../../../../../src/client/copy/copy.generated.ts';
import { canDeleteFolder, openSessionsOf, type Projects } from '../../../core/projects/projects.ts';
import { projectRefsStore } from '../../../core/projects/project-refs.ts';
import { expand } from '../../../core/projects/workspace.ts';
import { settingsStore } from '../../../core/settings/settings.ts';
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
import { ProjectDisk } from './ProjectDisk.tsx';
import { ProjectRefs } from './ProjectRefs.tsx';
import { categories } from './useProjectRefs.tsx';
import { blockerWords, problemOf, projectName } from './project-words.ts';

const locale = navigator.language;
type Props = SettingsProps & { host: Host; store: Projects; project: ListedProject };

const ACTIONS = 'actions';
const nameOf = ({ id, record }: Host) => (id === LOCAL ? copy.serversThisMac(locale) : (record?.name ?? id));

/** A project, or what is open in it: its commands, or its worktrees and branches of one kind. */
export function ProjectScreen(props: Props) {
  const { host, store, project, inside: [, , part], ask } = props;
  const { info } = useSyncExternalStore(host.catalog.subscribe, host.catalog.state);
  const { problems } = useSyncExternalStore(store.changes.subscribe, store.changes.state);
  const refs = useMemo(() => projectRefsStore(host.connection, project.path), [host, project.path]);
  const show = host.id === LOCAL ? (folder: string) => void ask('showFile', { path: expand(folder, info?.home ?? '') }).catch(() => {}) : undefined;
  const open = (inner: string) => props.open(`projects/${[project.path, host.id, inner].map(encodeURIComponent).join('/')}`);
  const category = categories.find((one) => one === part);
  const remote = host.id !== LOCAL && <Notice icon={<ServerIcon />}>{copy.projectsChangesOnHost(locale, { host: nameOf(host) })}</Notice>;
  if (part === ACTIONS) return <>{remote}<ProjectActions project={project} store={store} problem={problems.actions && problemOf(problems.actions)} /></>;
  if (category) return <>{remote}<ProjectRefs {...{ host, store, project, refs, show, category }} preferences={props.preferences} /></>;
  return <ProjectPage remote={remote} {...props} openPart={open} show={show} disk={project.isGit && project.status === 'ok' && <ProjectDisk {...{ host, store, project, refs, show, open }} preferences={props.preferences} />} />;
}

type PageProps = Props & { /** Whose project it is, on another machine. */ remote: ReactNode; openPart(part: string): void; show?(folder: string): void; disk: ReactNode };
/** How a project looks, where it is, what its sessions start with, what it takes and whether Fleet watches it. */
function ProjectPage({ remote, openPart, show, disk, ...props }: PageProps) {
  const { host, store, project, open, where } = props;
  const { path } = project;
  const { problems } = useSyncExternalStore(store.changes.subscribe, store.changes.state);
  const { sessions } = useSyncExternalStore(host.sessions.subscribe, host.sessions.state);
  const { info } = useSyncExternalStore(host.catalog.subscribe, host.catalog.state);
  const question = useAsk();
  const [isDeleting, setDeleting] = useState(false);
  const name = projectName(project);
  const hostName = nameOf(host);
  useScreenTitle(name, hostName);
  const problem = (key: string) => problems[key] && problemOf(problems[key]);
  const leave = (done: unknown) => void (done !== undefined && open('projects'));
  const { status } = useSyncExternalStore(host.connection.subscribe, host.connection.state);
  const isDown = status !== 'connected' && status !== 'connecting';
  const isGone = project.status === 'notFound';
  const move = (folder: string) => store.move(path, folder).then(leave);
  const startHere = () => {
    void host.newSession.chooseFolder(path);
    where.chooseHost(host.id);
  };
  const deleteFolder = async () => {
    const refuse = (blockers: string[]) => question({ title: copy.projectsCannotDeleteYet(locale, { name }), detail: copy.projectsDeleteBlocked(locale, { blockers: blockers.join('\n') }) });
    const busy = openSessionsOf(sessions, path, info?.home ?? '');
    if (busy.length > 0) return void refuse(busy.map((one) => copy.projectsDeleteSessionOpen(locale, { name: titleOf(one) })));
    setDeleting(true);
    const answer = await store.deleteFolder(path);
    setDeleting(false);
    if (answer?.deleted === false) void refuse(answer.blockers.map(blockerWords));
    else leave(answer);
  };
  const remove = async () => {
    const offersDisk = canDeleteFolder(project) && project.status === 'ok';
    const said = await question(offersDisk
      ? { title: copy.projectsRemoveDialog(locale, { name }), detail: copy.projectsRemoveDialogMessage(locale, { words: copy.projectsRemovalWords(locale), delete: copy.projectsDeleteOnDisk(locale, { path, host: hostName }) }), action: copy.projectsRemoveFromCarrier(locale), other: copy.projectsAlsoDelete(locale), destructive: true }
      : { title: copy.projectsRemoveQuestion(locale, { name }), detail: copy.projectsRemovalWords(locale), action: copy.projectsRemoveFromCarrier(locale), destructive: true });
    if (said === OTHER) return deleteFolder();
    if (said !== undefined) leave(await store.change('remove', 'removeProject', { path }));
  };
  return (
    <>
      {isDown && <Problem action={host.id !== LOCAL && <Button size="xs" variant="secondary" onClick={() => open(`hosts/${encodeURIComponent(host.id)}`)}>{copy.projectsDetailViewHost(locale)}</Button>}>{copy.projectsDetailHostDown(locale, { host: hostName })}</Problem>}
      {isDown || remote}
      {isGone && isDown === false && <Notice action={<Locate {...{ host, name, move }} />}>{copy.projectsDetailFolderGone(locale, { host: hostName })}</Notice>}
      <ProjectHero {...props} {...{ hostName, problem }} status={status === 'connected' ? 'good' : isDown ? 'bad' : 'quiet'} start={isGone || isDown ? undefined : startHere} />
      <ProjectFolder project={project} problem={problem(path)} show={show && isGone === false ? () => show(path) : undefined} />
      <div inert={isGone} className={isGone ? 'opacity-55' : undefined}><Defaults {...props} problem={problem} openActions={() => openPart(ACTIONS)} /></div>
      {disk}
      <Watched {...props} />
      <RowGroup title={copy.projectsRemoveGroup(locale)}>
        <Row title={copy.projectsRemoveFromCarrier(locale)} detail={canDeleteFolder(project) ? copy.projectsRemoveDetailDisk(locale, { name }) : copy.projectsRemoveDetail(locale)} problem={problem('remove')}>
          <Button size="sm" variant="destructive" disabled={isDeleting} onClick={() => void remove()}>{copy.projectsRemoveEllipsis(locale)}</Button>
        </Row>
      </RowGroup>
    </>
  );
}

/** What a session of this project starts with, over what every session does. */
function Defaults({ host, store, project, problem, openActions }: Props & { problem(key: string): string | undefined; openActions(): void }) {
  const { path, defaults = {}, isGit, actions = [], status } = project;
  const branches = useBranches(host, path, isGit && status === 'ok');
  const { offers } = useSyncExternalStore(host.catalog.subscribe, host.catalog.state);
  const options = useAgentOptions(host.connection, defaults.agent);
  const valuesOf = (id: string) => options.find((option) => option.id === id)?.values ?? [];
  const Branch = branches.length > LONG_LIST ? SearchSelect : ChoiceSelect<string>;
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
          <Row title={copy.projectsBaseBranch(locale)} detail={copy.projectsBaseBranchDetail(locale)} problem={problem('baseBranch')}><Branch label={copy.projectsBaseBranch(locale)} value={defaults.baseBranch ?? ''} choices={[{ value: '', words: copy.projectsDefaultBranch(locale) }, ...branches.map((name) => ({ value: name, words: name }))]} choose={(branch) => change('baseBranch', { baseBranch: branch || null })} /></Row>
        </>
      )}
      <LinkRow title={copy.projectsActionsTitle(locale)} detail={copy.projectsActionsDetail(locale)} value={copy.projectsActionsSummary(locale, { count: actions.length })} open={openActions} />
    </RowGroup>
  );
}

/** The branches of its folder, each once; none while the host has not said them. */
function useBranches({ connection }: Host, folder: string, isRepository: boolean) {
  const [branches, setBranches] = useState<string[]>([]);
  useEffect(() => {
    if (isRepository) connection.ask('workspace', { folder }).then((info) => setBranches([...new Set(info.branches.map(({ name, remote }) => (remote ? name.replace(/^origin\//, '') : name)))]), () => {}); // the saved one stays
  }, [connection, folder, isRepository]);
  return branches;
}

function Watched({ host, project: { repo }, open }: Props) {
  const settings = useMemo(() => settingsStore(host.connection), [host]);
  const question = useAsk();
  const { value } = useResource(settings.watched);
  const { saving, problems } = useSyncExternalStore(settings.changes.subscribe, settings.changes.state);
  const isWatched = repo != null && value?.repos?.includes(repo) === true;
  const detail = repo == null ? copy.projectsWatchNoOrigin(locale) : value?.repos === null ? copy.fleetNotSetUpTitle(locale) : isWatched ? copy.settingsPageWatchingDetail(locale) : value?.engineRunning ? copy.projectsWatchOff(locale, { repo }) : copy.projectsWatchOffStopped(locale, { repo });
  const change = async (on: boolean) => {
    if (on === false && (await question({ title: copy.projectsStopWatchingQuestion(locale, { repo: repo! }), action: copy.projectsStopWatching(locale), destructive: true })) === undefined) return;
    void settings.change('watch', on ? 'watchProject' : 'unwatchProject', { repo: repo! });
  };
  return (
    <RowGroup title={copy.projectsWatchingGroup(locale)}>
      <Row htmlFor="project-watched" isOff={repo == null} title={copy.projectsLetWatch(locale)} detail={detail} problem={problems.watch?.message}>
        {isWatched && host.id === LOCAL && <Button size="sm" variant="ghost" onClick={() => open(`watching/${encodeURIComponent(repo)}`)}>{copy.watchingRolesPage(locale)}</Button>}
        <Switch id="project-watched" disabled={repo == null || value === undefined || value.repos === null || saving.includes('watch')} checked={isWatched} onCheckedChange={(on) => void change(on)} />
      </Row>
    </RowGroup>
  );
}
