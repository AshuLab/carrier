import { MicIcon, MicOffIcon, PhoneIcon, PhoneOffIcon, XIcon } from 'lucide-react';
import { useEffect, useState, useSyncExternalStore } from 'react';
import { useAsk } from '@/components/Ask';
import { Button } from '@/components/ui/button';
import { phaseWords, type Calls } from '../../core/call/call.ts';
import * as copy from '../../core/copy/copy.generated.ts';
import { CallRequest } from './CallRequest.tsx';
import { clockOf } from './call-clock.ts';

const locale = navigator.language;

/** At the sidebar's foot, a button that becomes the call: the microphone, how long it lasts, which opens the conversation, and the way out. */
export function CallBar({ calls, open }: { calls: Calls; open(sessionId: string): void }) {
  const { phase, muted, request, problem, answeredAt } = useSyncExternalStore(calls.subscribe, calls.state);
  const ask = useAsk();
  const now = useNow(answeredAt !== undefined);
  const mayDownload = async (megabytes: number) => {
    const [title, detail] = calls.downloadWords(megabytes).split('\n\n');
    return (await ask({ title: title!, detail, action: copy.callsDownloadConfirm(locale) })) !== undefined;
  };
  const see = () => {
    const sessionId = calls.sessionId();
    if (sessionId !== undefined) open(sessionId);
  };
  const words = phaseWords({ phase, problem }, locale);
  if (calls.isAvailable === false) return <span className="flex-1" />;
  if (phase === 'off') return <span className="flex flex-1 justify-center"><Button variant="secondary" size="sm" className="rounded-full px-4" title={copy.callsStart(locale)} aria-label={copy.callsStart(locale)} onClick={() => void calls.start(mayDownload)}><PhoneIcon />{copy.callsCall(locale)}</Button></span>;
  const isStopped = phase === 'stopped';
  const mute = muted ? copy.callsUnmute(locale) : copy.callsMute(locale);
  const end = isStopped ? copy.chatClose(locale) : copy.callsHangUp(locale);
  return (
    <div className="flex min-w-0 flex-1 flex-col gap-2">
      {request && <CallRequest calls={calls} request={request} see={see} />}
      <div className="flex min-h-8 items-center gap-1 rounded-2xl bg-muted p-0.5">
        {isStopped || <Button variant={muted ? 'default' : 'ghost'} size="icon-sm" className="rounded-full" aria-label={mute} title={mute} disabled={answeredAt === undefined} onClick={() => calls.setMuted(muted === false)}>{muted ? <MicOffIcon /> : <MicIcon />}</Button>}
        {isStopped ? <p role="alert" className="min-w-0 flex-1 px-2 py-1 text-xs text-muted-foreground">{words}</p> : (
          <button className="flex min-w-0 flex-1 items-center justify-center gap-2 rounded-md text-xs outline-hidden focus-visible:ring-2 focus-visible:ring-ring" title={copy.callsSeeConversation(locale)} disabled={answeredAt === undefined} onClick={see}>
            {answeredAt !== undefined && <span className="font-medium tabular-nums">{clockOf(now - answeredAt)}</span>}<span role="status" className="truncate text-muted-foreground">{words}</span>
          </button>
        )}
        <Button variant={isStopped ? 'ghost' : 'destructive'} size="icon-sm" className="rounded-full" aria-label={end} title={end} onClick={calls.hangUp}>{isStopped ? <XIcon /> : <PhoneOffIcon />}</Button>
      </div>
    </div>
  );
}

function useNow(ticks: boolean): number {
  const [now, setNow] = useState(Date.now);
  useEffect(() => {
    if (ticks === false) return;
    setNow(Date.now());
    const every = setInterval(() => setNow(Date.now()), 1000);
    return () => clearInterval(every);
  }, [ticks]);
  return now;
}
