import { cn } from 'cn';
import { useState } from 'react';
import { BotIcon, CheckIcon, CpuIcon, MessagesSquareIcon, TerminalIcon, type Icon } from '@/components/icons';
import { Capsule } from '@/components/Capsule';
import { Dot } from '@/components/Dot';
import { Button } from '@/components/ui/button';
import { Popover, PopoverContent, PopoverTrigger } from '@/components/ui/popover';
import type { BackgroundWork } from '../../core/chat/background.ts';
import type { HandedOut } from '../../core/chat/feed/handed.ts';
import type { Subagent } from '../../core/chat/feed/rows.ts';
import * as copy from '../../../../src/client/copy/copy.generated.ts';
import { spokenAge } from '../../core/preferences/time.ts';
import { BackgroundPart, type BackgroundLine } from './BackgroundList.tsx';
import { durationWords } from './figures.ts';
import type { Elsewhere } from './ConversationPage.tsx';
import { StopSubagent, SubagentState } from './SubagentView.tsx';

const locale = navigator.language;
type Props = { work: BackgroundWork; clear(ids: string[]): void; stop(taskIds: string[]): void; openSubagent(callId: string): void; /** The one that is on screen, whose own work this is. */ looked?: Subagent; open(sessionId: string): void; elsewhere: Elsewhere };

const ended = { completed: copy.chatProcessCompleted(locale), failed: copy.chatFailed(locale), stopped: copy.chatSubagentStopped(locale) };
const states: Record<HandedOut['state'], string> = { needsYou: copy.chatDelegationNeedsYou(locale), working: copy.chatReachWorking(locale), failed: copy.chatFailed(locale), interrupted: copy.chatDelegationInterrupted(locale), done: copy.chatDelegationDone(locale) };
const marks: Record<HandedOut['state'], BackgroundLine['state']> = { needsYou: 'running', working: 'running', failed: 'failed', interrupted: 'stopped', done: 'completed' };
const isOver = ({ state }: HandedOut) => state !== 'working' && state !== 'needsYou';

/** In the header, what a conversation left going beside its turn: its subagents, the runs and sessions it started and its processes. */
export function BackgroundMenus({ work, clear, stop, openSubagent, looked, open, elsewhere }: Props) {
  const { subagents, processes, runs, created } = work;
  const ago = (at: number) => spokenAge(at, Date.now(), locale);
  const handed = (all: HandedOut[]) => {
    const line = ({ id, title, agent, state, on }: HandedOut): BackgroundLine => {
      const go = on ? elsewhere(on.serverId)?.open : open;
      return { id, title: title || agent || copy.chatReferenceUntitled(locale), state: marks[state], end: [agent, on?.name, states[state]].filter(Boolean).join(' · '), ...(go && { open: () => go(id) }) };
    };
    return { running: all.filter((one) => isOver(one) === false).map(line), finished: all.filter(isOver).map(line) };
  };
  const has = (...lists: unknown[][]) => lists.some(({ length }) => length > 0);
  return (
    <Capsule isWorking={looked?.status === 'running' || has(subagents.running, processes.running) || [...runs, ...created].some((one) => isOver(one) === false)}>
      {looked && <SubagentState subagent={looked} />}
      {has(subagents.running, subagents.finished) && <Menu
        Icon={BotIcon}
        title={copy.chatSubagentsListSpoken(locale)}
        endedTitle={copy.chatSectionFinished}
        running={subagents.running.map(({ id, taskId, title, type, startedAt }) => ({ id, title: title || type || copy.chatSubagentTypeDefault(locale), state: 'running', since: startedAt, stop: () => stop([taskId]), open: () => openSubagent(id) }))}
        finished={subagents.finished.map(({ id, title, type, status, startedAt, endedAt }) => ({ id, title: title || type || copy.chatSubagentTypeDefault(locale), state: status, detail: `${ended[status as keyof typeof ended]} · ${durationWords((endedAt ?? startedAt) - startedAt)}`, end: ago(endedAt ?? startedAt), open: () => openSubagent(id) }))}
        stopAll={() => stop(subagents.running.map(({ taskId }) => taskId))}
        clear={() => clear(subagents.finished.map(({ id }) => id))}
      />}
      {has(runs) && <Menu Icon={CpuIcon} title={copy.chatProviderRunsListSpoken(locale)} endedTitle={copy.chatSectionFinished} {...handed(runs)} />}
      {has(created) && <Menu Icon={MessagesSquareIcon} title={copy.sidebarSessions(locale)} endedTitle={copy.chatSectionFinished} {...handed(created)} />}
      {has(processes.running, processes.ended) && <Menu
        Icon={TerminalIcon}
        title={copy.chatProcessesListSpoken(locale)}
        endedTitle={copy.chatSectionEnded}
        running={processes.running.map(({ id, description, startedAt }) => ({ id, title: description, state: 'running', isCode: true, since: startedAt, stop: () => stop([id]) }))}
        finished={processes.ended.map(({ taskId, text, state, ms, at }) => ({ id: taskId, title: text, state, isCode: true, detail: `${ended[state]} · ${durationWords(ms)}`, end: ago(at) }))}
        stopAll={() => stop(processes.running.map(({ id }) => id))}
        clear={() => clear(processes.ended.map(({ taskId }) => taskId))}
      />}
      {looked?.status === 'running' && <StopSubagent stop={() => stop([looked.taskId])} />}
    </Capsule>
  );
}

type MenuProps = { Icon: Icon; title: string; endedTitle: typeof copy.chatSectionEnded; running: BackgroundLine[]; finished: BackgroundLine[]; stopAll?(): void; clear?(): void };
function Menu({ Icon, title, endedTitle, running, finished, stopAll, clear }: MenuProps) {
  const [isOpen, setOpen] = useState(false);
  const leaving = (lines: BackgroundLine[]) => lines.map(({ open, ...line }) => ({ ...line, ...(open && { open: () => (setOpen(false), open()) }) }));
  return (
    <Popover open={isOpen} onOpenChange={setOpen}>
      <PopoverTrigger render={<Button variant="ghost" size="sm" className="gap-1.5 px-3 text-sm tabular-nums" aria-label={`${title}, ${copy.chatSectionRunning(locale, { count: running.length })}, ${endedTitle(locale, { count: finished.length })}`} title={title} />}>
        <Icon className={cn('size-4', running.length > 0 ? 'text-primary' : 'text-muted-foreground')} /><span className={running.length > 0 ? undefined : 'text-muted-foreground'}>{running.length}</span>
        {finished.length > 0 && <span className="flex items-center gap-0.5 text-xs font-normal text-muted-foreground/80"><CheckIcon className="size-3" />{finished.length}</span>}
        {finished.some(({ state }) => state === 'failed') && running.length === 0 && <Dot tone="bad" />}
      </PopoverTrigger>
      <PopoverContent className="max-h-[min(25rem,var(--available-height))] w-110 max-w-[calc(100vw-1.5rem)] gap-1 overflow-y-auto p-2" align="end" aria-label={title}>
        <BackgroundPart title={copy.chatSectionRunning(locale, { count: running.length })} isLive lines={leaving(running)} action={stopAll !== undefined && running.length > 1 && { words: copy.chatStopAll(locale), run: stopAll }} />
        <BackgroundPart title={endedTitle(locale, { count: finished.length })} lines={leaving(finished)} action={clear !== undefined && { words: copy.chatClear(locale), run: clear }} />
      </PopoverContent>
    </Popover>
  );
}
