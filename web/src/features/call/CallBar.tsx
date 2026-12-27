import { PhoneIcon } from '@/components/icons';
import { useSyncExternalStore } from 'react';
import { useAsk } from '@/components/Ask';
import { Button } from '@/components/ui/button';
import type { Calls } from '../../core/call/call.ts';
import * as copy from '../../core/copy/copy.generated.ts';
import { CallFace } from './CallFace.tsx';
import { CallRequest } from './CallRequest.tsx';

const locale = navigator.language;

/** At the sidebar's foot, a button that becomes the call. */
export function CallBar({ calls, open }: { calls: Calls; open(sessionId: string): void }) {
  const { phase, request } = useSyncExternalStore(calls.subscribe, calls.state);
  const ask = useAsk();
  const mayDownload = async (megabytes: number) => {
    const [title, detail] = calls.downloadWords(megabytes).split('\n\n');
    return (await ask({ title: title!, detail, action: copy.callsDownloadConfirm(locale) })) !== undefined;
  };
  const see = () => {
    const sessionId = calls.sessionId();
    if (sessionId !== undefined) open(sessionId);
  };
  if (calls.isAvailable === false) return <span className="flex-1" />;
  if (phase === 'off') return <span className="flex flex-1 justify-center"><Button variant="secondary" size="sm" className="rounded-full px-4" title={copy.callsStart(locale)} aria-label={copy.callsStart(locale)} onClick={() => void calls.start(mayDownload)}><PhoneIcon />{copy.callsCall(locale)}</Button></span>;
  return (
    <div className="flex min-w-0 flex-1 flex-col gap-2">
      {request && <CallRequest calls={calls} request={request} see={see} />}
      <CallFace calls={calls} see={see} className="bg-muted" />
    </div>
  );
}
