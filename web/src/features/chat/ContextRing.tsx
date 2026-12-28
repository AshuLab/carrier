import { cn } from 'cn';
import { useState, useSyncExternalStore } from 'react';
import { Meter as MeterBar, MeterWords } from '@/components/Meter';
import { Badge } from '@/components/ui/badge';
import { Button } from '@/components/ui/button';
import { InputGroupButton } from '@/components/ui/input-group';
import { Popover, PopoverContent, PopoverTrigger } from '@/components/ui/popover';
import { Separator } from '@/components/ui/separator';
import * as copy from '../../../../src/client/copy/copy.generated.ts';
import { accountUsage, NEAR, type Meter } from '../../core/usage/quotas.ts';
import type { UsageStore } from '../../core/usage/usage.ts';
import { useNow } from '@/hooks/use-now';
import { resetWords } from '../usage/usage-words.ts';
import { noLimitsWords, ringWords } from './context-words.ts';
import { tokenWords } from './figures.ts';

const locale = navigator.language;
type Props = { /** A session that is still to begin has no context to tell. */ isNew?: boolean; /** Its model runs on its host's machine, so it has no limits. */ isLocal?: boolean; context?: { tokens: number; window?: number }; usage: UsageStore; account: string; /** The name of the session's host when it is another one. */ otherHost?: string; /** Absent for a session of another host, whose usage is not the page's. */ openUsage?(): void };

/** How full the context is and, inside, how much of the account's shortest limit was used; open, all of them. */
export function ContextRing({ isNew, isLocal, context, usage, account, otherHost, openUsage }: Props) {
  const [isOpen, setOpen] = useState(false);
  const state = useSyncExternalStore(usage.subscribe, usage.state);
  const limits = isLocal ? undefined : accountUsage(state.quotas, account);
  const name = state.quotas.find((one) => one.account === account)?.displayName ?? account;
  const now = useNow(isOpen);
  const first = limits?.meters[0]?.meter;
  const full = context?.window ? Math.min(1, context.tokens / context.window) : undefined;
  const said = ringWords(full, limits);
  const words = context && (context.window ? copy.chatContextOf(locale, { used: tokenWords(context.tokens), window: tokenWords(context.window) }) : copy.chatContextTokens(locale, { count: tokenWords(context.tokens) }));
  return (
    <Popover open={isOpen} onOpenChange={setOpen}>
      <PopoverTrigger render={<InputGroupButton size="icon-sm" aria-label={said} title={said} />}>
        <svg viewBox="0 0 20 20" className="size-5 -rotate-90" fill="none" strokeWidth="2" aria-hidden>
          <Ring radius={9} share={full} />
          {isLocal !== true && <Ring radius={5} share={first && first.solid + first.refilling} isOld={limits?.stale} />}
        </svg>
      </PopoverTrigger>
      <PopoverContent className="w-76 gap-3 p-3.5" align="end">
        {context && (full === undefined ? <p className="text-xs text-muted-foreground">{words}</p> : <UsageLine label={copy.usageContext(locale)} meter={{ solid: full, refilling: 0 }} detail={[words, copy.usageContextFree(locale, { count: tokenWords(Math.max(0, context.window! - context.tokens)) })].join(' · ')} />)}
        {context === undefined && isNew !== true && <p className="text-xs text-muted-foreground">{copy.usageContextUnknown(locale)}</p>}
        {isNew !== true && <Separator />}
        {limits === undefined ? <p className="text-xs text-muted-foreground">{isLocal ? copy.usageLimitsLocal(locale) : noLimitsWords(state, account, otherHost)}</p> : (
          <section className={cn('flex flex-col gap-2.5', limits.stale && 'opacity-70')}>
            <h3 className="flex items-center justify-between text-xs font-medium">{copy.usageLimitsOf(locale, { name })}{limits.stale && <Badge variant="warning" title={copy.usageRingStale(locale)}>{copy.usageStale(locale)}</Badge>}</h3>
            {limits.meters.map(({ kind, meter }) => <UsageLine key={kind} label={copy.usageWindowName(locale, { which: kind })} meter={meter} detail={resetWords(meter, now)} />)}
          </section>
        )}
        {openUsage && <><Separator /><Button variant="outline" size="sm" className="self-end" onClick={openUsage}>{copy.usageOpen(locale)}</Button></>}
      </PopoverContent>
    </Popover>
  );
}

/** What is used of something, on a line: its name, how much, and under it what more there is to say. */
function UsageLine({ label, meter, detail }: { label: string; meter: Meter; detail?: string }) {
  const used = meter.solid + meter.refilling;
  return (
    <div className="grid grid-cols-[4.5rem_1fr_2.5rem] items-center gap-x-2 gap-y-0.5 text-xs">
      <span className="truncate text-muted-foreground">{label}</span>
      <MeterBar solid={meter.solid} refilling={meter.refilling} />
      <MeterWords used={used} className="text-right" />
      {detail && <span className="col-span-2 col-start-2 text-[0.6875rem] text-muted-foreground tabular-nums">{detail}</span>}
    </div>
  );
}

/** Orange when it is nearly full, as the bars of the Usage page. */
const Ring = ({ radius, share = 0, isOld }: { radius: number; share?: number; isOld?: boolean }) => (
  <g className={isOld ? 'opacity-50' : undefined}>
    <circle cx="10" cy="10" r={radius} className="stroke-foreground/12" />
    {share > 0 && <circle cx="10" cy="10" r={radius} pathLength="1" className={share >= NEAR ? 'stroke-amber-500' : 'stroke-primary'} strokeDasharray={`${share} 1`} />}
  </g>
);
