import { cn } from 'cn';
import { MicIcon, MicOffIcon, PhoneIcon, XIcon } from '@/components/icons';
import { useLayoutEffect, useRef, useState, useSyncExternalStore } from 'react';
import { Button } from '@/components/ui/button';
import { phaseWords, type Calls } from '../../../../src/client/call/call.ts';
import { useNow } from '@/hooks/use-now';
import * as copy from '../../../../src/client/copy/copy.generated.ts';
import { clockOf } from './call-clock.ts';
import { VoiceWave } from './VoiceWave.tsx';

const locale = navigator.language;
/** The capsule at rest without its word: the handset, and the room at both sides. */
const RESTING = 41;
const springs = 'duration-420 ease-[cubic-bezier(0.3,1.25,0.5,1)] motion-reduce:transition-none';
const round = 'size-6.5 shrink-0 rounded-full border-0 [&_svg]:size-3.5!';

/** One capsule in its two shapes. At rest, a handset and a word. In a call, the microphone at one end, the same handset at the other, turned down and red, and between them the time with the voice opening to both sides of it. */
export function CallFace({ calls, start, see, isBare, className }: { calls: Calls; /** Absent where only a call that is on shows. */ start?(): void; see(): void; /** On something that has its own fill. */ isBare?: boolean; className?: string }) {
  const { phase, muted, problem, answeredAt, downloaded } = useSyncExternalStore(calls.subscribe, calls.state);
  const now = useNow(answeredAt !== undefined);
  const word = useRef<HTMLSpanElement>(null);
  const [wide, setWide] = useState(0);
  useLayoutEffect(() => setWide(word.current!.offsetWidth), []);
  const isOn = phase !== 'off';
  const isStopped = phase === 'stopped';
  const words = phaseWords({ phase, problem, downloaded }, locale);
  const mute = muted ? copy.callsUnmute(locale) : copy.callsMute(locale);
  const end = isStopped ? copy.chatClose(locale) : copy.callsHangUp(locale);
  const waits = phase === 'thinking' || phase === 'preparing' || phase === 'calling';
  const resting = RESTING + wide;
  return (
    <div className={cn('relative flex min-h-8 min-w-0 items-center', className)}>
      <span aria-hidden className={cn('absolute inset-y-0 left-1/2 -translate-x-1/2 rounded-2xl transition-[width]', springs, isBare || 'bg-foreground/9')} style={{ width: isOn ? '100%' : resting }} />
      <span ref={word} aria-hidden className={cn('absolute left-1/2 text-xs font-medium transition-opacity', isOn ? 'opacity-0 duration-30' : 'delay-300 duration-180 motion-reduce:delay-0')} style={{ translate: `calc(-50% + 8.5px)` }}>{copy.callsCall(locale)}</span>
      {isOn && (
        <div className="relative flex w-full animate-in items-center p-[3px] pr-8 fade-in fill-mode-backwards delay-180 duration-200 motion-reduce:animate-none">
          {isStopped || <Button variant="ghost" className={cn(round, 'bg-foreground/10 hover:bg-foreground/20', muted && 'bg-foreground! text-background! hover:opacity-85')} aria-label={mute} title={mute} onClick={() => calls.setMuted(muted === false)}>{muted ? <MicOffIcon /> : <MicIcon />}</Button>}
          {isStopped ? <p role="alert" className="line-clamp-4 min-w-0 flex-1 px-2.5 py-0.5 text-[0.6875rem] text-muted-foreground" title={words}>{words}</p> : (
            <Button variant="ghost" className="h-6 min-w-0 flex-1 shrink border-0 px-2 hover:bg-transparent disabled:opacity-100 dark:hover:bg-transparent" aria-label={copy.callsSeeConversation(locale)} title={answeredAt === undefined ? words : `${words} · ${copy.callsSeeConversation(locale)}`} disabled={answeredAt === undefined} onClick={see}>
              <VoiceWave sound={calls.voice} waits={waits} isDimmed={muted}>
                <span className={cn('rounded-full bg-black/10 px-2 py-0.5 text-xs font-semibold whitespace-nowrap tabular-nums dark:bg-black/45', muted && 'text-muted-foreground')}>{answeredAt === undefined ? words : clockOf(now - answeredAt)}</span>
                {answeredAt !== undefined && <span aria-hidden className="ml-2 hidden text-xs font-normal text-muted-foreground motion-reduce:inline">{words}</span>}
              </VoiceWave>
            </Button>
          )}
          <span role="status" className="sr-only">{isStopped ? '' : words}</span>
        </div>
      )}
      <Button
        variant="ghost"
        className={cn(round, 'absolute top-1/2 -translate-y-1/2 transition-[left,background-color,color]', springs, isOn && (isStopped ? 'bg-foreground/10 hover:bg-foreground/20' : 'bg-red-600! text-white! hover:bg-red-700!'))}
        style={{ left: isOn ? 'calc(100% - 29px)' : `calc(50% - ${resting / 2 - 3}px)` }}
        aria-label={end}
        aria-hidden={isOn === false}
        tabIndex={isOn ? undefined : -1}
        title={end}
        onClick={calls.hangUp}
      >
        {isStopped ? <XIcon /> : <PhoneIcon className={cn('fill-current transition-transform', springs, isOn && 'rotate-135')} />}
      </Button>
      {isOn || <Button variant="ghost" className="absolute inset-y-0 left-1/2 h-8 -translate-x-1/2 rounded-2xl border-0 hover:bg-foreground/6" style={{ width: resting }} aria-label={copy.callsStart(locale)} title={copy.callsStart(locale)} onClick={start} />}
    </div>
  );
}
