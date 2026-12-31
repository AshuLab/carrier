import { cn } from 'cn';
import { useSyncExternalStore } from 'react';
import { MessagesSquareIcon, SettingsIcon } from '@/components/icons';
import { useAsk } from '@/components/Ask';
import { ContextMenu, ContextMenuContent, ContextMenuItem, ContextMenuSeparator, ContextMenuTrigger } from '@/components/ui/context-menu';
import type { Calls, DownloadQuestion } from '../../../../src/client/call/call.ts';
import * as copy from '../../../../src/client/copy/copy.generated.ts';
import { CallDownloads } from './CallDownloads.tsx';
import { CallFace } from './CallFace.tsx';
import { CallRequest } from './CallRequest.tsx';

const locale = navigator.language;

/** At the sidebar's foot, a button that becomes the call. */
export function CallBar({ calls, open, openSettings }: { calls: Calls; open(sessionId: string): void; openSettings(): void }) {
  const { phase, request } = useSyncExternalStore(calls.subscribe, calls.state);
  const ask = useAsk();
  const mayDownload = async (question: DownloadQuestion) =>
    (await ask({ title: question.title, detail: question.once, more: <CallDownloads {...question} />, action: copy.callsDownloadConfirm(locale) })) !== undefined;
  const see = () => {
    const sessionId = calls.sessionId();
    if (sessionId !== undefined) open(sessionId);
  };
  const hasNone = calls.sessionId() === undefined;
  if (calls.isAvailable === false) return <span className="flex-1" />;
  return (
    <ContextMenu>
      <ContextMenuTrigger render={<div className={cn('flex min-w-0 flex-1 flex-col rounded-2xl', request && 'bg-foreground/9')} />}>
        {request && <CallRequest key={request.approvalId} calls={calls} request={request} see={see} />}
        <CallFace calls={calls} start={() => void calls.start(mayDownload)} see={see} isBare={request !== undefined} />
      </ContextMenuTrigger>
      <ContextMenuContent className="w-56">
        <ContextMenuItem disabled={hasNone} title={hasNone ? copy.callsNoneYet(locale) : undefined} onClick={see}><MessagesSquareIcon />{phase === 'off' ? copy.callsSeeLast(locale) : copy.callsSeeConversation(locale)}</ContextMenuItem>
        <ContextMenuSeparator />
        <ContextMenuItem onClick={openSettings}><SettingsIcon />{copy.callsSettings(locale)}</ContextMenuItem>
      </ContextMenuContent>
    </ContextMenu>
  );
}
