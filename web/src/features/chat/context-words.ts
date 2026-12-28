import * as copy from '../../core/copy/copy.generated.ts';
import type { AccountUsage } from '../../core/usage/quotas.ts';
import type { UsageState } from '../../core/usage/usage.ts';

const locale = navigator.language;
/** From here a limit or the context is about to run out. */
export const NEAR = 0.9;

/** The two rings in words: the context, and the shortest limit of the account. */
export function ringWords(context: number | undefined, limits: AccountUsage | undefined): string {
  const part = (name: string, share: number) => (share >= NEAR ? copy.usageRingPartNear : copy.usageRingPart)(locale, { name, percent: Math.round(share * 100) });
  const first = limits?.meters[0];
  const parts = [
    ...(context === undefined ? [] : [part(copy.usageContext(locale), context)]),
    ...(first ? [part(copy.usageWindowName(locale, { which: first.kind }), first.meter.solid + first.meter.refilling)] : []),
    ...(limits?.stale ? [copy.usageRingStale(locale)] : []),
  ];
  return parts.join(' · ') || copy.usageRingNone(locale);
}

/** Why no limit of the account shows. `otherHost` is the name of the session's host when it is not this machine: the limits are read there. */
export function noLimitsWords({ quotas, problem, loading, value }: Pick<UsageState, 'quotas' | 'problem' | 'loading' | 'value'>, account: string, otherHost?: string): string {
  const quota = quotas.find((one) => one.account === account);
  if (quota?.status === 'signed_out') return copy.usageLimitsSignedOut(locale, { name: quota.displayName ?? account });
  if (quota === undefined && problem) return otherHost ? copy.usageLimitsFailedOn(locale, { host: otherHost }) : copy.usageLimitsFailed(locale);
  if (quota === undefined && (loading || value === undefined)) return copy.usageLimitsChecking(locale);
  return otherHost ? copy.usageLimitsNoneOn(locale, { host: otherHost }) : copy.usageLimitsNone(locale);
}
