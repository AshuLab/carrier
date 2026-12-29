import { EraserIcon, GitForkIcon, PlayIcon, RefreshCwIcon, ShieldCheckIcon, ShieldXIcon, ShrinkIcon, SquareIcon, TriangleAlertIcon } from '@/components/icons';
import type { ReactNode } from 'react';
import type { Glow } from '@/components/GlowEdge';
import { Notice } from '@/components/Notice';
import type { ChatCommand } from '../../../../src/client/connection/protocol.ts';
import type { FeedRow, Row, TurnSummary } from '../../core/chat/feed/rows.ts';
import { codedWords } from '../../../../src/client/copy/coded.ts';
import * as copy from '../../../../src/client/copy/copy.generated.ts';
import type { AgentAccount } from '../../core/host/accounts.ts';
import type { HostConnection } from '../../../../src/client/host/host.ts';
import { answerMessage } from '../../core/chat/feed/handed.ts';
import type { Preferences } from '../../../../src/client/preferences/preferences.generated.ts';
import { modelWords } from '../fleet/epic/timeline-agents.ts';
import { AgentMessage, type FilesOfMessage } from './AgentMessage.tsx';
import { AgentSwitch } from './AgentSwitch.tsx';
import { Cut } from './Cut.tsx';
import { durationWords, tokenWords } from './figures.ts';
import type { Elsewhere } from './ConversationPage.tsx';
import { HandedBack, HandedOver } from './HandedRow.tsx';
import { PageCard } from './PageCard.tsx';
import { PersonRow } from './PersonRow.tsx';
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
  elsewhere: Elsewhere;
  titleThere(serverId: string, sessionId: string): string | undefined;
  /** In the browser; absent when the session is of another machine. */
  openPage?(page: string): void;
  /** Sends again what the person said last. */
  retry?(): void;
  commands: ChatCommand[];
  accountOf(agent: string): AgentAccount;
  /** The title of another session, while it is known. */
  titleOf: TitleOf;
};
type Props = { row: FeedRow; turn?: Turn; isLast: boolean; /** The agent is at it now, or waits there for the person. */ live?: Glow; chosen: Preferences; actions: ItemActions };

/** One row of a conversation. */
export function FeedItem({ row, turn, isLast, live, chosen, actions }: Props): ReactNode {
  const { host, sessionId, agent = '', files, isBusy, quote, fork, send, openSession, elsewhere, titleThere, openPage, titleOf, retry, commands, accountOf } = actions;
  switch (row.row) {
    case 'user':
      return <PersonRow row={row} openHere={files.folder === undefined ? undefined : files.openHere} {...{ host, chosen, quote, elsewhere, titleThere }} named={{ commands, accountOf, titleOf, openSession }} />;
    case 'agent':
      return <AgentMessage row={row} turn={turn} isLast={isLast} chosen={chosen} quote={quote} fork={fork && row.forkAt !== undefined ? () => fork(row.forkAt!) : undefined} {...files} />;
    case 'tools':
      return <ToolRun run={row} live={live} chosen={chosen} {...{ openSession, titleOf }} />;
    case 'turnEnd':
      return row.summary.ms !== undefined && <p className="text-xs text-muted-foreground tabular-nums">{[row.summary.model && modelWords(row.summary.model), durationWords(row.summary.ms)].filter(Boolean).join(' · ')}</p>;
    case 'approval':
      return <Decided row={row} />;
    case 'stopped':
      return <Cut icon={<SquareIcon className="fill-current text-amber-500" />} title={copy.chatStoppedTurn(locale)} action={isLast && isBusy === false && send && { icon: <PlayIcon />, words: copy.chatContinue(locale), run: () => send(copy.chatContinue(locale)) }} />;
    case 'error':
      return <Cut icon={<TriangleAlertIcon className="text-destructive" />} title={agent ? copy.chatFailedTurn(locale, { agent: accountOf(agent).label }) : copy.chatFailedTurnUnnamed(locale)} error={row.event.text} action={isLast && isBusy === false && retry && { icon: <RefreshCwIcon />, words: copy.pieceTryAgain(locale), run: retry }} />;
    case 'compacted':
      return <Compacted row={row} agent={accountOf(agent).label} />;
    case 'cleared':
      return <Cut icon={<EraserIcon className="text-primary" />} title={copy.chatClearedTitle(locale)} notes={[row.freed ? copy.chatClearedFreed(locale, { tokens: tokenWords(row.freed) }) : undefined]} detail={copy.chatClearedDetail(locale, { agent: accountOf(agent).label })} />;
    case 'notice':
      return <Said row={row} accountOf={accountOf} />;
    case 'page':
      return <PageCard {...row} {...{ host, sessionId }} inBrowser={openPage && (() => openPage(row.page))} />;
    case 'handedOver':
      return <HandedOver row={row} open={row.serverId ? elsewhere(row.serverId)?.open : openSession} />;
    case 'handedBack':
      return <HandedBack row={row} isBusy={isBusy || send === undefined} open={row.event.serverId ? elsewhere(row.event.serverId)?.open : openSession} read={() => send?.(answerOf(row))} />;
  }
}

const answerOf = ({ event }: Row<'handedBack'>) => {
  const args = { title: event.title || copy.chatReferenceUntitled(locale), answer: '' };
  const words = (event.outcome === 'failed' ? copy.chatHandBackMessageFailed(locale, args) : copy.chatHandBackMessageAnswered(locale, args)).trimEnd();
  return answerMessage(words, event);
};

/** What the person decided of an approval; one that waits is over the box. */
function Decided({ row: { state, event, choiceId, answers } }: { row: Row<'approval'> }) {
  const what = [event.tool, event.arg].filter(Boolean).join(' ');
  const choice = event.choices.find(({ id }) => id === choiceId);
  const Icon = choice?.allow ? ShieldCheckIcon : ShieldXIcon;
  if (state !== 'answered') return <Quiet>{copy.chatApprovalNoLongerWaiting(locale, { what })}</Quiet>;
  const words = event.questions ? (choice?.allow ? copy.chatDecidedAnswered(locale) : copy.chatDecidedSkipped(locale))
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
  if (error !== undefined) return <Cut icon={<TriangleAlertIcon className="text-destructive" />} title={copy.chatCompactionFailedTitle(locale)} detail={copy.chatCompactionUnchanged(locale, { error })} />;
  const isAuto = trigger === 'auto';
  const sizes = after === undefined ? undefined : before === undefined ? copy.chatCompactionLeft(locale, { after: tokenWords(after) }) : copy.chatCompactionSizes(locale, { before: tokenWords(before), after: tokenWords(after) });
  const saved = before && after !== undefined && after < before ? `−${Math.round((1 - after / before) * 100)}%` : undefined;
  const kind = isAuto ? 'auto' : 'manual';
  return <Cut icon={<ShrinkIcon className="text-primary" />} title={copy.chatCompactedTitle(locale)} notes={[[isAuto && copy.chatCompactionAuto(locale), sizes].filter(Boolean).join(' · '), saved]} detail={copy.chatCompactionDetail(locale, { kind: ms === undefined ? kind : `${kind}Took`, agent, duration: durationWords(ms ?? 0) })} />;
}

const titles: Record<string, string> = {
  mcpNotStarted: copy.chatNoticeToolsUnavailable(locale), mcpNotUsed: copy.chatNoticeToolsUnavailable(locale), startedFromFetched: copy.chatNoticeOlderStart(locale), startedFromLocal: copy.chatNoticeOlderStart(locale),
  projectNotAdded: copy.chatNoticeProjectNotAdded(locale), actionsNotRun: copy.chatNoticeActionsNotRun(locale), actionWentOn: copy.chatNoticeActionWentOn(locale), forkedByHandoff: copy.chatNoticeForkByHandoff(locale), forkLeftOut: copy.chatNoticeForkLeftOut(locale), leftOutOfSnapshot: copy.chatNoticeForkWillLack(locale),
};
/** What the host said between the messages. */
function Said({ row: { event }, accountOf }: { row: Row<'notice'>; accountOf: ItemActions['accountOf'] }) {
  const { switched, params = {} } = event;
  if (switched) return <AgentSwitch switched={switched} accountOf={accountOf} />;
  const text = codedWords(locale, event.text, event.code, event.params);
  const code = event.code?.replace('session.notice.', '') ?? '';
  if (code === 'conversationLost') return <Cut icon={<TriangleAlertIcon className="text-amber-500" />} title={copy.chatNoticeConversationLost(locale)} detail={text} />;
  const hasFiles = code === 'forked';
  if ((hasFiles || code === 'forkedWithoutFiles') && typeof params.title === 'string' && typeof params.turn === 'number') return <Cut icon={<GitForkIcon className={hasFiles ? 'text-primary' : 'text-amber-500'} />} title={copy.chatForkedTitle(locale)} notes={[params.title, copy.chatForkedTurn(locale, { turn: params.turn })]} detail={hasFiles ? undefined : copy.chatForkedWithoutFiles(locale)} />;
  return titles[code] ? <Notice title={titles[code]}>{text}</Notice> : <Quiet>{text}</Quiet>;
}

const Quiet = ({ children }: { children: string }) => <p className="line-clamp-2 text-xs text-muted-foreground select-text">{children}</p>;
