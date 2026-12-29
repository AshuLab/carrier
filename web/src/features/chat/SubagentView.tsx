import { cn } from 'cn';
import { useState } from 'react';
import { CheckIcon, ChevronDownIcon, ChevronLeftIcon, OctagonAlertIcon, SquareIcon } from '@/components/icons';
import { Dot } from '@/components/Dot';
import { Button } from '@/components/ui/button';
import { Card } from '@/components/ui/card';
import { Spinner } from '@/components/ui/spinner';
import { useNow } from '@/hooks/use-now';
import { useOverflow } from '@/hooks/use-overflow';
import type { SubagentWork } from '../../core/chat/feed/launched.ts';
import type { Subagent } from '../../core/chat/feed/rows.ts';
import * as copy from '../../../../src/client/copy/copy.generated.ts';
import { Feed, widthOf, type FeedProps } from './Feed.tsx';
import { durationWords } from './figures.ts';
import { Markdown } from './Markdown.tsx';
import { ReadOnlyNote } from './ReadOnlyNote.tsx';

const locale = navigator.language;
type Props = { work: SubagentWork; /** To the conversation. */ back(): void; feed: Omit<FeedProps, 'rows' | 'before' | 'after' | 'opensAt'> };

export const subagentTitle = ({ title, type }: Subagent) => title || type || copy.chatSubagentTypeDefault(locale);

/** The work of one subagent in the place of the conversation: it is only read. The page's header says what it is and how it goes. */
export function SubagentView({ work: { subagent, brief, rows }, back, feed }: Props) {
  return (
    <>
      <Feed
        {...feed}
        rows={rows}
        opensAt="start"
        before={brief && <Brief text={brief} />}
        after={(subagent.report || subagent.status === 'failed') && <Result text={subagent.report} hasFailed={subagent.status === 'failed'} />}
      />
      <div className={cn(widthOf(feed.chosen), 'shrink-0 px-4 py-3 md:px-10')}>
        <ReadOnlyNote words={copy.chatSubagentReadOnly(locale)}><Button variant="secondary" size="sm" onClick={back}><ChevronLeftIcon />{copy.chatSubagentBackToChat(locale)}</Button></ReadOnlyNote>
      </div>
    </>
  );
}

/** How it goes, first in the capsule of the header. */
export function SubagentState({ subagent: { status, startedAt, endedAt } }: { subagent: Subagent }) {
  const isRunning = status === 'running';
  const now = useNow(isRunning);
  const states = {
    running: () => (now > startedAt ? copy.chatStateRunningFor(locale, { time: durationWords(now - startedAt) }) : copy.chatStateRunning(locale)),
    completed: () => copy.chatStateFinishedIn(locale, { time: durationWords((endedAt ?? startedAt) - startedAt) }),
    failed: () => copy.chatFailed(locale),
    stopped: () => copy.chatSubagentStopped(locale),
  };
  const marks = { running: <Spinner aria-hidden className="size-2.5" />, completed: <Dot tone="good" />, failed: <Dot tone="bad" />, stopped: <SquareIcon className="size-2 fill-current text-muted-foreground" /> };
  return <span className="flex h-7 items-center gap-1.5 px-2.5 text-[0.8125rem] font-medium whitespace-nowrap tabular-nums">{marks[status]}{states[status]()}</span>;
}

/** Stops the one that is on screen, last in the capsule of the header. */
export const StopSubagent = ({ stop }: { stop(): void }) => (
  <Button variant="ghost" size="sm" title={copy.epicsToolbarStopSubagentHelp(locale)} onClick={stop}><SquareIcon className="size-3! fill-current text-destructive" />{copy.epicsToolbarStop(locale)}</Button>
);

/** What it was asked: two lines until it is opened. */
function Brief({ text }: { text: string }) {
  const [isOpen, setOpen] = useState(false);
  const { cut, overflows } = useOverflow<HTMLParagraphElement>(isOpen === false);
  return (
    <Card size="sm" className="gap-0 py-0" role="group" aria-label={copy.chatSubagentBrief(locale)}>
      <div className="flex h-7.5 items-center border-b pr-1 pl-3">
        <h3 className="flex-1 text-[0.78125rem] font-semibold">{copy.chatSubagentBrief(locale)}</h3>
        {overflows && <Button variant="ghost" size="xs" aria-expanded={isOpen} aria-label={isOpen ? copy.chatSubagentBriefCollapseSpoken(locale) : copy.chatSubagentBriefExpandSpoken(locale)} onClick={() => setOpen(!isOpen)}>{isOpen ? copy.chatSubagentBriefShowLess(locale) : copy.chatSubagentBriefShowMore(locale)}<ChevronDownIcon className={isOpen ? 'rotate-180' : undefined} /></Button>}
      </div>
      <div className="px-3 py-2.5"><p ref={cut} className={cn('wrap-anywhere whitespace-pre-wrap', isOpen || 'line-clamp-2')}>{text}</p></div>
    </Card>
  );
}

/** What it answered: six lines until it is opened. */
function Result({ text, hasFailed }: { text?: string; hasFailed: boolean }) {
  const [isOpen, setOpen] = useState(false);
  const { cut, overflows } = useOverflow<HTMLDivElement>(isOpen === false);
  return (
    <Card size="sm" className="gap-0 py-0" role="group" aria-label={copy.chatSubagentResult(locale)}>
      <div className={cn('flex h-7.5 items-center gap-2.5 px-2.5 text-[0.78125rem]', hasFailed && 'text-destructive')}>
        {hasFailed ? <OctagonAlertIcon className="size-4" /> : <CheckIcon className="size-4 text-green-600 dark:text-green-500" />}
        <h3 className="flex-1 font-semibold">{copy.chatSubagentResult(locale)}</h3>
        {hasFailed && <span className="font-medium">{copy.chatFailed(locale)}</span>}
      </div>
      {text && <div ref={cut} className={cn('border-t', isOpen || 'max-h-[calc(6lh+1.25rem)] overflow-hidden')}><div className="px-3 py-2.5"><Markdown text={text} /></div></div>}
      {text && overflows && <Button variant="ghost" className="h-7.5 justify-between rounded-none border-0 border-t border-border px-3 text-xs font-normal text-muted-foreground" aria-expanded={isOpen} onClick={() => setOpen(!isOpen)}>{isOpen ? copy.chatSubagentResultShowLess(locale) : copy.chatSubagentResultShowMore(locale)}<ChevronDownIcon className={isOpen ? 'rotate-180' : undefined} /></Button>}
    </Card>
  );
}
