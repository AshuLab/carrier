import { ArrowUpRightIcon, CornerDownLeftIcon } from 'lucide-react';
import { Badge } from '@/components/ui/badge';
import { Button } from '@/components/ui/button';
import { Card, CardContent, CardDescription, CardHeader, CardTitle, CardAction } from '@/components/ui/card';
import { Spinner } from '@/components/ui/spinner';
import type { Reading, Row } from '../../core/chat/feed/rows.ts';
import * as copy from '../../core/copy/copy.generated.ts';
import { Markdown } from './Markdown.tsx';

const locale = navigator.language;

/** What the agent gave to another: a session it made or a run on another agent. */
export function HandedOver({ row, open }: { row: Row<'handedOver'>; open(sessionId: string): void }) {
  const { made, agent, model, effort, task, to, status, problem } = row;
  return (
    <Card size="sm">
      <CardHeader>
        <CardTitle className="flex items-center gap-2">{status === 'running' ? <Spinner /> : <ArrowUpRightIcon className="size-4" />}{made === 'session' ? copy.chatHandOverSession(locale) : copy.chatHandOverRun(locale)} {made === 'run' && agent}</CardTitle>
        <CardDescription>{[made === 'session' && agent, model, effort].filter(Boolean).join(' · ')}</CardDescription>
        {to && <CardAction><Button variant="outline" size="sm" onClick={() => open(to)}>{copy.chatReferenceOpen(locale)}</Button></CardAction>}
      </CardHeader>
      {(task || problem) && <CardContent className="flex flex-col gap-2">{task && <p className="line-clamp-6 whitespace-pre-wrap">{task}</p>}{problem && <p role="alert" className="text-destructive">{problem}</p>}</CardContent>}
    </Card>
  );
}

const readings: Record<Exclude<Reading, 'unread'>, string> = { pending: copy.chatHandBackWaiting(locale), waiting: copy.chatHandBackWaiting(locale), read: copy.chatHandBackRead(locale), sent: copy.chatHandBackSent(locale) };

/** What came back from one of them. `read` gives the agent an answer it was never told. */
export function HandedBack({ row: { event, reading }, isBusy, open, read }: { row: Row<'handedBack'>; isBusy: boolean; open(sessionId: string): void; read(): void }) {
  const { title, outcome, answer, session, run } = event;
  const state = { ok: copy.chatHandBackAnswered(locale), failed: copy.chatFailed(locale), needs_you: copy.chatDelegationNeedsYou(locale) }[outcome];
  return (
    <Card size="sm">
      <CardHeader>
        <CardTitle className="flex items-center gap-2"><CornerDownLeftIcon className="size-4" /><span className="truncate">{title || copy.chatReferenceUntitled(locale)}</span><Badge variant={outcome === 'failed' ? 'destructive' : 'secondary'}>{state}</Badge></CardTitle>
        {reading && reading !== 'unread' && <CardDescription>{readings[reading]}</CardDescription>}
        <CardAction><Button variant="outline" size="sm" onClick={() => open(session)}>{run ? copy.chatHandBackViewRun(locale) : copy.chatReferenceOpen(locale)}</Button></CardAction>
      </CardHeader>
      <CardContent className="flex max-h-80 flex-col items-start gap-3 overflow-y-auto">
        <Markdown text={answer} />
        {reading === 'unread' && <Button size="sm" disabled={isBusy} title={isBusy ? copy.chatHandBackReadItBusy(locale) : undefined} onClick={read}>{copy.chatHandBackReadIt(locale)}</Button>}
      </CardContent>
    </Card>
  );
}
