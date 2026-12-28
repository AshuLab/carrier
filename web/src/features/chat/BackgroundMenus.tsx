import { cn } from 'cn';
import { BotIcon, CheckIcon, CpuIcon, MessagesSquareIcon, TerminalIcon, type Icon } from '@/components/icons';
import type { ReactNode } from 'react';
import { Capsule } from '@/components/Capsule';
import { Dot } from '@/components/Dot';
import { PickLine } from '@/components/PickLine';
import { Button } from '@/components/ui/button';
import { Popover, PopoverContent, PopoverHeader, PopoverTitle, PopoverTrigger } from '@/components/ui/popover';
import type { BackgroundWork, ClearedWork } from '../../core/chat/background.ts';
import type { HandedOut } from '../../core/chat/feed/handed.ts';
import * as copy from '../../core/copy/copy.generated.ts';
import { durationWords } from './figures.ts';
import { Timer } from './Timer.tsx';

const locale = navigator.language;
type Props = { work: BackgroundWork; cleared: ClearedWork; stop(taskIds: string[]): void; openSubagent(callId: string): void; open(sessionId: string): void };
type Line = { id: string; title: string; detail: ReactNode; stop?(): void; open?(): void };

const ended = { completed: copy.chatProcessCompleted(locale), failed: copy.chatFailed(locale), stopped: copy.chatSubagentStopped(locale) };
const states: Record<HandedOut['state'], string> = { needsYou: copy.chatDelegationNeedsYou(locale), working: copy.chatReachWorking(locale), failed: copy.chatFailed(locale), interrupted: copy.chatDelegationInterrupted(locale), done: copy.chatDelegationDone(locale) };
const isOver = ({ state }: HandedOut) => state !== 'working' && state !== 'needsYou';

/** In the header, what a conversation left going beside its turn: its subagents, the runs and sessions it started and its processes. */
export function BackgroundMenus({ work, cleared, stop, openSubagent, open }: Props) {
  const { subagents, processes, runs, created } = work;
  const handed = (all: HandedOut[]) => {
    const line = ({ id, title, agent, state }: HandedOut): Line => ({ id, title: title ?? agent, detail: `${agent} · ${states[state]}`, open: () => open(id) });
    return { running: all.filter((one) => isOver(one) === false).map(line), finished: all.filter(isOver).map(line), failed: all.some(({ state }) => state === 'failed') };
  };
  const has = (...lists: unknown[][]) => lists.some(({ length }) => length > 0);
  return (
    <Capsule isWorking={has(subagents.running, processes.running) || [...runs, ...created].some((one) => isOver(one) === false)}>
      {has(subagents.running, subagents.finished) && <Menu
        Icon={BotIcon}
        title={copy.chatSubagentsListSpoken(locale)}
        failed={subagents.finished.some(({ status }) => status === 'failed')}
        running={subagents.running.map(({ id, taskId, title, type, startedAt }) => ({ id, title: title || type || copy.chatSubagentTypeDefault(locale), detail: <Timer since={startedAt} />, stop: () => stop([taskId]), open: () => openSubagent(id) }))}
        finished={subagents.finished.map(({ id, title, type, status, startedAt, endedAt }) => ({ id, title: title || type || copy.chatSubagentTypeDefault(locale), detail: `${ended[status as keyof typeof ended]} · ${durationWords((endedAt ?? startedAt) - startedAt)}`, open: () => openSubagent(id) }))}
        stopAll={() => stop(subagents.running.map(({ taskId }) => taskId))}
        clear={() => cleared.clearSubagents(work)}
      />}
      {has(runs) && <Menu Icon={CpuIcon} title={copy.chatProviderRunsListSpoken(locale)} {...handed(runs)} />}
      {has(created) && <Menu Icon={MessagesSquareIcon} title={copy.sidebarSessions(locale)} {...handed(created)} />}
      {has(processes.running, processes.ended) && <Menu
        Icon={TerminalIcon}
        title={copy.chatProcessesListSpoken(locale)}
        failed={processes.ended.some(({ state }) => state === 'failed')}
        running={processes.running.map(({ id, description, startedAt }) => ({ id, title: description, detail: <Timer since={startedAt} />, stop: () => stop([id]) }))}
        finished={processes.ended.map(({ taskId, text, state, ms }) => ({ id: taskId, title: text, detail: `${ended[state]} · ${durationWords(ms)}` }))}
        stopAll={() => stop(processes.running.map(({ id }) => id))}
        clear={() => cleared.clearProcesses(work)}
      />}
    </Capsule>
  );
}

function Menu({ Icon, title, running, finished, failed, stopAll, clear }: { Icon: Icon; title: string; running: Line[]; finished: Line[]; failed: boolean; stopAll?(): void; clear?(): void }) {
  return (
    <Popover>
      <PopoverTrigger render={<Button variant="ghost" size="sm" className="gap-1.5 px-3 text-sm tabular-nums" aria-label={`${title}, ${copy.chatStateRunning(locale)} ${running.length}, ${copy.chatSubagentFinished(locale)} ${finished.length}`} title={title} />}>
        <Icon className={cn('size-4', running.length > 0 ? 'text-primary' : 'text-muted-foreground')} /><span className={running.length > 0 ? undefined : 'text-muted-foreground'}>{running.length}</span>
        {finished.length > 0 && <span className="flex items-center gap-0.5 text-xs font-normal text-muted-foreground/80"><CheckIcon className="size-3" />{finished.length}</span>}
        {failed && running.length === 0 && <Dot tone="bad" />}
      </PopoverTrigger>
      <PopoverContent className="max-h-96 w-96 gap-2 overflow-y-auto" align="end">
        <PopoverHeader><PopoverTitle>{title}</PopoverTitle></PopoverHeader>
        <Part title={copy.chatStateRunning(locale)} lines={running} action={stopAll && running.length > 1 && <Button variant="ghost" size="xs" onClick={stopAll}>{copy.chatStopAll(locale)}</Button>} />
        <Part title={copy.chatSubagentFinished(locale)} lines={finished} action={clear && <Button variant="ghost" size="xs" onClick={clear}>{copy.chatClear(locale)}</Button>} />
      </PopoverContent>
    </Popover>
  );
}

function Part({ title, lines, action }: { title: string; lines: Line[]; action: ReactNode }) {
  if (lines.length === 0) return null;
  return (
    <section>
      <div className="flex h-7 items-center justify-between text-xs text-muted-foreground"><h3>{title} · {lines.length}</h3>{action}</div>
      <ul>
        {lines.map(({ id, title: name, detail, stop, open }) => (
          <li key={id} className="flex items-center gap-2 text-sm">
            <PickLine words={name} detail={detail} off={open === undefined} pick={open} />
            {stop && <Button variant="outline" size="xs" aria-label={copy.chatStopTask(locale, { name })} onClick={stop}>{copy.chatStop(locale)}</Button>}
          </li>
        ))}
      </ul>
    </section>
  );
}
