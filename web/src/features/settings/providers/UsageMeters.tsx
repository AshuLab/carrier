import { Meter } from '@/components/Meter';
import { Badge } from '@/components/ui/badge';
import * as copy from '../../../core/copy/copy.generated.ts';
import type { accountUsage } from '../../../core/usage/quotas.ts';
import { resetWords } from '../../usage/usage-words.ts';

const locale = navigator.language;
type Usage = NonNullable<ReturnType<typeof accountUsage>>;

/** One limit in a line: its name, its bar and how much of it is used. */
export const UsageMeter = ({ kind, meter }: Usage['meters'][number]) => (
  <span className="flex w-full items-center gap-2 text-xs">
    <span className="w-14 text-muted-foreground">{copy.usageWindowName(locale, { which: kind })}</span><Meter {...meter} /><span className="w-9 text-right text-foreground tabular-nums">{Math.round((meter.solid + meter.refilling) * 100)}%</span>
  </span>
);

/** What an account used of its usual limits and when the first of them comes back. */
export function UsageMeters({ usage: { meters, stale } }: { usage: Usage }) {
  const reset = meters[0] && resetWords(meters[0].meter, Date.now());
  return (
    <span className="hidden w-60 flex-col gap-1 @2xl:flex">
      {meters.map((one) => <UsageMeter key={one.kind} {...one} />)}
      {(stale || reset) && <span className="flex items-center justify-end gap-1.5 text-[0.6875rem]">{stale && <Badge variant="warning">{copy.usageStale(locale)}</Badge>}{reset}</span>}
    </span>
  );
}
