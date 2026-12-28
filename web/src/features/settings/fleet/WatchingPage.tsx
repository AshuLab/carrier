import { InboxIcon, PlusIcon } from '@/components/icons';
import { useState, useSyncExternalStore } from 'react';
import { EmptyState } from '@/components/EmptyState';
import { LinkRow } from '@/components/LinkRow';
import { RowGroup } from '@/components/Rows';
import { SearchField } from '@/components/SearchField';
import { Badge } from '@/components/ui/badge';
import { Button } from '@/components/ui/button';
import { Dialog, DialogContent, DialogHeader, DialogTitle } from '@/components/ui/dialog';
import { LOCAL } from '../../../core/app/hosts.ts';
import { fold } from '../../../../../src/client/base/fold.ts';
import * as copy from '../../../../../src/client/copy/copy.generated.ts';
import { repoExtras, type FleetConfig } from '../../../core/settings/roles.ts';
import { ProjectIcon } from '../../projects/ProjectIcon.tsx';
import { projectName } from '../projects/project-words.ts';
import { HeaderActions } from '../header-actions.tsx';
import type { SettingsProps } from '../settings-props.ts';
import { FleetSettings, useProblem } from './FleetSettings.tsx';
import { RepoRoleScreen } from './RepoRoleScreen.tsx';
import { CheckNow } from './CheckNow.tsx';
import { epicCounts, lastCheck } from './watching-words.ts';
import { RepoScreen } from './RepoScreen.tsx';

const locale = navigator.language;

export const WatchingPage = (props: SettingsProps) => <FleetSettings {...props}>{(config) => <Repos {...props} config={config} />}</FleetSettings>;

function Repos(props: SettingsProps & { config: FleetConfig }) {
  const { config, settings, hosts, fleet, open, inside: [repo, role] } = props;
  const host = hosts.find(LOCAL)!;
  const { catalog } = host;
  const { projects } = useSyncExternalStore(catalog.subscribe, catalog.state);
  const { value: snapshot } = useSyncExternalStore(fleet.snapshot.subscribe, fleet.snapshot.state);
  const { status } = useSyncExternalStore(fleet.subscribe, fleet.state);
  const problem = useProblem(settings);
  const isFailing = (name: string) => snapshot?.watched.some((one) => one.repo === name && one.error) === true;
  const [isChoosing, setChoosing] = useState(false);
  const watched = config.repos.map(({ name }) => name);
  if (repo !== undefined && watched.includes(repo)) return role ? <RepoRoleScreen key={repo + role} {...props} repo={repo} role={role} /> : <RepoScreen key={repo} {...props} repo={repo} />;
  const offered = [...new Set(projects.flatMap((project) => project.repo ?? []))].filter((one) => watched.includes(one) === false);
  const row = (name: string) => {
    const project = projects.find((one) => one.repo === name);
    const [tone, line] = lastCheck(status === 'connected' ? snapshot : undefined, name);
    const [owner, own] = name.split('/');
    const extras = repoExtras(config, name);
    return (
      <LinkRow
        key={name} avatar={<ProjectIcon host={host} project={project} path={name} name={own!} />} tone={tone} title={<span className="truncate"><span className="font-normal text-muted-foreground">{owner}/</span>{own}</span>}
        detail={<>{project ? projectName(project) : copy.watchingNoProject(locale)} · <span className={tone === 'bad' ? 'text-destructive' : undefined}>{line}</span></>}
        value={<>{hasOwnRoles(config, name) && <Badge variant="secondary">{copy.rolesOwn(locale)}</Badge>}{extras !== 'everywhere' && <Badge variant="secondary">{extras === 'own' ? copy.watchingChipOwnReviewers(locale) : copy.watchingChipNoReviewers(locale)}</Badge>}{status === 'connected' && snapshot && epicCounts(snapshot, name).map(({ state, words }) => <Badge key={state} variant={countLooks[state]}>{words}</Badge>)}</>}
        open={() => open(`watching/${encodeURIComponent(name)}`)}
      />
    );
  };
  const add = <Button size="sm" variant={watched.length === 0 ? 'default' : 'secondary'} onClick={() => setChoosing(true)}><PlusIcon />{copy.watchingWatchProject(locale)}</Button>;
  return (
    <>
      {watched.length > 0 && <HeaderActions><CheckNow epics={props.epics} disabled={status !== 'connected' || snapshot === undefined} />{add}</HeaderActions>}
      <RowGroup title={watched.length > 0 && copy.watchingGroupRepositories(locale)}>
        {watched.toSorted((a, b) => Number(isFailing(b)) - Number(isFailing(a)) || a.localeCompare(b)).map(row)}
        {watched.length === 0 && <EmptyState icon={<InboxIcon />} title={copy.watchingEmptyTitle(locale)} line={copy.watchingEmptyLine(locale)}>{add}</EmptyState>}
      </RowGroup>
      <Dialog open={isChoosing} onOpenChange={setChoosing}>
        <DialogContent>
          <DialogHeader><DialogTitle>{copy.watchingWatchProject(locale)}</DialogTitle></DialogHeader>
          <Offered repos={offered} problem={problem('watch')} choose={(name) => void settings.change('watch', 'watchProject', { repo: name }).then((done) => done && setChoosing(false))} />
          <Button variant="secondary" onClick={() => open('projects/+')}>{copy.watchingAddProject(locale)}</Button>
        </DialogContent>
      </Dialog>
    </>
  );
}

const countLooks = { running: 'success', waiting: 'info', needsYou: 'warning' } as const;
const hasOwnRoles = ({ repos }: FleetConfig, repo: string) => {
  const own = repos.find(({ name }) => name === repo)?.agents;
  return own?.author !== undefined || own?.reviewer !== undefined || own?.leadReviewer !== undefined;
};

function Offered({ repos, problem, choose }: { repos: string[]; problem?: string; choose(repo: string): void }) {
  const [typed, setTyped] = useState('');
  const shown = repos.filter((one) => fold(one).includes(fold(typed.trim())));
  return (
    <div className="flex min-h-0 flex-col gap-2">
      <SearchField autoFocus label={copy.watchingSearchProjects(locale)} query={typed} setQuery={setTyped} />
      {problem && <p role="alert" className="text-sm text-destructive">{problem}</p>}
      <div className="flex max-h-72 flex-col overflow-y-auto">
        {shown.map((one) => <Button key={one} variant="ghost" className="justify-start" onClick={() => choose(one)}>{one}</Button>)}
        {shown.length === 0 && <p className="p-2 text-sm text-muted-foreground">{repos.length === 0 ? copy.watchingEveryWatched(locale) : copy.watchingNoMatch(locale)}</p>}
      </div>
    </div>
  );
}
