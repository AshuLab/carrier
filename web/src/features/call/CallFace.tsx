import { cn } from 'cn';
import { MicIcon, MicOffIcon, PhoneOffIcon, XIcon } from 'lucide-react';
import { useEffect, useState, useSyncExternalStore } from 'react';
import { Button } from '@/components/ui/button';
import { phaseWords, type Calls } from '../../core/call/call.ts';
import * as copy from '../../core/copy/copy.generated.ts';
import { clockOf } from './call-clock.ts';

const locale = navigator.language;

/** A call that is on: the microphone, how long it lasts, which opens the conversation, and the way out. */
export function CallFace({ calls, see, className }: { calls: Calls; see(): void; className?: string }) {
  const { phase, muted, problem, answeredAt } = useSyncExternalStore(calls.subscribe, calls.state);
  const now = useNow(answeredAt !== undefined);
  const words = phaseWords({ phase, problem }, locale);
  const isStopped = phase === 'stopped';
  const mute = muted ? copy.callsUnmute(locale) : copy.callsMute(locale);
  const end = isStopped ? copy.chatClose(locale) : copy.callsHangUp(locale);
  return (
    <div className={cn('flex min-h-8 items-center gap-1 rounded-2xl p-0.5', className)}>
      {isStopped || <Button variant={muted ? 'default' : 'ghost'} size="icon-sm" className="rounded-full" aria-label={mute} title={mute} disabled={answeredAt === undefined} onClick={() => calls.setMuted(muted === false)}>{muted ? <MicOffIcon /> : <MicIcon />}</Button>}
      {isStopped ? <p role="alert" className="min-w-0 flex-1 px-2 py-1 text-xs text-muted-foreground">{words}</p> : (
        <button className="flex min-w-0 flex-1 items-center justify-center gap-2 rounded-md text-xs outline-hidden focus-visible:ring-2 focus-visible:ring-ring" title={copy.callsSeeConversation(locale)} disabled={answeredAt === undefined} onClick={see}>
          {answeredAt !== undefined && <span className="font-medium tabular-nums">{clockOf(now - answeredAt)}</span>}<span role="status" className="truncate text-muted-foreground">{words}</span>
        </button>
      )}
      <Button variant={isStopped ? 'ghost' : 'destructive'} size="icon-sm" className="rounded-full" aria-label={end} title={end} onClick={calls.hangUp}>{isStopped ? <XIcon /> : <PhoneOffIcon />}</Button>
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
