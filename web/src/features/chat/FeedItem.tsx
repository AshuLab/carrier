import { CircleAlertIcon, EraserIcon, InfoIcon, OctagonPauseIcon, ShieldCheckIcon, ShieldXIcon, ShrinkIcon, ArrowLeftRightIcon, GitForkIcon } from '@/components/icons';
import type { ReactNode } from 'react';
import type { Glow } from '@/components/GlowEdge';
import { Problem } from '@/components/Notice';
import { Bubble, BubbleContent } from '@/components/ui/bubble';
import { Button } from '@/components/ui/button';
import { Message, MessageContent, MessageHeader } from '@/components/ui/message';
import type { FeedRow, Row, TurnSummary } from '../../core/chat/feed/rows.ts';
import { codedWords } from '../../core/copy/coded.ts';
import * as copy from '../../core/copy/copy.generated.ts';
import type { HostConnection } from '../../core/host/host.ts';
import { answerMessage } from '../../core/chat/feed/handed.ts';
import type { Preferences } from '../../core/preferences/preferences.generated.ts';
import { modelWords } from '../fleet/epic/timeline-agents.ts';
import { SentMessage } from '../message/SentMessage.tsx';
import { AgentMessage, type FilesOfMessage } from './AgentMessage.tsx';
import { Cut } from './Cut.tsx';
import { durationWords, tokenWords } from './figures.ts';
import { HandedBack, HandedOver } from './HandedRow.tsx';
import { PageCard } from './PageCard.tsx';
import { ToolRun } from './ToolRun.tsx';
import type { TitleOf } from './tool-words.ts';

const locale = navigator.language;
export type Turn = { summary: TurnSummary; at?: number };
export type ItemActions = {
  host: HostConnection;
  sessionId: string;
  agent?: string;
  files: FilesOfMessage;
  isBusy: boolean;
  /** Absent where nothing can be written: the work of a subagent, an archived session. */
  quote?(words: string): void;
  fork?(eventId: number): void;
  send?(message: string): void;
  openSession(sessionId: string): void;
  openSubagent(callId: string): void;
  /** The title of another session, while it is known. */
  titleOf: TitleOf;
};
type Props = { row: FeedRow; turn?: Turn; isLast: boolean; /** The agent is at it now, or waits there for the person. */ live?: Glow; chosen: Preferences; actions: ItemActions };

/** One row of a conversation. */
export function FeedItem({ row, turn, isLast, live, chosen, actions }: Props): ReactNode {
  const { host, sessionId, agent = '', files, isBusy, quote, fork, send, openSession, openSubagent, titleOf } = actions;
  switch (row.row) {
    case 'user':
      return (
        <Message align="end">
          <MessageContent>
            {row.event.from && <MessageHeader><Button variant="link" size="xs" onClick={() => openSession(row.event.from!.sessionId)}>{copy.chatReferenceSentFrom(locale, { title: row.event.from.title })}</Button></MessageHeader>}
            <Bubble align="end" variant="secondary"><BubbleContent><SentMessage host={host} openHere={files.folder === undefined ? undefined : files.openHere} message={row.event.command ? `/${row.event.command} ${row.event.text}`.trim() : row.event.text} /></BubbleContent></Bubble>
          </MessageContent>
        </Message>
      );
    case 'agent':
      return <AgentMessage row={row} turn={turn} isLast={isLast} chosen={chosen} quote={quote} fork={fork && row.forkAt !== undefined ? () => fork(row.forkAt!) : undefined} {...files} />;
    case 'tools':
      return <ToolRun run={row} live={live} chosen={chosen} {...{ openSubagent, openSession, titleOf }} />;
    case 'turnEnd':
      return row.summary.ms !== undefined && <p className="text-xs text-muted-foreground tabular-nums">{[row.summary.model && modelWords(row.summary.model), durationWords(row.summary.ms)].filter(Boolean).join(' · ')}</p>;
    case 'approval':
      return <Decided row={row} />;
    case 'stopped':
      return <Cut icon={<OctagonPauseIcon />} action={send && isBusy === false && isLast && <Button variant="outline" size="sm" onClick={() => send(copy.chatContinue(locale))}>{copy.chatContinue(locale)}</Button>}>{copy.chatStoppedTurn(locale)}</Cut>;
    case 'error':
      return (
        <Problem title={agent ? copy.chatFailedTurn(locale, { agent }) : copy.chatFailedTurnUnnamed(locale)} action={send && isBusy === false && isLast && <Button variant="outline" size="sm" onClick={() => send(copy.chatContinue(locale))}>{copy.chatContinue(locale)}</Button>}>{row.event.text}</Problem>
      );
    case 'compacted':
      return <Compacted row={row} agent={agent} />;
    case 'cleared':
      return <Cut icon={<EraserIcon />} detail={copy.chatClearedDetail(locale, { agent })}>{[copy.chatClearedTitle(locale), row.freed && copy.chatClearedFreed(locale, { tokens: tokenWords(row.freed) })].filter(Boolean).join(' · ')}</Cut>;
    case 'notice':
      return <Notice row={row} />;
    case 'page':
      return <PageCard {...row} {...{ host, sessionId }} />;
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

const titles: Record<string, string> = {
  conversationLost: copy.chatNoticeConversationLost(locale), mcpNotStarted: copy.chatNoticeToolsUnavailable(locale), mcpNotUsed: copy.chatNoticeToolsUnavailable(locale), startedFromFetched: copy.chatNoticeOlderStart(locale), startedFromLocal: copy.chatNoticeOlderStart(locale),
  projectNotAdded: copy.chatNoticeProjectNotAdded(locale), actionsNotRun: copy.chatNoticeActionsNotRun(locale), actionWentOn: copy.chatNoticeActionWentOn(locale), forkedByHandoff: copy.chatNoticeForkByHandoff(locale), forkLeftOut: copy.chatNoticeForkLeftOut(locale), leftOutOfSnapshot: copy.chatNoticeForkWillLack(locale),
};
function Notice({ row: { event } }: { row: Row<'notice'> }) {
  const { switched, code = '' } = event;
  const text = codedWords(locale, event.text, event.code, event.params);
  if (switched) return <Cut icon={<ArrowLeftRightIcon />} detail={copy.chatHandoffDetail(locale, { agent: switched.to })}>{switched.from} → {switched.to}</Cut>;
  if (code === 'session.notice.forked') return <Cut icon={<GitForkIcon />} detail={text}>{copy.chatForkedTitle(locale)}</Cut>;
  const title = titles[code.replace('session.notice.', '')];
  return title ? <Cut icon={<InfoIcon />} detail={text}>{title}</Cut> : <Cut icon={<InfoIcon />}>{text}</Cut>;
}
