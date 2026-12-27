import { CircleAlertIcon, EraserIcon, InfoIcon, OctagonPauseIcon, ShieldCheckIcon, ShieldXIcon, ShrinkIcon, ArrowLeftRightIcon, GitForkIcon } from 'lucide-react';
import type { ReactNode } from 'react';
import { Alert, AlertAction, AlertDescription, AlertTitle } from '@/components/ui/alert';
import { Bubble, BubbleContent } from '@/components/ui/bubble';
import { Button } from '@/components/ui/button';
import { Message, MessageContent, MessageHeader } from '@/components/ui/message';
import type { FeedRow, Row, TurnSummary } from '../../core/chat/feed/rows.ts';
import * as copy from '../../core/copy/copy.generated.ts';
import type { HostConnection } from '../../core/host/host.ts';
import { answerMessage } from '../../core/chat/feed/handed.ts';
import type { Preferences } from '../../core/preferences/preferences.generated.ts';
import { SentMessage } from '../message/SentMessage.tsx';
import { AgentMessage, type FilesOfMessage } from './AgentMessage.tsx';
import { Cut } from './Cut.tsx';
import { durationWords, tokenWords } from './figures.ts';
import { HandedBack, HandedOver } from './HandedRow.tsx';
import { ToolRun } from './ToolRun.tsx';

const locale = navigator.language;
export type Turn = { summary: TurnSummary; at?: number };
export type ItemActions = {
  host: HostConnection;
  agent?: string;
  files: FilesOfMessage;
  isBusy: boolean;
  /** Absent where nothing can be written: the work of a subagent, an archived session. */
  quote?(words: string): void;
  fork?(eventId: number): void;
  send?(message: string): void;
  openSession(sessionId: string): void;
  openSubagent(callId: string): void;
};
type Props = { row: FeedRow; turn?: Turn; isLast: boolean; chosen: Preferences; actions: ItemActions };

/** One row of a conversation. */
export function FeedItem({ row, turn, isLast, chosen, actions }: Props): ReactNode {
  const { host, agent = '', files, isBusy, quote, fork, send, openSession, openSubagent } = actions;
  switch (row.row) {
    case 'user':
      return (
        <Message align="end">
          <MessageContent>
            {row.event.from && <MessageHeader><Button variant="link" size="xs" onClick={() => openSession(row.event.from!.sessionId)}>{copy.chatReferenceSentFrom(locale, { title: row.event.from.title })}</Button></MessageHeader>}
            <Bubble align="end" variant="secondary"><BubbleContent><SentMessage host={host} message={row.event.command ? `/${row.event.command} ${row.event.text}`.trim() : row.event.text} /></BubbleContent></Bubble>
          </MessageContent>
        </Message>
      );
    case 'agent':
      return <AgentMessage row={row} turn={turn} isLast={isLast} chosen={chosen} quote={quote && (() => quote(row.text))} fork={fork && row.forkAt !== undefined ? () => fork(row.forkAt!) : undefined} {...files} />;
    case 'tools':
      return <ToolRun run={row} chosen={chosen} openSubagent={openSubagent} />;
    case 'turnEnd':
      return row.summary.ms !== undefined && <p className="text-xs text-muted-foreground tabular-nums">{[row.summary.model, durationWords(row.summary.ms)].filter(Boolean).join(' · ')}</p>;
    case 'approval':
      return <Decided row={row} />;
    case 'stopped':
      return <Cut icon={<OctagonPauseIcon />} action={send && isBusy === false && isLast && <Button variant="outline" size="sm" onClick={() => send(copy.chatContinue(locale))}>{copy.chatContinue(locale)}</Button>}>{copy.chatStoppedTurn(locale)}</Cut>;
    case 'error':
      return (
        <Alert variant="destructive">
          <CircleAlertIcon />
          <AlertTitle>{agent ? copy.chatFailedTurn(locale, { agent }) : copy.chatFailedTurnUnnamed(locale)}</AlertTitle>
          <AlertDescription className="whitespace-pre-wrap">{row.event.text}</AlertDescription>
          {send && isBusy === false && isLast && <AlertAction><Button variant="outline" size="sm" onClick={() => send(copy.chatContinue(locale))}>{copy.chatContinue(locale)}</Button></AlertAction>}
        </Alert>
      );
    case 'compacted':
      return <Compacted row={row} agent={agent} />;
    case 'cleared':
      return <Cut icon={<EraserIcon />} detail={copy.chatClearedDetail(locale, { agent })}>{[copy.chatClearedTitle(locale), row.freed && copy.chatClearedFreed(locale, { tokens: tokenWords(row.freed) })].filter(Boolean).join(' · ')}</Cut>;
    case 'notice':
      return <Notice row={row} />;
    case 'handedOver':
      return <HandedOver row={row} open={openSession} />;
    case 'handedBack':
      return <HandedBack row={row} isBusy={isBusy || send === undefined} open={openSession} read={() => send?.(answerOf(row))} />;
  }
}

const answerOf = ({ event }: Row<'handedBack'>) => {
  const args = { title: event.title || copy.chatReferenceUntitled(locale), answer: '' };
  const words = (event.outcome === 'failed' ? copy.chatHandBackMessageFailed(locale, args) : copy.chatHandBackMessageAnswered(locale, args)).trimEnd();
  return answerMessage(words, event);
};

/** What the person decided of an approval; one that waits is over the box. */
function Decided({ row: { state, event, choiceId, answers } }: { row: Row<'approval'> }) {
  if (state === 'waiting') return <p className="text-sm text-muted-foreground">{copy.chatToolWaitingForAnswer(locale)}</p>;
  const what = [event.tool, event.arg].filter(Boolean).join(' ');
  const choice = event.choices.find(({ id }) => id === choiceId);
  const Icon = choice?.allow ? ShieldCheckIcon : ShieldXIcon;
  const words = state === 'gone' ? copy.chatApprovalNoLongerWaiting(locale, { what })
    : event.questions ? (choice?.allow ? copy.chatDecidedAnswered(locale) : copy.chatDecidedSkipped(locale))
    : copy.chatDecidedChoice(locale, { verdict: choice?.allow ? 'allowed' : 'declined', what, choice: choice?.label ?? '' });
  return (
    <div className="flex gap-2 text-sm text-muted-foreground">
      <Icon className="mt-0.5 size-4 shrink-0" />
      <div className="min-w-0"><p className="line-clamp-2 break-words">{words}</p>{Object.entries(answers ?? {}).map(([question, said]) => <p key={question}>{question} <span className="text-foreground">{said}</span></p>)}</div>
    </div>
  );
}

function Compacted({ row: { event }, agent }: { row: Row<'compacted'>; agent: string }) {
  const { before, after, error, trigger, ms } = event;
  if (error !== undefined) return <Cut icon={<CircleAlertIcon />} detail={copy.chatCompactionUnchanged(locale, { error })}>{copy.chatCompactionFailedTitle(locale)}</Cut>;
  const sizes = after === undefined ? '' : before === undefined ? copy.chatCompactionLeft(locale, { after: tokenWords(after) }) : copy.chatCompactionSizes(locale, { before: tokenWords(before), after: tokenWords(after) });
  const kind = trigger === 'auto' ? 'auto' : 'manual';
  return <Cut icon={<ShrinkIcon />} detail={copy.chatCompactionDetail(locale, { kind: ms === undefined ? kind : `${kind}Took`, agent, duration: durationWords(ms ?? 0) })}>{[copy.chatCompactedTitle(locale), sizes].filter(Boolean).join(' · ')}</Cut>;
}

function Notice({ row: { event } }: { row: Row<'notice'> }) {
  const { switched, code = '', text } = event;
  if (switched) return <Cut icon={<ArrowLeftRightIcon />} detail={copy.chatHandoffDetail(locale, { agent: switched.to })}>{switched.from} → {switched.to}</Cut>;
  if (code === 'session.notice.forked') return <Cut icon={<GitForkIcon />} detail={text}>{copy.chatForkedTitle(locale)}</Cut>;
  return <Cut icon={<InfoIcon />}>{text}</Cut>;
}
