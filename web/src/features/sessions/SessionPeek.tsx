import { cn } from 'cn';
import { useSyncExternalStore, type ReactElement, type ReactNode } from 'react';
import { AccountMark } from '@/components/AccountMark';
import { Facts, type Fact } from '@/components/Facts';
import { GitBranchIcon, TerminalIcon } from '@/components/icons';
import { LineCounts } from '@/components/LineCounts';
import { PeekCard } from '@/components/PeekCard';
import type { Host } from '../../core/app/hosts.ts';
import * as copy from '../../../../src/client/copy/copy.generated.ts';
import { spokenAge } from '../../core/preferences/time.ts';
import type { SessionRow } from '../../core/sessions/rows.ts';
import { modelWords } from '../fleet/epic/timeline-agents.ts';
import { ProjectIcon } from '../projects/ProjectIcon.tsx';
import { stateLook, stateWords, titleOf } from './session-words.ts';
import { useTurning } from './useTurning.ts';
import { PullRequestBadge } from './WorkPill.tsx';

const locale = navigator.language;
const MOST_TASKS = 3;
type Props = { row: SessionRow; host: Host; home?: string; now: number };

/** What it is for a person who stopped to look: the whole title, the last thing the agent wrote and where it works. */
export const SessionPeek = ({ trigger, children, ...props }: Props & { trigger: ReactElement; children: ReactNode }) => <PeekCard trigger={trigger} card={<Card {...props} />}>{children}</PeekCard>;

function Card({ row, host, home, now }: Props) {
  const { session, status, project, listed, base } = row;
  const { workspace, scratch, folder, agent, model, turns, pr, diff, lastMessage, background } = session;
  const { offers } = useSyncExternalStore(host.catalog.subscribe, host.catalog.state);
  const account = offers?.accounts.find(({ name }) => name === (offers.agents.find((one) => one.name === agent)?.account ?? agent)) ?? { name: agent, harness: agent };
  const isWorktree = workspace.kind === 'worktree';
  const path = home && folder.startsWith(`${home}/`) ? `~${folder.slice(home.length)}` : folder;
  const work = background.filter(({ agentWork }) => agentWork);
  const processes = background.filter(({ agentWork }) => agentWork === false);
  const lines = diff && <LineCounts {...diff} />;
  const facts: (Fact | false | null)[] = [
    { label: copy.chatPeekWhere(locale), value: scratch ? copy.sessionScratchFolder(locale) : isWorktree ? copy.chatPeekWorktreeOf(locale, { workspace: project }) : copy.sessionBaseFolder(locale) },
    isWorktree && { label: copy.chatPeekBranch(locale), value: <><span className="font-mono text-[0.6875rem]"><GitBranchIcon aria-hidden className="mr-1 inline size-3 text-muted-foreground" />{workspace.branch}</span>{workspace.from && <Small>{copy.chatPeekCutFrom(locale, { branch: workspace.from })}</Small>}</> },
    { label: copy.chatPeekFolder(locale), value: <span className="font-mono text-[0.6875rem]">{isWorktree ? <>{folder.split('/').at(-1)}<Small>{path}</Small></> : path}</span> },
    { label: copy.chatPeekAgent(locale), value: <span className="flex items-center gap-1.5"><AccountMark account={account} className="size-3!" />{agent}</span> },
    model !== null && { label: copy.chatPeekModel(locale), value: modelWords(model) },
    turns > 0 && { label: copy.chatPeekTurns(locale), value: turns },
    pr && { label: copy.chatPeekPullRequest(locale), value: <span className="flex flex-wrap items-center gap-2"><PullRequestBadge pr={pr} />{lines}</span> },
    pr === null && lines && { label: copy.chatPeekChanges(locale), value: lines },
    work.length > 0 && { label: copy.chatPeekWaitingOn(locale), value: <Tasks tasks={work} mark={<span className="size-1.5 shrink-0 rounded-full bg-sky-500" />} /> },
    processes.length > 0 && { label: copy.chatPeekRunning(locale), value: <Tasks tasks={processes} mark={<TerminalIcon className="size-3 shrink-0 text-muted-foreground" />} /> },
  ];
  return (
    <>
      <div className="flex items-start gap-2.5">
        <ProjectIcon host={host} project={listed} path={base} name={project} scratch={scratch} turning={useTurning(row)} />
        <div className="min-w-0"><p className="font-semibold wrap-anywhere">{titleOf(session)}</p><p className={cn('text-xs', stateLook(row) ?? 'text-muted-foreground')}>{stateWords(session, status)}</p></div>
      </div>
      {lastMessage && <div className="rounded-lg bg-foreground/6 p-2 text-xs text-muted-foreground"><p className="line-clamp-4 wrap-anywhere">{lastMessage}</p></div>}
      <Facts facts={facts.filter((fact): fact is Fact => Boolean(fact))} />
      <p className="text-xs text-muted-foreground/80">{copy.chatPeekUpdated(locale, { age: spokenAge(session.lastActiveAt, now, locale) })}</p>
    </>
  );
}

const Small = ({ children }: { children: ReactNode }) => <span className="block text-[0.6875rem] text-muted-foreground">{children}</span>;

const Tasks = ({ tasks, mark }: { tasks: { id: string; description: string }[]; mark: ReactNode }) => (
  <>
    {tasks.slice(0, MOST_TASKS).map(({ id, description }) => <span key={id} className="flex items-center gap-1.5">{mark}<span className="truncate font-mono text-[0.6875rem]">{description}</span></span>)}
    {tasks.length > MOST_TASKS && <span className="text-muted-foreground">{copy.chatPeekMoreTasks(locale, { count: tasks.length - MOST_TASKS })}</span>}
  </>
);
