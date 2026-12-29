import { ArrowRightIcon, BookIcon, BotIcon, CircleStopIcon, FileTextIcon, GlobeIcon, ImageIcon, ListIcon, MessageSquareIcon, PencilIcon, PlugIcon, SearchIcon, SendIcon, SparklesIcon, TerminalIcon, WrenchIcon } from '@/components/icons';
import { useState } from 'react';
import { CodePanel } from '@/components/CodePanel';
import { CodeText } from '@/components/CodeText';
import { FoldRow } from '@/components/FoldCard';
import { Button } from '@/components/ui/button';
import { CodeBlockLine } from '@/components/ui/code-block';
import { changeOf, sessionCall, stepKind } from '../../core/chat/call-steps.ts';
import { callStartsOpen } from '../../core/chat/look.ts';
import type { Call } from '../../core/chat/feed/rows.ts';
import * as copy from '../../../../src/client/copy/copy.generated.ts';
import type { Preferences } from '../../../../src/client/preferences/preferences.generated.ts';
import { ChangeList } from '../files/ChangeList.tsx';
import { Code } from './Code.tsx';
import { durationWords } from './figures.ts';
import { Timer } from './Timer.tsx';
import { callLabel, callSubject, resultWords, sessionDetail, type PartKind, type TitleOf } from './tool-words.ts';

const locale = navigator.language;
export const stepIcons: Record<PartKind, typeof WrenchIcon> = {
  thought: SparklesIcon, subagents: BotIcon,
  read: FileTextIcon, search: SearchIcon, edit: PencilIcon, shell: TerminalIcon, mcp: PlugIcon, skill: BookIcon, web: GlobeIcon, image: ImageIcon, other: WrenchIcon,
  'session-read': MessageSquareIcon, 'session-send': SendIcon, 'session-stop': CircleStopIcon, 'session-list': ListIcon,
};
const foldStatus = { running: 'running', failed: 'failed', ok: undefined, stopped: 'stopped' } as const;
/** Absent where no other session can be opened. */
export type OtherSessions = { titleOf?: TitleOf; openSession?(sessionId: string): void };
type Props = { call: Call; chosen: Preferences } & OtherSessions;

/** One call: what, on what and what it gave. */
export function CallStep({ call, chosen, titleOf, openSession }: Props) {
  const Icon = stepIcons[stepKind(call)];
  const { status, startedAt, endedAt } = call;
  const session = sessionCall(call);
  return (
    <FoldRow
      status={foldStatus[status]} icon={<Icon />} title={<>{callLabel(call)} <span className={session ? 'font-medium' : 'ml-1.5 font-mono font-normal'}>{callSubject(call, titleOf)}</span></>}
      time={status === 'running' ? <Timer since={startedAt} /> : <>{resultWords(call)}{endedAt !== undefined && endedAt - startedAt >= 1000 && <span>{durationWords(endedAt - startedAt)}</span>}</>}
      startsOpen={callStartsOpen(call, chosen)}
    >
      <Detail call={call} most={chosen['chat.outputLength']} />
      {openSession && session?.id !== undefined && titleOf?.(session.id) !== undefined && <Button variant="outline" size="xs" className="mt-2" onClick={() => openSession(session.id!)}>{copy.chatReferenceOpen(locale)}<ArrowRightIcon /></Button>}
    </FoldRow>
  );
}

function Detail({ call, most }: { call: Call; most: number }) {
  const rows = changeOf(call);
  if (rows.length > 0) return <div className="flex max-h-120 flex-col overflow-hidden rounded-lg border"><ChangeList diff={{ rows, truncated: false, note: null }} path={call.arg} /></div>;
  const kind = stepKind(call);
  const [asked, isSession] = [call.arg ?? '', sessionCall(call) !== undefined];
  return (
    <div className="flex flex-col gap-2.5">
      {kind === 'shell' && (asked.length > 80 || asked.includes('\n')) && <Code value={asked} language="bash" />}
      {kind === 'mcp' && isSession === false && asked !== '' && <Code value={asked} language={/^\s*[[{]/.test(asked) ? 'json' : copy.chatCodeArguments(locale)} />}
      <Output lines={isSession ? sessionDetail(call) : call.output} status={call.status} most={most} />
    </div>
  );
}

/** What it answered. */
function Output({ lines, status, most }: { lines: string[]; status: Call['status']; most: number }) {
  const [isWhole, setWhole] = useState(false);
  const shown = isWhole ? lines : lines.slice(0, most);
  if (lines.length === 0) return <p className="px-1.5 text-xs text-muted-foreground">{status === 'running' ? copy.chatCallRunningDots(locale) : copy.chatCallNoOutput(locale)}</p>;
  return (
    <CodePanel title={copy.chatCodeOutput(locale)} copies={lines.join('\n')}>
      <CodeText>{shown.map((line, at) => <CodeBlockLine key={at}>{line}</CodeBlockLine>)}</CodeText>
      {lines.length > shown.length && <Button variant="ghost" size="sm" className="w-full rounded-none bg-foreground/4 text-xs text-muted-foreground" onClick={() => setWhole(true)}>{copy.pieceFoldShowMore(locale, { count: lines.length - shown.length })}</Button>}
    </CodePanel>
  );
}
