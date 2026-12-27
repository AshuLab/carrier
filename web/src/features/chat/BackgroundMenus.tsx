import { BotIcon, SquareTerminalIcon, MessagesSquareIcon, WorkflowIcon, type LucideIcon } from 'lucide-react';
import type { ReactNode } from 'react';
import { Button } from '@/components/ui/button';
import { Popover, PopoverContent, PopoverHeader, PopoverTitle, PopoverTrigger } from '@/components/ui/popover';
import { Spinner } from '@/components/ui/spinner';
import type { BackgroundWork, ClearedWork } from '../../core/chat/background.ts';
import type { HandedOut } from '../../core/chat/feed/handed.ts';
import * as copy from '../../core/copy/copy.generated.ts';
import { durationWords } from './figures.ts';
import { Timer } from './ToolRun.tsx';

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
  return (
    <>
      <Menu
        Icon={BotIcon}
        title={copy.chatSubagentsListSpoken(locale)}
        failed={subagents.finished.some(({ status }) => status === 'failed')}
        running={subagents.running.map(({ id, taskId, title, type, startedAt }) => ({ id, title: title || type || copy.chatSubagentTypeDefault(locale), detail: <Timer since={startedAt} />, stop: () => stop([taskId]), open: () => openSubagent(id) }))}
        finished={subagents.finished.map(({ id, title, type, status, startedAt, endedAt }) => ({ id, title: title || type || copy.chatSubagentTypeDefault(locale), detail: `${ended[status as keyof typeof ended]} · ${durationWords((endedAt ?? startedAt) - startedAt)}`, open: () => openSubagent(id) }))}
        stopAll={() => stop(subagents.running.map(({ taskId }) => taskId))}
        clear={() => cleared.clearSubagents(work)}
      />
      <Menu Icon={WorkflowIcon} title={copy.chatProviderRunsListSpoken(locale)} {...handed(runs)} />
      <Menu Icon={MessagesSquareIcon} title={copy.sidebarSessions(locale)} {...handed(created)} />
      <Menu
        Icon={SquareTerminalIcon}
        title={copy.chatProcessesListSpoken(locale)}
        failed={processes.ended.some(({ state }) => state === 'failed')}
        running={processes.running.map(({ id, description, startedAt }) => ({ id, title: description, detail: <Timer since={startedAt} />, stop: () => stop([id]) }))}
        finished={processes.ended.map(({ taskId, text, state, ms }) => ({ id: taskId, title: text, detail: `${ended[state]} · ${durationWords(ms)}` }))}
        stopAll={() => stop(processes.running.map(({ id }) => id))}
        clear={() => cleared.clearProcesses(work)}
      />
    </>
  );
}

function Menu({ Icon, title, running, finished, failed, stopAll, clear }: { Icon: LucideIcon; title: string; running: Line[]; finished: Line[]; failed: boolean; stopAll?(): void; clear?(): void }) {
  if (running.length + finished.length === 0) return null;
  return (
    <Popover>
      <PopoverTrigger render={<Button variant="ghost" size="sm" aria-label={`${title}, ${running.length + finished.length}`} title={title} />}>
        {running.length > 0 ? <Spinner /> : <Icon />}{running.length || finished.length}
        {failed && <span className="size-1.5 rounded-full bg-destructive" />}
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
            <button className="flex min-w-0 flex-1 items-baseline gap-2 rounded-md px-2 py-1.5 text-left outline-none enabled:hover:bg-accent enabled:focus-visible:bg-accent" disabled={open === undefined} onClick={open}>
              <span className="truncate">{name}</span><span className="ml-auto shrink-0 text-xs text-muted-foreground tabular-nums">{detail}</span>
            </button>
            {stop && <Button variant="outline" size="xs" aria-label={copy.chatStopTask(locale, { name })} onClick={stop}>{copy.chatStop(locale)}</Button>}
          </li>
        ))}
      </ul>
    </section>
  );
}
