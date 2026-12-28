import { z } from 'zod';
import { localKinds } from '../harnesses/local.ts';
import { ProbeError, type ExtraUsage, type QuotaSnapshot, type QuotaTarget, type QuotaWindow, type UsagePorts } from './types.ts';

// What each probe asks the provider, always through the person's own CLI: no probe reads a login or calls a provider itself (ADR 0124). Nothing a CLI says is copied into an error: a message is ours, never theirs.

const PROBE_LIMIT_MS = 15_000;

/** What a probe found; `status` is `ok` unless it says otherwise. */
type Probe = (ports: UsagePorts, target: QuotaTarget) => Promise<Omit<QuotaSnapshot, 'provider' | 'status' | 'checkedAt'> & { status?: QuotaSnapshot['status'] }>;

const clamp = (percent: number) => Math.min(100, Math.max(0, percent));
const timeMs = (iso: string | null | undefined) => {
  const at = iso == null ? Number.NaN : Date.parse(iso);
  return Number.isNaN(at) ? undefined : at;
};

// ---- Claude

const claudeWindow = z.object({ utilization: z.number(), resets_at: z.string().nullish() });
const claudeExtra = z.object({
  is_enabled: z.boolean(),
  monthly_limit: z.number().nullish(),
  used_credits: z.number().nullish(),
  utilization: z.number().nullish(),
  currency: z.string().nullish(),
  decimal_places: z.int().min(0).max(6).optional(),
});

const claudeWindowOf = (id: string, label: string, raw: unknown): QuotaWindow[] => {
  const parsed = claudeWindow.safeParse(raw);
  if (parsed.success === false) return [];
  const resetsAt = timeMs(parsed.data.resets_at);
  return [{ id, label, usedPercent: clamp(parsed.data.utilization), ...(resetsAt !== undefined && { resetsAt }) }];
};

const claudeAccount = z.looseObject({ email: z.string().optional(), subscriptionType: z.string().nullish(), apiKeySource: z.string().optional(), apiProvider: z.string().optional() });
const claudeAnswer = z.looseObject({ account: claudeAccount.default({}), usage: z.looseObject({ rate_limits_available: z.boolean(), rate_limits: z.looseObject({}).nullish(), subscription_type: z.string().nullish() }) });

/** Why Claude did not answer; its own words are not kept. */
function claudeFailure(error: unknown): ProbeError {
  const { code, message } = error as { code?: string; message?: string };
  if (code === 'ENOENT') return new ProbeError('missing', 'usage.probe.claudeNotFound', 'the claude binary was not found');
  if (code === 'ETIMEDOUT') return new ProbeError('error', 'usage.probe.timedOut', 'the check timed out');
  if (/\b429\b|rate.?limit|too many requests/i.test(String(message))) return new ProbeError('rate_limited', 'usage.probe.claudeRateLimited', 'Claude is rate limiting this check');
  return new ProbeError('error', 'usage.probe.claudeNotRun', 'Claude could not be asked');
}

const claude: Probe = async (ports, { configDir, command }) => {
  const parsed = claudeAnswer.safeParse(await ports.claudeUsage({ configDir, command, timeoutMs: PROBE_LIMIT_MS }).catch((error) => Promise.reject(claudeFailure(error))));
  if (parsed.success === false) throw new ProbeError('error', 'usage.probe.claudeAnswerNotUnderstood', 'the Claude usage answer was not understood');
  const { account, usage } = parsed.data;
  if (usage.rate_limits_available === false) {
    const signedIn = account.email !== undefined || account.apiKeySource !== undefined || (account.apiProvider ?? 'firstParty') !== 'firstParty';
    throw signedIn ? new ProbeError('unavailable', 'usage.probe.claudeNoPlan', 'this Claude account has no plan limits') : new ProbeError('signed_out', 'usage.probe.claudeSignedOut', 'Claude is not signed in');
  }
  if (usage.rate_limits == null) throw new ProbeError('unavailable', 'usage.probe.claudeNoLimits', 'Claude could not get the limits');
  const data: Record<string, unknown> = usage.rate_limits;
  const plan = usage.subscription_type ?? undefined;

  const windows = [...claudeWindowOf('5h', '5h', data.five_hour), ...claudeWindowOf('7d', '7d', data.seven_day)];
  // Windows scoped to a model: `seven_day_opus` style keys, or a `model_scoped` list.
  for (const [key, value] of Object.entries(data)) {
    const model = /^seven_day_(.+)$/.exec(key)?.[1];
    if (model !== undefined) windows.push(...claudeWindowOf(`7d:${model}`, `7d ${model}`, value));
  }
  const scoped = z.array(z.looseObject({ display_name: z.string() })).safeParse(data.model_scoped);
  if (scoped.success) scoped.data.forEach((entry) => windows.push(...claudeWindowOf(`7d:${entry.display_name}`, `7d ${entry.display_name}`, entry)));

  let extraUsage: ExtraUsage | undefined;
  const extra = claudeExtra.safeParse(data.extra_usage);
  if (extra.success) {
    const usd = (minor: number | null | undefined) => (minor == null ? undefined : minor / 10 ** (extra.data.decimal_places ?? 2));
    const [monthlyLimitUsd, usedCreditsUsd] = [usd(extra.data.monthly_limit), usd(extra.data.used_credits)];
    extraUsage = {
      isEnabled: extra.data.is_enabled,
      ...(monthlyLimitUsd !== undefined && { monthlyLimitUsd }),
      ...(usedCreditsUsd !== undefined && { usedCreditsUsd }),
      ...(extra.data.utilization != null && { utilization: clamp(extra.data.utilization) }),
      ...(extra.data.currency != null && { currency: extra.data.currency }),
    };
  }
  return { windows, ...(plan !== undefined && { planType: plan }), ...(extraUsage !== undefined && { extraUsage }) };
};

// ---- Codex

const codexWindow = z.object({ usedPercent: z.number(), windowDurationMins: z.number().nullish(), resetsAt: z.number().nullish() });
const codexLimit = z.looseObject({
  limitName: z.string().nullish(),
  primary: codexWindow.nullish(),
  secondary: codexWindow.nullish(),
  credits: z.object({ hasCredits: z.boolean(), unlimited: z.boolean(), balance: z.string().nullable() }).nullish(),
  planType: z.string().nullish(),
});
const codexResult = z.looseObject({
  rateLimits: codexLimit,
  rateLimitsByLimitId: z.record(z.string(), codexLimit).nullish(),
  credits: codexLimit.shape.credits,
  planType: z.string().nullish(),
  rateLimitResetCredits: z.unknown().optional(),
});

const durationLabel = (mins: number | null | undefined) => {
  if (mins == null) return undefined;
  if (mins === 300) return '5h';
  if (mins === 10_080) return '7d';
  return mins % 1440 === 0 ? `${mins / 1440}d` : mins % 60 === 0 ? `${mins / 60}h` : `${mins}m`;
};

function codexWindows(limit: z.infer<typeof codexLimit>, id: string, group?: string): QuotaWindow[] {
  return (['primary', 'secondary'] as const).flatMap((slot) => {
    const w = limit[slot];
    if (w == null) return [];
    const duration = durationLabel(w.windowDurationMins) ?? slot;
    return [{ id: `${id}:${slot}`, label: group === undefined ? duration : `${limit.limitName ?? group} ${duration}`, ...(group !== undefined && { group }), usedPercent: clamp(w.usedPercent), ...(w.resetsAt != null && { resetsAt: w.resetsAt * 1000 }) }];
  });
}

/** The status a JSON-RPC error means, from its words; the words themselves are not kept. */
function rpcFailure(error: unknown): ProbeError {
  const message = String((error as { message?: unknown } | null)?.message ?? '');
  if (/auth|log ?in|sign ?in/i.test(message)) return new ProbeError('signed_out', 'usage.probe.codexSignedOut', 'Codex is not signed in');
  if (/\b429\b|too many requests/i.test(message)) return new ProbeError('rate_limited', 'usage.probe.codexRateLimited', 'Codex is rate limiting this check');
  return new ProbeError('error', 'usage.probe.codexRefused', 'Codex refused the request');
}

/** `initialize`, then `account/rateLimits/read`, on a child that is always ended: on the answer, on an error, on exit, and at the limit. */
function readCodexLimits(ports: UsagePorts, command: string, env: NodeJS.ProcessEnv): Promise<unknown> {
  return new Promise((resolve, reject) => {
    const child = ports.spawnRpc(command, ['app-server'], env);
    let cancel = () => {};
    const finish = (settle: () => void) => {
      cancel();
      child.kill();
      settle();
    };
    cancel = ports.clock.after(PROBE_LIMIT_MS, async () => finish(() => reject(new ProbeError('error', 'usage.probe.timedOut', 'the check timed out'))));
    child.onExit((error) => finish(() => reject(error?.code === 'ENOENT' ? new ProbeError('missing', 'usage.probe.codexNotFound', 'the codex binary was not found') : new ProbeError('unavailable', 'usage.probe.codexEnded', 'codex app-server ended before it answered'))));
    child.onLine((line) => {
      let message: { id?: unknown; result?: unknown; error?: unknown };
      try {
        message = JSON.parse(line);
      } catch {
        return;
      }
      if (typeof message.id !== 'number') return; // notifications
      if (message.error !== undefined) return finish(() => reject(rpcFailure(message.error)));
      if (message.id === 1) {
        child.send(JSON.stringify({ method: 'initialized' }));
        child.send(JSON.stringify({ id: 2, method: 'account/rateLimits/read' }));
      } else if (message.id === 2) finish(() => resolve(message.result));
    });
    child.send(JSON.stringify({ id: 1, method: 'initialize', params: { clientInfo: { name: 'carrier', title: 'Carrier', version: '0.0.0' } } }));
  });
}

const codex: Probe = async (ports, { configDir, command = 'codex' }) => {
  const result = codexResult.safeParse(await readCodexLimits(ports, command, { ...process.env, ...(configDir !== undefined && { CODEX_HOME: configDir }) }));
  if (result.success === false) throw new ProbeError('error', 'usage.probe.codexLimitsNotUnderstood', 'the Codex rate limits were not understood');
  const { rateLimits, rateLimitsByLimitId = {}, rateLimitResetCredits } = result.data;
  // The main windows are the `codex` limit; a model-specific limit adds windows of its own and never replaces them.
  const main = rateLimitsByLimitId?.codex ?? rateLimits;
  const windows = codexWindows(main, 'codex');
  for (const [id, limit] of Object.entries(rateLimitsByLimitId ?? {})) if (id !== 'codex') windows.push(...codexWindows(limit, id, id));
  const planType = result.data.planType ?? rateLimits.planType ?? undefined;
  const credits = result.data.credits ?? rateLimits.credits ?? undefined;
  return { windows, ...(planType !== undefined && { planType }), ...(credits != null && { credits }), ...(rateLimitResetCredits !== undefined && { rateLimitResetCredits }) };
};

// ---- Antigravity

const agyOutput = z.looseObject({
  status: z.string().optional(),
  response: z.string().optional(),
  command: z.object({
    data: z.object({
      groups: z.array(z.object({ name: z.string(), buckets: z.array(z.object({ id: z.string(), name: z.string(), description: z.string().optional(), remaining_fraction: z.number(), reset_time: z.string().nullish() })) })),
    }),
  }).optional(),
});

const agy: Probe = async (ports, { command = 'agy' }) => {
  let out: { code: number; stdout: string };
  try {
    out = await ports.run(command, ['-p', '/usage', '--output-format', 'json'], { env: { ...process.env, BROWSER: 'true' }, timeoutMs: PROBE_LIMIT_MS });
  } catch (error) {
    const code = (error as NodeJS.ErrnoException).code;
    if (code === 'ENOENT') throw new ProbeError('missing', 'usage.probe.agyNotFound', 'the agy binary was not found');
    throw code === 'ETIMEDOUT' ? new ProbeError('error', 'usage.probe.timedOut', 'the check timed out') : new ProbeError('error', 'usage.probe.agyNotRun', 'agy could not be run');
  }
  let json: unknown;
  try {
    json = JSON.parse(out.stdout);
  } catch {
    throw new ProbeError(out.code === 0 ? 'error' : 'unavailable', 'usage.probe.agyNoJson', 'agy did not answer with JSON');
  }
  const parsed = agyOutput.safeParse(json);
  const groups = parsed.success ? parsed.data.command?.data.groups : undefined;
  if (groups === undefined) throw /sign|log ?in|auth/i.test(parsed.success ? (parsed.data.response ?? '') : '') ? new ProbeError('signed_out', 'usage.probe.agySignedOut', 'Antigravity is not signed in') : new ProbeError('error', 'usage.probe.agyAnswerNotUnderstood', 'the agy usage answer was not understood');
  const windows = groups.flatMap((group) =>
    group.buckets.map((bucket): QuotaWindow => {
      const resetsAt = timeMs(bucket.reset_time);
      return { id: bucket.id, label: `${group.name} · ${bucket.name}`, group: group.name, usedPercent: clamp((1 - bucket.remaining_fraction) * 100), ...(resetsAt !== undefined ? { resetsAt } : bucket.description !== undefined && { resetLabel: bucket.description }) };
    }),
  );
  return { windows, aiCreditsNotice: 'Unavailable via native CLI' };
};

// ---- Local servers

const local: Probe = async (ports) => {
  const servers = await Promise.all(localKinds.map((kind) => ports.localModels(kind).then((models) => ({ kind, running: true, models }), () => ({ kind, running: false, models: [] as string[] }))));
  return servers.some((s) => s.running) ? { windows: [], servers } : { status: 'unavailable', message: 'no local server answered', messageCode: 'usage.probe.noLocalServer', messageParams: {}, windows: [], servers };
};

export const probes: Record<QuotaTarget['provider'], Probe> = { claude, codex, agy, local };
