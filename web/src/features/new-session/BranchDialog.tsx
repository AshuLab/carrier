import { useState } from 'react';
import { ArrowLeftIcon, CheckIcon, ChevronsUpDownIcon, CloudIcon, GitBranchIcon, HardDriveIcon, HistoryIcon, RefreshCwIcon, SearchIcon, TriangleAlertIcon } from '@/components/icons';
import { EmptyState } from '@/components/EmptyState';
import { Notice, Problem } from '@/components/Notice';
import { PickLine } from '@/components/PickLine';
import { Badge } from '@/components/ui/badge';
import { Button } from '@/components/ui/button';
import { Dialog, DialogContent, DialogDescription, DialogFooter, DialogHeader, DialogTitle, DialogTrigger } from '@/components/ui/dialog';
import { Input } from '@/components/ui/input';
import { Spinner } from '@/components/ui/spinner';
import { Tabs, TabsContent, TabsList, TabsTrigger } from '@/components/ui/tabs';
import * as copy from '../../core/copy/copy.generated.ts';
import type { NewSessionStore } from '../../core/new-session/new-session.ts';
import { toClone, type NewSessionState } from '../../core/new-session/state.ts';
import { branchRows, refOf, type BranchRow } from '../../core/projects/branches.ts';
import type { Side, StartPoint } from '../../core/projects/workspace.ts';
import { fetchedWords, startWarningWords } from './branch-words.ts';

const locale = navigator.language;
/** Remote branches older than this are likely missing newer ones. */
const STALE_MS = 7 * 24 * 60 * 60 * 1000;
const tabs: Record<Side, { words: string; icon: typeof CloudIcon; none: [string, string]; noMatch: typeof copy.newSessionNoLocalMatch }> = {
  remote: { words: copy.projectsStartTabRemote(locale), icon: CloudIcon, none: [copy.newSessionNoRemoteBranches(locale), copy.newSessionNothingOnOrigin(locale)], noMatch: copy.newSessionNoRemoteMatch },
  local: { words: copy.projectsStartTabLocal(locale), icon: HardDriveIcon, none: [copy.newSessionNoLocalBranches(locale), copy.newSessionNoLocalBranch(locale)], noMatch: copy.newSessionNoLocalMatch },
};
type Props = { store: NewSessionStore; state: NewSessionState; /** Where the worktree is cut from; without one, the branch is the folder's own. */ start?: StartPoint };

/** The branch a worktree starts from or, with none asked for, the one the folder is switched to. */
export function BranchDialog({ store, state, start }: Props) {
  const { info, worktree, picked } = state;
  const [isOpen, setOpen] = useState(false);
  const chosen = worktree ? start && refOf(start) : (picked ?? info?.branch ?? copy.newSessionDetachedHead(locale));
  return (
    <Dialog open={isOpen} onOpenChange={setOpen}>
      <DialogTrigger render={<Button variant="secondary" size="sm" className="max-w-72" />} aria-label={`${worktree ? copy.newSessionStartBranch(locale) : copy.newSessionBranchOfFolder(locale)}: ${chosen ?? copy.newSessionNoneChosen(locale)}`}>
        {start?.side ? <SideIcon side={start.side} /> : <GitBranchIcon />}<span className="truncate">{chosen ?? copy.newSessionChooseBranch(locale)}</span><ChevronsUpDownIcon className="text-muted-foreground" />
      </DialogTrigger>
      <DialogContent className="sm:max-w-xl">{info && <Branches {...{ store, state, info, start }} close={() => setOpen(false)} />}</DialogContent>
    </Dialog>
  );
}
const SideIcon = ({ side }: { side: Side }) => {
  const { icon: Drawn, words } = tabs[side];
  return <Drawn aria-label={words} />;
};

function Branches({ store, state, info, start, close }: Props & { info: NonNullable<NewSessionState['info']>; close(): void }) {
  const { worktree, picked, fetching, unreachable, fetchProblem, name } = state;
  const [typed, setTyped] = useState('');
  const [tab, setTab] = useState<Side>(worktree ? (start?.side ?? 'local') : picked?.startsWith('origin/') ? 'remote' : 'local');
  const rows = branchRows(info, typed);
  const isClone = toClone(state);
  const isStale = info.fetchedAt === null || Date.now() - info.fetchedAt > STALE_MS;
  const warning = start && startWarningWords(info, start);
  const lineOf = (side?: Side) => (row: BranchRow) => {
    const isChosen = worktree ? start !== undefined && refOf(start) === row.name && (side === undefined || start.side === side) : (picked ?? info.branch) === row.name;
    const pick = () => {
      if (worktree && side) store.chooseBranch(side === 'remote' ? row.name.slice('origin/'.length) : row.name, side);
      else store.chooseBranch(row.name);
      close();
    };
    return <li key={row.name} className="flex"><PickLine icon={<GitBranchIcon />} words={<BranchName name={row.name} isChosen={isChosen} />} end={<Marks row={row} isChosen={isChosen} isCounted={side === 'local'} isFolder={worktree === false} />} pick={pick} /></li>;
  };
  const nothing = (side?: Side) => {
    const other = side === 'remote' ? 'local' : 'remote';
    if (typed.trim() === '') return side ? <EmptyState icon={<SideIcon side={side} />} title={tabs[side].none[0]} line={tabs[side].none[1]} /> : <EmptyState icon={<GitBranchIcon />} title={copy.newSessionNoBranches(locale)} line={copy.newSessionNoBranchYet(locale)} />;
    const line = side === undefined ? copy.newSessionSearchBoth(locale) : rows[other].length > 0 ? copy.newSessionOtherTabHas(locale, { tab: tabs[other].words }) : copy.newSessionSearchTab(locale);
    return <EmptyState icon={<SearchIcon />} title={(side ? tabs[side].noMatch : copy.newSessionNoBranchMatches)(locale, { query: typed.trim() })} line={line} />;
  };
  const list = (side?: Side) => {
    const shown = rows[side ?? 'local'];
    return <div className="h-72 overflow-y-auto">{shown.length === 0 ? nothing(side) : <ul>{shown.map(lineOf(side))}</ul>}</div>;
  };
  return (
    <>
      <DialogHeader>
        <DialogTitle>{worktree ? copy.newSessionStartFrom(locale) : copy.newSessionBranchesIn(locale, { folder: info.folder.split('/').at(-1) ?? copy.newSessionThisFolder(locale) })}</DialogTitle>
        <DialogDescription>{worktree ? copy.newSessionStartDetail(locale) : copy.newSessionBrowseDetail(locale)}</DialogDescription>
      </DialogHeader>
      <Input type="search" autoFocus aria-label={copy.newSessionBranchSearch(locale)} placeholder={copy.newSessionBranchSearch(locale)} value={typed} onChange={({ target }) => setTyped(target.value)} />
      {isClone ? list() : (
        <Tabs value={tab} onValueChange={(next) => setTab(next as Side)}>
          <TabsList className="w-full">{(['remote', 'local'] as const).map((side) => <TabsTrigger key={side} value={side}><SideIcon side={side} />{tabs[side].words} {rows[side].length}</TabsTrigger>)}</TabsList>
          {(['remote', 'local'] as const).map((side) => <TabsContent key={side} value={side}>{list(side)}</TabsContent>)}
        </Tabs>
      )}
      <Notice>
        {worktree ? (
          <span className="flex min-w-0 flex-wrap items-center gap-1.5">
            {copy.newSessionNewBranch(locale)} <code>{name ? `carrier/${name}` : copy.newSessionBranchGenerated(locale, { prefix: 'carrier/' })}</code><ArrowLeftIcon aria-label={copy.newSessionFrom(locale)} className="size-3.5" /><code>{start ? refOf(start) : '…'}</code>
          </span>
        ) : copy.newSessionBrowseSummary(locale)}
        {warning && <span className="block text-amber-600 dark:text-amber-400">{warning}</span>}
      </Notice>
      {fetchProblem && <Problem>{fetchProblem.message}</Problem>}
      <DialogFooter className="items-center sm:justify-start">
        {isClone ? <p className="text-sm text-muted-foreground">{copy.newSessionBranchesFromGitHub(locale)}</p> : (
          <>
            {isStale || unreachable ? <TriangleAlertIcon className="size-4 shrink-0 text-amber-600 dark:text-amber-400" /> : <HistoryIcon className="size-4 shrink-0 text-muted-foreground" />}
            <p role="status" className="min-w-0 flex-1 text-sm">{fetchedWords(info.fetchedAt, Date.now())}{(unreachable || isStale) && <span className="block text-xs text-muted-foreground">{unreachable ? copy.newSessionUnreachable(locale) : copy.newSessionStale(locale)}</span>}</p>
            <Button variant="outline" size="sm" title={copy.newSessionFetchHelp(locale)} disabled={fetching} onClick={() => void store.fetchNow()}>{fetching ? <Spinner /> : <RefreshCwIcon />}{fetching ? copy.newSessionFetching(locale) : copy.newSessionFetchNow(locale)}</Button>
          </>
        )}
      </DialogFooter>
    </>
  );
}

/** What is before the last part of a name is quiet. */
function BranchName({ name, isChosen }: { name: string; isChosen: boolean }) {
  const cut = name.lastIndexOf('/') + 1;
  return <><span className="text-muted-foreground">{name.slice(0, cut)}</span><span className={isChosen ? 'font-semibold' : 'font-medium'}>{name.slice(cut)}</span></>;
}

/** `isCounted` where a branch is compared with its copy on `origin`. */
const Marks = ({ row, isChosen, isCounted, isFolder }: { row: BranchRow; isChosen: boolean; isCounted: boolean; isFolder: boolean }) => (
  <>
    {row.isDefault && <Badge variant="secondary">{copy.newSessionBadgeDefault(locale)}</Badge>}
    {row.checkedOut && <Badge variant="secondary">{isFolder ? copy.newSessionBadgeCurrent(locale) : copy.newSessionBadgeCheckedOut(locale)}</Badge>}
    {isCounted && row.localOnly && <Badge variant="outline">{copy.newSessionBadgeNotOnOrigin(locale)}</Badge>}
    {isCounted && row.behind > 0 && <Badge variant="outline">{copy.newSessionBehindOrigin(locale, { count: row.behind })}</Badge>}
    {isCounted && row.ahead > 0 && <Badge variant="outline">{copy.newSessionNotPushed(locale, { count: row.ahead })}</Badge>}
    {isChosen && <CheckIcon aria-label={copy.newSessionChosen(locale)} />}
  </>
);
