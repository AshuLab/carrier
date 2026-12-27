import { Meter } from '@/components/Meter';
import * as copy from '../../../core/copy/copy.generated.ts';
import type { accountUsage } from '../../../core/usage/quotas.ts';

const locale = navigator.language;
type Usage = NonNullable<ReturnType<typeof accountUsage>>;

/** What an account used of its usual limits, each a small bar: the lighter part comes back at the next reset. */
export function UsageMeters({ usage: { meters, stale } }: { usage: Usage }) {
  return (
    <span className={stale ? 'hidden gap-3 opacity-50 @2xl:flex' : 'hidden gap-3 @2xl:flex'}>
      {meters.map(({ kind, meter }) => {
        const used = Math.round((meter.solid + meter.refilling) * 100);
        const name = copy.usageWindowName(locale, { which: kind });
        return (
          <span key={kind} className="flex items-center gap-1.5 tabular-nums" title={`${name}: ${used}%`}>
            {name}<Meter {...meter} />{used}%
          </span>
        );
      })}
    </span>
  );
}
