import * as copy from '../../../../src/client/copy/copy.generated.ts';
import type { ProviderUsage, Quota } from '../../core/usage/quotas.ts';
import { spanWords } from '../span-words.ts';

const locale = navigator.language;
export const providers = ['claude', 'codex', 'agy', 'local'] as const;
export type Provider = (typeof providers)[number];
export const providerColors: Record<Provider, string> = { claude: '#d97857', codex: '#40998c', agy: '#6673d9', local: '#8c8c8c' };
const isProvider = (id: string): id is Provider => providers.some((one) => one === id);
export const providerName = (id: string) => (isProvider(id) ? copy.usageProviderName(locale, { which: id }) : id);
export const sourceName = (source: string) => (source === 'epic' || source === 'chat' || source === 'external' ? copy.usageSourceName(locale, { which: source }) : source || copy.usageUnknown(locale));

const dollars = (amount: number, digits = 2) => `$${new Intl.NumberFormat(locale, { minimumFractionDigits: digits, maximumFractionDigits: digits }).format(amount)}`;
/** "$31.20", or "<$0.01" for what would round to nothing. */
export const money = (amount: number) => (amount > 0 && amount < 0.005 ? `<${dollars(0.01)}` : dollars(amount));
/** Of one day, turn or million, which can be a part of a cent. */
export const unitMoney = (amount: number) => (amount > 0 && amount < 1 ? dollars(amount, 3) : money(amount));
export const percent = (share: number, digits = 0) => new Intl.NumberFormat(locale, { style: 'percent', maximumFractionDigits: digits }).format(share);
export const resetWords = ({ resetsAt, resetLabel }: { resetsAt?: number; resetLabel?: string }, now: number) => (resetsAt === undefined ? resetLabel : resetsAt > now ? copy.usageResetsIn(locale, { duration: spanWords(resetsAt - now) }) : undefined);

/** The host's "2026-11-07", or "2026-11-07T14" when it counts by hours. */
export function bucketWords(date: string, isLong = false): string {
  const isHour = date.includes('T');
  const at = new Date(isHour ? `${date}:00` : `${date}T00:00`);
  return new Intl.DateTimeFormat(locale, isHour ? { hour: 'numeric', ...(isLong && { month: 'short', day: 'numeric' }) } : { month: 'short', day: 'numeric' }).format(at);
}
const dayOf = (date: string) => new Date(`${date}T00:00`);
/** The day of the week of a day, and nothing for an hour. */
export const weekdayWords = (date: string) => (date.includes('T') ? undefined : new Intl.DateTimeFormat(locale, { weekday: 'long' }).format(dayOf(date)));
export const isWeekend = (date: string) => date.includes('T') === false && dayOf(date).getDay() % 6 === 0;
/** The last two folders of a path, or the repository. */
export const workspaceName = (workspace: string) => (workspace.startsWith('/') ? workspace.split('/').filter(Boolean).slice(-2).join('/') : workspace) || copy.usageUnknown(locale);

const statuses = { signed_out: 'signedOut', missing: 'missing', unavailable: 'unavailable', rate_limited: 'rateLimited', error: 'error' } as const;
export function statusWords({ status, planType, stale }: Quota): string {
  if (status !== 'ok') return copy.usageStatus(locale, { which: statuses[status] });
  if (planType) return copy.usageStatusPlan(locale, { plan: planType.charAt(0).toUpperCase() + planType.slice(1) });
  return copy.usageStatus(locale, { which: stale ? 'lastKnown' : 'ready' });
}
/** What is said beside a provider: how its only account is, or how many it has and the first that needs a look. */
export function providerLine({ provider, accounts }: ProviderUsage): string {
  if (provider === 'local') {
    const servers = accounts.flatMap(({ quota }) => quota.servers ?? []);
    return copy.usageServersRunning(locale, { running: servers.filter(({ running }) => running).length, total: servers.length });
  }
  if (accounts.length === 1) return statusWords(accounts[0]!.quota);
  const wrong = accounts.find(({ mark }) => mark !== 'ok');
  return wrong ? copy.usageAccountsProblem(locale, { count: accounts.length, status: statusWords(wrong.quota).toLocaleLowerCase(locale) }) : copy.usageAccounts(locale, { count: accounts.length });
}

/** What an account has besides its limits, each with its value. */
export function extraLines({ provider, extraUsage, credits, rateLimitResetCredits }: Quota): { title: string; value: string }[] {
  if (provider !== 'claude' && provider !== 'codex') return [];
  const lines: { title: string; value: string }[] = [];
  if (extraUsage) {
    const { isEnabled, usedCreditsUsd, monthlyLimitUsd } = extraUsage;
    const spent = [typeof usedCreditsUsd === 'number' && dollars(usedCreditsUsd), typeof monthlyLimitUsd === 'number' && copy.usageExtraLimit(locale, { amount: dollars(monthlyLimitUsd) })].filter(Boolean).join(' ');
    lines.push({ title: copy.usageExtraUsage(locale), value: isEnabled ? spent || copy.usageExtraOn(locale) : copy.usageExtraOff(locale) });
  }
  if (credits) lines.push({ title: copy.usageCredits(locale), value: credits.unlimited ? copy.usageCreditsValue(locale, { which: 'unlimited' }) : (credits.balance ?? copy.usageCreditsValue(locale, { which: credits.hasCredits ? 'available' : 'none' })) });
  const available = (rateLimitResetCredits as { availableCount?: unknown } | undefined)?.availableCount;
  if (typeof available === 'number') lines.push({ title: copy.usageResetCredits(locale), value: copy.usageResetCreditsValue(locale, { count: available }) });
  return lines;
}
