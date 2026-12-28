import { useSyncExternalStore } from 'react';
import { Button } from '@/components/ui/button';
import { InputGroupButton } from '@/components/ui/input-group';
import { Popover, PopoverContent, PopoverTrigger } from '@/components/ui/popover';
import { Progress, ProgressLabel, ProgressValue } from '@/components/ui/progress';
import * as copy from '../../core/copy/copy.generated.ts';
import { accountUsage } from '../../core/usage/quotas.ts';
import type { UsageStore } from '../../core/usage/usage.ts';
import { NEAR, noLimitsWords, ringWords } from './context-words.ts';
import { tokenWords } from './figures.ts';

const locale = navigator.language;
type Props = { /** A session that is still to begin has no context to tell. */ isNew?: boolean; context?: { tokens: number; window?: number }; usage: UsageStore; account: string; /** The name of the session's host when it is another one. */ otherHost?: string; /** Absent for a session of another host, whose usage is not the page's. */ openUsage?(): void };

/** How full the context is and, inside, how much of the account's shortest limit was used; open, all of them. */
export function ContextRing({ isNew, context, usage, account, otherHost, openUsage }: Props) {
  const state = useSyncExternalStore(usage.subscribe, usage.state);
  const limits = accountUsage(state.quotas, account);
  const first = limits?.meters[0]?.meter;
  const full = context?.window ? Math.min(1, context.tokens / context.window) : undefined;
  const said = ringWords(full, limits);
  const words = context && (context.window ? copy.chatContextOf(locale, { used: tokenWords(context.tokens), window: tokenWords(context.window) }) : copy.chatContextTokens(locale, { count: tokenWords(context.tokens) }));
  return (
    <Popover>
      <PopoverTrigger render={<InputGroupButton size="icon-sm" aria-label={said} title={said} />}>
        <svg viewBox="0 0 20 20" className="size-5 -rotate-90" fill="none" strokeWidth="2" aria-hidden>
          <Ring radius={9} share={full} />
          <Ring radius={5} share={first && first.solid + first.refilling} isOld={limits?.stale} />
        </svg>
      </PopoverTrigger>
      <PopoverContent className="w-72 gap-4" align="end">
        {words === undefined && isNew !== true && <p className="text-sm text-muted-foreground">{copy.usageContextUnknown(locale)}</p>}
        {words && <Progress value={(full ?? 0) * 100}><ProgressLabel>{copy.usageContext(locale)}</ProgressLabel><span className="ml-auto text-sm text-muted-foreground tabular-nums">{words}</span></Progress>}
        {limits?.meters.map(({ kind, meter }) => (
          <Progress key={kind} value={Math.round((meter.solid + meter.refilling) * 100)}><ProgressLabel>{copy.usageWindowName(locale, { which: kind })}</ProgressLabel><ProgressValue /></Progress>
        ))}
        {limits === undefined && <p className="text-sm text-muted-foreground">{noLimitsWords(state, account, otherHost)}</p>}
        {limits?.stale && <p className="text-xs text-muted-foreground">{copy.usageRingStale(locale)}</p>}
        {openUsage && <Button variant="outline" size="sm" className="self-end" onClick={openUsage}>{copy.usageOpen(locale)}</Button>}
      </PopoverContent>
    </Popover>
  );
}

/** Orange when it is nearly full, as the bars of the Usage page. */
const Ring = ({ radius, share = 0, isOld }: { radius: number; share?: number; isOld?: boolean }) => (
  <g className={isOld ? 'opacity-50' : undefined}>
    <circle cx="10" cy="10" r={radius} className="stroke-foreground/12" />
    {share > 0 && <circle cx="10" cy="10" r={radius} pathLength="1" className={share >= NEAR ? 'stroke-amber-500' : 'stroke-primary'} strokeDasharray={`${share} 1`} />}
  </g>
);
