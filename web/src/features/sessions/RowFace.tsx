import { cn } from 'cn';
import { useSyncExternalStore, type ReactNode } from 'react';
import { AccountMark } from '@/components/AccountMark';
import { Dot } from '@/components/Dot';
import { FolderIcon, GitBranchIcon, PinIcon } from '@/components/icons';
import { webAddress } from '@/components/WebLink';
import type { Host } from '../../core/app/hosts.ts';
import * as copy from '../../core/copy/copy.generated.ts';
import type { Preferences } from '../../core/preferences/preferences.generated.ts';
import { timeWords } from '../../core/preferences/time.ts';
import type { SessionRow } from '../../core/sessions/rows.ts';
import { ProjectIcon } from '../projects/ProjectIcon.tsx';
import { placeWords, pullRequestLook, type PullRequest } from './session-words.ts';
import { StatusMark } from './StatusMark.tsx';

const locale = navigator.language;
type Props = { row: SessionRow; host: Host; chosen: Preferences; now: number; showsProject: boolean; /** The title, which can be what opens it. */ title: ReactNode };

/** What a session of the sidebar says: its project and what it does, its title and its age, where it works, and its pull request with the lines it changed. */
export function RowFace({ row, host, chosen, now, showsProject, title }: Props) {
  const { session, status, base, project, listed, answers } = row;
  const { pinned, scratch, workspace, lastActiveAt } = session;
  const age = status === 'needsYou' ? copy.sessionStatusNeedsYou(locale) : status === 'unread' ? copy.sessionDone(locale) : chosen['sidebar.row.age'] ? timeWords(lastActiveAt, now, chosen, locale) : '';
  const details = [...(showsProject && project ? [project] : []), ...(chosen['sidebar.row.branch'] ? [placeWords(row)] : [])];
  const Place = workspace.kind === 'worktree' ? GitBranchIcon : FolderIcon;
  const pr = chosen['sidebar.row.pullRequest'] ? session.pr : null;
  const diff = chosen['sidebar.row.diff'] ? session.diff : null;
  const marks = chosen['sidebar.row.providers'] && session.providers.length > 0 && <ProviderMarks names={session.providers} host={host} />;
  const hasThird = pr !== null || diff !== null;
  return (
    <div className={cn('flex min-w-0 flex-1 items-start gap-2', answers || 'opacity-50')}>
      {chosen['sidebar.row.icon'] ? (
        <ProjectIcon host={host} project={listed} path={base} name={project} scratch={scratch} className="mt-0.5"><span className="absolute -right-1 -bottom-1 z-10 flex rounded-full bg-sidebar"><StatusMark status={status} /></span></ProjectIcon>
      ) : <span className="flex h-5 items-center"><StatusMark status={status} /></span>}
      <div className="flex min-w-0 flex-1 flex-col">
        <div className="flex h-5 items-center gap-2">
          {title}
          {pinned && <PinIcon className="shrink-0 text-muted-foreground" />}
          <span className="ml-auto shrink-0 text-xs text-muted-foreground group-focus-within/row:invisible group-hover/row:invisible">{age}</span>
        </div>
        {(details.length > 0 || (marks && hasThird === false)) && (
          <div className="flex h-4 items-center gap-1 text-xs text-muted-foreground">
            {details.length > 0 && <><Place className="shrink-0" /><span className="truncate">{details.join(' · ')}</span></>}
            {hasThird || marks}
          </div>
        )}
        {hasThird && (
          <div className="flex h-5 items-center gap-2 text-xs text-muted-foreground tabular-nums">
            {pr && <PullRequestLink pr={pr} />}
            {diff && <span>+{diff.added} −{diff.removed}</span>}
            {marks}
          </div>
        )}
      </div>
    </div>
  );
}

/** It opens on GitHub, over what opens the session. */
function PullRequestLink({ pr }: { pr: PullRequest }) {
  const { tone, words, spoken } = pullRequestLook(pr);
  const says = <><Dot tone={tone} />{words}</>;
  const href = webAddress(pr.url);
  const look = 'flex items-center gap-1.5 truncate';
  if (href === undefined) return <span className={look}>{says}</span>;
  return <a href={href} target="_blank" rel="noreferrer noopener" aria-label={spoken} title={copy.sessionPrOpenHelp(locale, { number: String(pr.number) })} className={cn(look, 'relative z-10 rounded-sm hover:text-foreground hover:underline')}>{says}</a>;
}

/** The accounts a session used, three at most. */
function ProviderMarks({ names, host: { catalog } }: { names: string[]; host: Host }) {
  const { offers } = useSyncExternalStore(catalog.subscribe, catalog.state);
  const accounts = names.map((name) => {
    const account = offers?.agents.find((agent) => agent.name === name)?.account ?? name;
    return offers?.accounts.find((one) => one.name === account) ?? { name, harness: name };
  });
  const words = accounts.map((account) => ('displayName' in account && account.displayName) || account.name).join(', ');
  return <span role="img" aria-label={words} title={words} className="ml-auto flex shrink-0 items-center gap-1 pl-1">{accounts.slice(0, 3).map((account) => <AccountMark key={account.name} account={account} />)}</span>;
}
