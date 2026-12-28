import type { SessionsReplies } from '../../../../src/client/connection/protocol.ts';

export type Quota = SessionsReplies['usage']['quotas'][number];
export type QuotaWindow = Quota['windows'][number];
/** From this share a limit, or the context, is about to run out. */
export const NEAR = 0.9;
export type WindowKind = 'fiveHour' | 'weekly' | 'monthly';
const kinds: WindowKind[] = ['fiveHour', 'weekly', 'monthly'];

/** Which of the usual windows it is, read from the provider's words; undefined for one of its own. */
export function windowKind({ label }: Pick<QuotaWindow, 'label'>): WindowKind | undefined {
  const words = label.toLowerCase();
  if (words.endsWith('5h') || words.includes('five hour')) return 'fiveHour';
  if (words.endsWith('7d') || words.includes('week')) return 'weekly';
  return words.endsWith('30d') || words.includes('month') ? 'monthly' : undefined;
}

/** What is used of some windows, as parts of one: `refilling` is what the earliest reset gives back, and `solid` the rest. `resetLabel` is the provider's words when it gives no time. */
export type Meter = { solid: number; refilling: number; resetsAt?: number; resetLabel?: string };
export function meterOf(windows: QuotaWindow[]): Meter {
  const share = (some: QuotaWindow[]) => some.reduce((all, { usedPercent }) => all + Math.min(Math.max(usedPercent / 100, 0), 1) / windows.length, 0);
  const resets = windows.flatMap((limit) => limit.resetsAt ?? []);
  const resetsAt = resets.length > 0 ? Math.min(...resets) : undefined;
  const refilling = resetsAt === undefined ? 0 : share(windows.filter((limit) => limit.resetsAt === resetsAt));
  return { solid: share(windows) - refilling, refilling, resetsAt, resetLabel: resetsAt === undefined ? windows.find((limit) => limit.resetLabel !== undefined)?.resetLabel : undefined };
}

type Meters = { kind: WindowKind; meter: Meter }[];
const metersOf = (windows: QuotaWindow[]): Meters =>
  kinds.flatMap((kind) => {
    const mine = windows.filter((limit) => windowKind(limit) === kind);
    return mine.length === 0 ? [] : [{ kind, meter: meterOf(mine) }];
  });

export type Mark = 'ok' | 'warning' | 'failure';
export const markOf = ({ status, stale }: Pick<Quota, 'status' | 'stale'>): Mark => (status === 'signed_out' || status === 'error' ? 'failure' : status === 'ok' && stale !== true ? 'ok' : 'warning');

/** The limits of an account: the usual ones first and then its own, in the groups its provider has. */
export type Limits = { group?: string; windows: { limit: QuotaWindow; kind?: WindowKind; meter: Meter }[] }[];
export function limitsOf({ provider, windows }: Pick<Quota, 'provider' | 'windows'>): Limits {
  const shown = (some: QuotaWindow[]) => some.map((limit) => ({ limit, kind: windowKind(limit), meter: meterOf([limit]) }));
  if (provider === 'agy') {
    const order = (limit: QuotaWindow) => (windowKind(limit) === undefined ? kinds.length : kinds.indexOf(windowKind(limit)!));
    return [...Map.groupBy(windows, ({ group }) => group)].map(([group, mine]) => ({ ...(group !== undefined && { group }), windows: shown(mine.toSorted((a, b) => order(a) - order(b))) }));
  }
  const isUsual = (limit: QuotaWindow) => limit.group === undefined && windowKind(limit) !== undefined;
  const others = windows.filter((limit) => isUsual(limit) === false);
  return [{ windows: shown(windows.filter(isUsual)) }, ...(others.length > 0 ? [{ group: 'others', windows: shown(others) }] : [])].filter((one) => one.windows.length > 0);
}

export type ProviderUsage = {
  provider: Quota['provider'];
  mark: Mark;
  stale: boolean;
  /** Of all its accounts together. */
  meters: Meters;
  /** The first reset that is still to come. */
  resetsAt?: number;
  accounts: { quota: Quota; mark: Mark; limits: Limits }[];
};

/** The quotas as a row for each provider, with its accounts together. */
export function providerUsage(quotas: Quota[], now: number): ProviderUsage[] {
  return (['claude', 'codex', 'agy', 'local'] as const).flatMap((provider): ProviderUsage[] => {
    const own = quotas.filter((quota) => quota.provider === provider);
    if (own.length === 0) return [];
    const accounts = own.map((quota) => ({ quota, mark: markOf(quota), limits: limitsOf(quota) }));
    const windows = own.flatMap((quota) => quota.windows);
    const pooled = windows.filter(({ group }) => group === undefined || (provider === 'agy' && group !== 'model_scoped'));
    const resets = windows.flatMap(({ resetsAt }) => (resetsAt !== undefined && resetsAt > now ? [resetsAt] : []));
    const worst = (['failure', 'warning'] as const).find((mark) => accounts.some((account) => account.mark === mark)) ?? 'ok';
    return [{ provider, mark: worst, stale: own.some(({ stale }) => stale === true), meters: metersOf(pooled), ...(resets.length > 0 && { resetsAt: Math.min(...resets) }), accounts }];
  });
}

export type AccountUsage = { stale: boolean; meters: Meters };
/** The usual limits of one account, the shortest first, for the message box of its sessions; undefined when it has none to show. */
export function accountUsage(quotas: Quota[], account: string): AccountUsage | undefined {
  const quota = quotas.find((one) => one.account === account);
  const meters = metersOf((quota?.windows ?? []).filter(({ group }) => group === undefined));
  return quota === undefined || meters.length === 0 ? undefined : { stale: quota.stale === true, meters };
}
