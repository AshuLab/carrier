import { ArrowLeftIcon } from '@/components/icons';
import { Badge } from '@/components/ui/badge';
import { Button } from '@/components/ui/button';
import { Card, CardContent, CardDescription, CardHeader } from '@/components/ui/card';
import type { SubagentWork } from '../../core/chat/feed/launched.ts';
import * as copy from '../../core/copy/copy.generated.ts';
import { Feed, type FeedProps } from './Feed.tsx';
import { Markdown } from './Markdown.tsx';

const locale = navigator.language;
const states = { running: copy.chatStateRunning(locale), completed: copy.chatSubagentFinished(locale), failed: copy.chatFailed(locale), stopped: copy.chatSubagentStopped(locale) };

/** The work of one subagent in the place of the conversation: it is only read. */
export function SubagentView({ work: { subagent, brief, rows }, back, feed }: { work: SubagentWork; back(): void; feed: Omit<FeedProps, 'rows' | 'before' | 'after'> }) {
  const { title, type, status, report } = subagent;
  return (
    <>
      <div className="flex shrink-0 items-center gap-2 border-b px-3 py-2">
        <Button variant="ghost" size="sm" onClick={back}><ArrowLeftIcon />{copy.chatSubagentBackToChat(locale)}</Button>
        <h2 className="truncate text-sm font-medium">{title || type || copy.chatSubagentTypeDefault(locale)}</h2>
        <Badge variant={status === 'failed' ? 'destructive' : 'secondary'}>{states[status]}</Badge>
      </div>
      <Feed
        {...feed}
        rows={rows}
        before={brief && <Card size="sm"><CardHeader><CardDescription>{copy.chatSubagentBrief(locale)}</CardDescription></CardHeader><CardContent className="max-h-60 overflow-y-auto whitespace-pre-wrap">{brief}</CardContent></Card>}
        after={report && <Card size="sm"><CardHeader><CardDescription>{copy.chatSubagentResult(locale)}</CardDescription></CardHeader><CardContent><Markdown text={report} /></CardContent></Card>}
      />
      <p className="shrink-0 border-t p-3 text-center text-xs text-muted-foreground">{copy.chatSubagentReadOnly(locale)}</p>
    </>
  );
}
