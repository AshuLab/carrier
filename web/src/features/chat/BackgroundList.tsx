import { cn } from 'cn';
import type { ReactNode } from 'react';
import { CheckIcon, ChevronRightIcon, SquareIcon, TriangleAlertIcon } from '@/components/icons';
import { Button } from '@/components/ui/button';
import * as copy from '../../../../src/client/copy/copy.generated.ts';
import { Timer } from './Timer.tsx';

const locale = navigator.language;
export type BackgroundLine = {
  id: string;
  title: string;
  state: 'running' | 'completed' | 'failed' | 'stopped';
  /** It is a command, in the letters of code. */
  isCode?: boolean;
  /** Under it: how it ended. */
  detail?: string;
  /** At its end: how long ago, or what it does. */
  end?: string;
  /** Since when it runs, counted at its end. */
  since?: number;
  stop?(): void;
  open?(): void;
};

export const PulsingDot = () => <span aria-hidden className="size-1.5 shrink-0 animate-pulse rounded-full bg-primary motion-reduce:animate-none" />;

const marks = { running: <PulsingDot />, completed: <CheckIcon className="size-3.5 text-green-600 dark:text-green-500" />, failed: <TriangleAlertIcon className="size-3.5 text-destructive" />, stopped: <SquareIcon className="size-2.5 fill-current text-muted-foreground" /> };

/** What runs, or what ended, of what a conversation left going. */
export function BackgroundPart({ title, isLive = false, lines, action }: { title: string; isLive?: boolean; lines: BackgroundLine[]; action?: { words: string; run(): void } | false }) {
  if (lines.length === 0) return null;
  return (
    <section className="flex flex-col gap-0.5">
      <div className={cn('flex h-7 items-center gap-2 px-2.5 text-[0.6875rem] font-semibold tracking-wide uppercase', isLive ? 'text-primary' : 'text-muted-foreground')}>
        {isLive ? <PulsingDot /> : <span aria-hidden className="size-1.5 rounded-full bg-muted-foreground/50" />}
        <h3>{title}</h3>
        {action && <Button variant="link" size="xs" className="ml-auto px-0 tracking-normal normal-case" onClick={action.run}>{action.words}</Button>}
      </div>
      <ul className="flex flex-col gap-0.5">{lines.map((line) => <Line key={line.id} line={line} />)}</ul>
    </section>
  );
}

function Line({ line: { title, state, isCode, detail, end, since, stop, open } }: { line: BackgroundLine }) {
  const isRunning = state === 'running';
  const says: ReactNode = (
    <>
      <span className="flex w-4 shrink-0 justify-center">{marks[state]}</span>
      <span className="flex min-w-0 flex-1 flex-col">
        <span className={cn('truncate', isCode && 'font-mono text-xs', isRunning && 'font-semibold')} title={title}>{title}</span>
        {detail && <span className="truncate text-xs text-muted-foreground">{detail}</span>}
      </span>
      <span className="shrink-0 text-xs text-muted-foreground tabular-nums">{since === undefined ? end : <Timer since={since} />}</span>
      {open && <ChevronRightIcon className="size-3.5 shrink-0 text-muted-foreground" />}
    </>
  );
  const look = cn('flex min-w-0 flex-1 items-center gap-2.5 px-2.5 text-left text-[0.8125rem]', detail ? 'h-10' : 'h-7.5');
  return (
    <li className={cn('group/line flex items-center rounded-lg', isRunning ? 'bg-primary/9' : 'opacity-75 hover:opacity-100')}>
      {open ? <Button variant="ghost" className={cn(look, 'font-normal')} onClick={open}>{says}</Button> : <div className={look}>{says}</div>}
      {stop && <Button variant="ghost" size="xs" className="mr-1 opacity-0 transition-opacity group-hover/line:opacity-100 focus-visible:opacity-100" aria-label={copy.chatStopTask(locale, { name: title })} onClick={stop}>{copy.chatStop(locale)}</Button>}
    </li>
  );
}
