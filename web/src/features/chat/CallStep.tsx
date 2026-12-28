import { ArrowRightIcon, BookIcon, CircleSlashIcon, CircleStopIcon, FileTextIcon, GlobeIcon, ImageIcon, ListIcon, MessageSquareIcon, PencilIcon, PlugIcon, SearchIcon, SendIcon, TerminalIcon, WrenchIcon } from '@/components/icons';
import { useState } from 'react';
import { CodeText } from '@/components/CodeText';
import { FoldRow } from '@/components/FoldCard';
import { Button } from '@/components/ui/button';
import { CodeBlock, CodeBlockCopyButton, CodeBlockActions, CodeBlockLine } from '@/components/ui/code-block';
import { changeOf, sessionCall, stepKind, type StepKind } from '../../core/chat/call-steps.ts';
import { callStartsOpen } from '../../core/chat/look.ts';
import type { Call } from '../../core/chat/feed/rows.ts';
import * as copy from '../../core/copy/copy.generated.ts';
import type { Preferences } from '../../core/preferences/preferences.generated.ts';
import { ChangeList } from '../files/ChangeList.tsx';
import { durationWords } from './figures.ts';
import { Timer } from './Timer.tsx';
import { callLabel, callSubject, resultWords, sessionDetail, type TitleOf } from './tool-words.ts';

const locale = navigator.language;
export const stepIcons: Record<StepKind, typeof WrenchIcon> = {
  read: FileTextIcon, search: SearchIcon, edit: PencilIcon, shell: TerminalIcon, mcp: PlugIcon, skill: BookIcon, web: GlobeIcon, image: ImageIcon, other: WrenchIcon,
  'session-read': MessageSquareIcon, 'session-send': SendIcon, 'session-stop': CircleStopIcon, 'session-list': ListIcon,
};
const foldStatus = { running: 'running', failed: 'failed', ok: undefined, stopped: undefined } as const;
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
      status={foldStatus[status]} icon={status === 'stopped' ? <CircleSlashIcon /> : <Icon />} title={<>{callLabel(call)} <span className={session ? 'font-medium' : 'font-mono text-xs text-muted-foreground'}>{callSubject(call, titleOf)}</span></>}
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
  return sessionCall(call) ? <Output lines={sessionDetail(call)} status={call.status} most={most} /> : <Output asked={call.arg} lines={call.output} status={call.status} most={most} />;
}

/** What was called and what it answered. */
function Output({ asked = '', lines, status, most }: { asked?: string; lines: string[]; status: Call['status']; most: number }) {
  const [isWhole, setWhole] = useState(false);
  const shown = isWhole ? lines : lines.slice(0, most);
  return (
    <CodeBlock size="sm">
      <CodeBlockActions><CodeBlockCopyButton value={[asked, ...lines].filter((line, at) => at > 0 || line !== '').join('\n')} aria-label={copy.chatCopyCommandHelp(locale)} /></CodeBlockActions>
      <CodeText>
        {asked !== '' && asked.split('\n').map((line, at) => <CodeBlockLine key={`a${at}`} className="font-medium">{line}</CodeBlockLine>)}
        {shown.map((line, at) => <CodeBlockLine key={at}>{line}</CodeBlockLine>)}
        {lines.length === 0 && status !== 'running' && <CodeBlockLine className="opacity-60">{copy.chatCallNoOutput(locale)}</CodeBlockLine>}
      </CodeText>
      {lines.length > shown.length && <Button variant="ghost" size="xs" onClick={() => setWhole(true)}>{copy.chatSubagentResultShowMore(locale)}</Button>}
    </CodeBlock>
  );
}
