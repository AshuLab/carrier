import type { ReactElement, ReactNode } from 'react';
import { Dot } from '@/components/Dot';
import { Facts, type Fact } from '@/components/Facts';
import { LineCounts } from '@/components/LineCounts';
import { HoverCard, HoverCardContent, HoverCardTrigger } from '@/components/ui/hover-card';
import * as copy from '../../core/copy/copy.generated.ts';
import type { Preferences } from '../../core/preferences/preferences.generated.ts';
import { timeAgoWords } from '../../core/preferences/time.ts';
import type { SessionRow } from '../../core/sessions/rows.ts';
import { pullRequestLook, stateWords, titleOf } from './session-words.ts';
import { StatusMark } from './StatusMark.tsx';

const locale = navigator.language;
const MOST_TASKS = 3;
type Props = { row: SessionRow; chosen: Preferences; now: number };

/** What it is for a person who stopped to look: the whole title, the last thing the agent wrote and where it works. */
export const SessionPeek = ({ trigger, children, ...props }: Props & { trigger: ReactElement; children: ReactNode }) => (
  <HoverCard>
    <HoverCardTrigger delay={700} render={trigger}>{children}</HoverCardTrigger>
    <HoverCardContent side="right" align="start" className="flex w-80 flex-col gap-3 p-3.5"><Card {...props} /></HoverCardContent>
  </HoverCard>
);

function Card({ row: { session, status, project }, chosen, now }: Props) {
  const { workspace, scratch, folder, agent, model, turns, pr, diff, lastMessage, background } = session;
  const isWorktree = workspace.kind === 'worktree';
  const work = background.filter(({ agentWork }) => agentWork);
  const processes = background.filter(({ agentWork }) => agentWork === false);
  const lines = diff && <LineCounts {...diff} />;
  const facts: (Fact | false | null)[] = [
    { label: copy.chatPeekWhere(locale), value: scratch ? copy.sessionScratchFolder(locale) : isWorktree ? copy.chatPeekWorktreeOf(locale, { workspace: project }) : copy.sessionBaseFolder(locale) },
    isWorktree && { label: copy.chatPeekBranch(locale), value: <><span className="font-mono">{workspace.branch}</span>{workspace.from && <span className="block text-muted-foreground">{copy.chatPeekCutFrom(locale, { branch: workspace.from })}</span>}</> },
    { label: copy.chatPeekFolder(locale), value: <span className="font-mono">{folder}</span> },
    { label: copy.chatPeekAgent(locale), value: agent },
    model !== null && { label: copy.chatPeekModel(locale), value: model },
    turns > 0 && { label: copy.chatPeekTurns(locale), value: turns },
    pr && { label: copy.chatPeekPullRequest(locale), value: <span className="flex flex-wrap items-center gap-2"><Dot tone={pullRequestLook(pr).tone} />{pullRequestLook(pr).words}{lines}</span> },
    pr === null && lines && { label: copy.chatPeekChanges(locale), value: lines },
    work.length > 0 && { label: copy.chatPeekWaitingOn(locale), value: <Tasks tasks={work} /> },
    processes.length > 0 && { label: copy.chatPeekRunning(locale), value: <Tasks tasks={processes} /> },
  ];
  return (
    <>
      <div><p className="font-medium wrap-anywhere">{titleOf(session)}</p><p className="flex items-center gap-1.5 text-xs text-muted-foreground"><StatusMark status={status} />{stateWords(session, status)}</p></div>
      {lastMessage && <p className="line-clamp-4 rounded-md bg-muted px-2.5 py-2 text-xs text-muted-foreground">{lastMessage}</p>}
      <Facts facts={facts.filter((fact): fact is Fact => Boolean(fact))} />
      <p className="text-xs text-muted-foreground">{copy.chatPeekUpdated(locale, { age: timeAgoWords(session.lastActiveAt, now, chosen, locale) })}</p>
    </>
  );
}

const Tasks = ({ tasks }: { tasks: { id: string; description: string }[] }) => (
  <>
    {tasks.slice(0, MOST_TASKS).map(({ id, description }) => <span key={id} className="block truncate font-mono">{description}</span>)}
    {tasks.length > MOST_TASKS && <span className="text-muted-foreground">{copy.chatPeekMoreTasks(locale, { count: tasks.length - MOST_TASKS })}</span>}
  </>
);
