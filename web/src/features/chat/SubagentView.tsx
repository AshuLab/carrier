import { useState } from 'react';
import { ArrowLeftIcon } from '@/components/icons';
import { Badge } from '@/components/ui/badge';
import { Button } from '@/components/ui/button';
import { Card, CardContent, CardDescription, CardHeader } from '@/components/ui/card';
import type { SubagentWork } from '../../core/chat/feed/launched.ts';
import * as copy from '../../core/copy/copy.generated.ts';
import { Feed, type FeedProps } from './Feed.tsx';
import { durationWords } from './figures.ts';
import { Markdown } from './Markdown.tsx';
import { Timer } from './Timer.tsx';

const locale = navigator.language;
const states = { running: copy.chatStateRunning(locale), completed: copy.chatSubagentFinished(locale), failed: copy.chatFailed(locale), stopped: copy.chatSubagentStopped(locale) };

/** The work of one subagent in the place of the conversation: it is only read. */
export function SubagentView({ work: { subagent, brief, rows }, back, stop, feed }: { work: SubagentWork; back(): void; stop(taskId: string): void; feed: Omit<FeedProps, 'rows' | 'before' | 'after'> }) {
  const { title, type, status, report, taskId, startedAt, endedAt } = subagent;
  return (
    <>
      <div className="flex shrink-0 items-center gap-2 border-b px-3 py-2">
        <Button variant="ghost" size="sm" onClick={back}><ArrowLeftIcon />{copy.chatSubagentBackToChat(locale)}</Button>
        <h2 className="truncate text-sm font-medium">{title || type || copy.chatSubagentTypeDefault(locale)}</h2>
        <Badge variant={status === 'failed' ? 'destructive' : 'secondary'}>{states[status]}</Badge>
        <span className="text-xs text-muted-foreground tabular-nums">{status === 'running' ? <Timer since={startedAt} /> : endedAt !== undefined && durationWords(endedAt - startedAt)}</span>
        {status === 'running' && <Button variant="outline" size="xs" className="ml-auto" onClick={() => stop(taskId)}>{copy.chatStop(locale)}</Button>}
      </div>
      <Feed
        {...feed}
        rows={rows}
        before={brief && <Brief text={brief} />}
        after={report && <Card size="sm"><CardHeader><CardDescription>{copy.chatSubagentResult(locale)}</CardDescription></CardHeader><CardContent><Markdown text={report} /></CardContent></Card>}
      />
      <p className="shrink-0 border-t p-3 text-center text-xs text-muted-foreground">{copy.chatSubagentReadOnly(locale)}</p>
    </>
  );
}

/** What it was asked, folded when it is long. */
function Brief({ text }: { text: string }) {
  const [isOpen, setOpen] = useState(false);
  const isLong = text.length > 400 || text.split('\n').length > 6;
  return (
    <Card size="sm">
      <CardHeader><CardDescription>{copy.chatSubagentBrief(locale)}</CardDescription></CardHeader>
      <CardContent className="flex flex-col items-start gap-2">
        <div className={isLong && isOpen === false ? 'line-clamp-6 whitespace-pre-wrap' : 'whitespace-pre-wrap'}>{text}</div>
        {isLong && <Button variant="outline" size="xs" aria-expanded={isOpen} aria-label={isOpen ? copy.chatSubagentBriefCollapseSpoken(locale) : copy.chatSubagentBriefExpandSpoken(locale)} onClick={() => setOpen(!isOpen)}>{isOpen ? copy.chatSubagentBriefShowLess(locale) : copy.chatSubagentBriefShowMore(locale)}</Button>}
      </CardContent>
    </Card>
  );
}
