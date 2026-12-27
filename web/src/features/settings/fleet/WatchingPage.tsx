import { FolderGitIcon, FolderGit2Icon, PlusIcon } from '@/components/icons';
import { useState, useSyncExternalStore } from 'react';
import { EmptyState } from '@/components/EmptyState';
import { LinkRow } from '@/components/LinkRow';
import { RowGroup } from '@/components/Rows';
import { Badge } from '@/components/ui/badge';
import { Button } from '@/components/ui/button';
import { Dialog, DialogContent, DialogHeader, DialogTitle } from '@/components/ui/dialog';
import { Input } from '@/components/ui/input';
import { LOCAL } from '../../../core/app/hosts.ts';
import { fold } from '../../../core/base/fold.ts';
import * as copy from '../../../core/copy/copy.generated.ts';
import { repoExtras, type FleetConfig } from '../../../core/settings/roles.ts';
import type { SettingsProps } from '../settings-props.ts';
import { FleetSettings, useProblem } from './FleetSettings.tsx';
import { RepoRoleScreen } from './RepoRoleScreen.tsx';
import { epicCounts } from './watching-words.ts';
import { RepoScreen } from './RepoScreen.tsx';

const locale = navigator.language;

export const WatchingPage = (props: SettingsProps) => <FleetSettings {...props}>{(config) => <Repos {...props} config={config} />}</FleetSettings>;

function Repos(props: SettingsProps & { config: FleetConfig }) {
  const { config, settings, hosts, fleet, open, inside: [repo, role] } = props;
  const { catalog } = hosts.find(LOCAL)!;
  const { projects } = useSyncExternalStore(catalog.subscribe, catalog.state);
  const { value: snapshot } = useSyncExternalStore(fleet.snapshot.subscribe, fleet.snapshot.state);
  const { status } = useSyncExternalStore(fleet.subscribe, fleet.state);
  const problem = useProblem(settings);
  const isFailing = (name: string) => snapshot?.watched.some((one) => one.repo === name && one.error) === true;
  const [isChoosing, setChoosing] = useState(false);
  const watched = config.repos.map(({ name }) => name);
  if (repo !== undefined && watched.includes(repo)) return role ? <RepoRoleScreen key={repo + role} {...props} repo={repo} role={role} /> : <RepoScreen key={repo} {...props} repo={repo} />;
  const offered = [...new Set(projects.flatMap((project) => project.repo ?? []))].filter((one) => watched.includes(one) === false);
  const pill = (name: string) => {
    const now = status === 'connected' ? snapshot?.watched.find((one) => one.repo === name) : undefined;
    return now?.error ? <Badge variant="destructive">{copy.watchingPill(locale, { which: 'failing' })}</Badge> : <Badge variant="secondary">{copy.watchingPill(locale, { which: snapshot?.paused ? 'paused' : 'watching' })}</Badge>;
  };
  return (
    <>
      <RowGroup title={copy.watchingGroupRepositories(locale)} action={<Button size="sm" variant="outline" onClick={() => setChoosing(true)}><PlusIcon />{copy.watchingWatchProject(locale)}</Button>}>
        {watched.toSorted((a, b) => Number(isFailing(b)) - Number(isFailing(a)) || a.localeCompare(b)).map((name) => <LinkRow key={name} icon={<FolderGit2Icon />} title={name} detail={[projects.find((project) => project.repo === name)?.path ?? copy.watchingNoProject(locale), status === 'connected' && snapshot && epicCounts(snapshot, name)].filter(Boolean).join(' · ')} value={<>{hasOwnRoles(config, name) && <Badge variant="outline">{copy.rolesOwn(locale)}</Badge>}{repoExtras(config, name) !== 'everywhere' && <Badge variant="outline">{repoExtras(config, name) === 'own' ? copy.watchingChipOwnReviewers(locale) : copy.watchingChipNoReviewers(locale)}</Badge>}{pill(name)}</>} open={() => open(`watching/${encodeURIComponent(name)}`)} />)}
        {watched.length === 0 && <EmptyState icon={<FolderGitIcon />} title={copy.watchingEmptyTitle(locale)} line={copy.watchingEmptyLine(locale)} />}
      </RowGroup>
      <Dialog open={isChoosing} onOpenChange={setChoosing}>
        <DialogContent>
          <DialogHeader><DialogTitle>{copy.watchingWatchProject(locale)}</DialogTitle></DialogHeader>
          <Offered repos={offered} problem={problem('watch')} choose={(name) => void settings.change('watch', 'watchProject', { repo: name }).then((done) => done && setChoosing(false))} />
          <Button variant="outline" onClick={() => open('projects/+')}>{copy.watchingAddProject(locale)}</Button>
        </DialogContent>
      </Dialog>
    </>
  );
}

const hasOwnRoles = ({ repos }: FleetConfig, repo: string) => {
  const own = repos.find(({ name }) => name === repo)?.agents;
  return own?.author !== undefined || own?.reviewer !== undefined || own?.leadReviewer !== undefined;
};

function Offered({ repos, problem, choose }: { repos: string[]; problem?: string; choose(repo: string): void }) {
  const [typed, setTyped] = useState('');
  const shown = repos.filter((one) => fold(one).includes(fold(typed.trim())));
  return (
    <div className="flex min-h-0 flex-col gap-2">
      <Input autoFocus aria-label={copy.watchingSearchProjects(locale)} placeholder={copy.watchingSearchProjects(locale)} value={typed} onChange={({ target }) => setTyped(target.value)} />
      {problem && <p role="alert" className="text-sm text-destructive">{problem}</p>}
      <div className="flex max-h-72 flex-col overflow-y-auto">
        {shown.map((one) => <Button key={one} variant="ghost" className="justify-start" onClick={() => choose(one)}>{one}</Button>)}
        {shown.length === 0 && <p className="p-2 text-sm text-muted-foreground">{repos.length === 0 ? copy.watchingEveryWatched(locale) : copy.watchingNoMatch(locale)}</p>}
      </div>
    </div>
  );
}
