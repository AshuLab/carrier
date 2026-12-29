import { beforeEach, expect, test, vi } from 'vitest';
import { QUOTA_KEPT_MS, createQuotas } from './quotas.ts';
import { claudeUsageOver } from './real.ts';
import type { RpcChild, UsagePorts } from './types.ts';

const logged: unknown[] = [];
vi.mock('@ashulab/universal-logger', () => {
  const record = (...args: unknown[]) => void logged.push(args);
  return { createScopedLogger: () => ({ debug: record, info: record, warn: record, error: record }) };
});
beforeEach(() => void (logged.length = 0));

const SECRET = 'sk-ant-SECRET-token';

const NOW = 1_800_000_000_000;
const iso = (ms: number) => new Date(ms).toISOString();

/** A clock the test moves; `after` callbacks run only when the test says time passed. */
function fakeClock() {
  let now = NOW;
  const timers = new Set<() => Promise<void>>();
  return {
    now: () => now,
    after: (_ms: number, fn: () => Promise<void>) => (timers.add(fn), () => void timers.delete(fn)),
    advance: (ms: number) => void (now += ms),
    expire: () => Promise.all([...timers].map((fn) => fn())),
  };
}

const errorWith = (code: string) => Object.assign(new Error(`${SECRET} ${code}`), { code });

/** A child that answers the way `codex app-server` does; `silent` never answers, `endsWith` ends it instead. */
function fakeRpc(options: { initialize?: unknown; limits?: unknown; silent?: boolean; startError?: NodeJS.ErrnoException } = {}) {
  const sent: string[] = [];
  let killed = 0;
  let onLine: (line: string) => void = () => {};
  const spawnRpc = (): RpcChild => ({
    send(line) {
      sent.push(line);
      const message = JSON.parse(line);
      if (options.silent || message.id === undefined) return;
      const reply = message.id === 1 ? options.initialize ?? { result: {} } : options.limits ?? { result: {} };
      queueMicrotask(() => onLine(JSON.stringify({ id: message.id, ...(reply as object) })));
    },
    onLine: (fn) => void (onLine = fn),
    onExit: (fn) => options.startError && queueMicrotask(() => fn(options.startError)),
    kill: () => void killed++,
  });
  return { spawnRpc, sent, killed: () => killed };
}

function ports(overrides: Partial<UsagePorts> = {}) {
  const clock = fakeClock();
  const fake: UsagePorts = {
    clock,
    claudeUsage: async () => claudeSays(claudeUsage),
    run: async () => ({ code: 0, stdout: '{}' }),
    spawnRpc: fakeRpc().spawnRpc,
    localModels: async () => { throw new Error('down'); },
    ...overrides,
  };
  return { fake, clock, quotas: createQuotas(fake) };
}

const claudeUsage = {
  five_hour: { utilization: 42.5, resets_at: iso(NOW + 3_600_000) },
  seven_day: { utilization: 130, resets_at: iso(NOW + 86_400_000) },
  seven_day_opus: { utilization: 7, resets_at: null },
  extra_usage: { is_enabled: true, monthly_limit: 8000, used_credits: 1250, utilization: 15.6, currency: 'USD' },
};
const claude = { provider: 'claude', configDir: '/cfg' } as const;
/** What the SDK answers for an account on a plan. */
const claudeSays = (rate_limits: unknown, account: object = { email: SECRET, apiProvider: 'firstParty' }) => ({ account, usage: { rate_limits_available: true, subscription_type: 'max', rate_limits } });
const claudeWithout = (account: object) => ({ account, usage: { rate_limits_available: false, subscription_type: null, rate_limits: null } });

// ---- Claude

test('claude is asked through the account\'s own binary and config folder, and its windows, plan and spend are read', async () => {
  const asked: Parameters<UsagePorts['claudeUsage']>[0][] = [];
  const { quotas } = ports({ claudeUsage: async (account) => (asked.push(account), claudeSays({ ...claudeUsage, model_scoped: [{ display_name: 'Fable', utilization: 9, resets_at: null }], seven_day_breakdown: { rows: [] } })) });
  const snapshot = await quotas({ ...claude, command: '/opt/claude' });
  expect(asked).toEqual([{ configDir: '/cfg', command: '/opt/claude', timeoutMs: 15_000 }]);
  expect(snapshot).toMatchObject({ status: 'ok', planType: 'max', extraUsage: { isEnabled: true, monthlyLimitUsd: 80, usedCreditsUsd: 12.5, currency: 'USD' } });
  expect(snapshot.windows.map((w) => [w.id, w.usedPercent])).toEqual([['5h', 42.5], ['7d', 100], ['7d:opus', 7], ['7d:Fable', 9]]);
  expect(JSON.stringify([snapshot, logged])).not.toContain(SECRET);
});

test('claude decimal places other than two scale the spend', async () => {
  const body = { five_hour: claudeUsage.five_hour, extra_usage: { is_enabled: true, monthly_limit: 80_000, used_credits: 500, decimal_places: 3 } };
  expect((await ports({ claudeUsage: async () => claudeSays(body) }).quotas(claude)).extraUsage).toEqual({ isEnabled: true, monthlyLimitUsd: 80, usedCreditsUsd: 0.5 });
});

test.each([
  ['nobody is signed in', async () => claudeWithout({ apiProvider: 'firstParty' }), 'signed_out', 'claudeSignedOut'],
  ['the account is an API key', async () => claudeWithout({ apiKeySource: 'ANTHROPIC_API_KEY', apiProvider: 'firstParty' }), 'unavailable', 'claudeNoPlan'],
  ['the account is a cloud provider\'s', async () => claudeWithout({ apiProvider: 'bedrock' }), 'unavailable', 'claudeNoPlan'],
  ['the login has no plan limits', async () => claudeWithout({ email: SECRET }), 'unavailable', 'claudeNoPlan'],
  ['Claude could not get them', async () => claudeSays(null), 'unavailable', 'claudeNoLimits'],
  ['the answer has another shape', async () => ({ account: {}, usage: SECRET }), 'error', 'claudeAnswerNotUnderstood'],
  ['there is no binary', async () => { throw errorWith('ENOENT'); }, 'missing', 'claudeNotFound'],
  ['it takes too long', async () => { throw errorWith('ETIMEDOUT'); }, 'error', 'timedOut'],
  ['it fails', async () => { throw errorWith('EPIPE'); }, 'error', 'claudeNotRun'],
])('claude when %s', async (_, claudeUsage, status, code) => {
  const snapshot = await ports({ claudeUsage }).quotas(claude);
  expect(snapshot).toMatchObject({ status, windows: [], messageCode: `usage.probe.${code}`, messageParams: {} });
  expect(JSON.stringify([snapshot, logged])).not.toContain(SECRET);
});

test('claude rate limited keeps the last known windows, marked stale, with the time of that data', async () => {
  let limitedNow = false;
  const { quotas, clock } = ports({ claudeUsage: async () => { if (limitedNow) throw new Error('HTTP 429'); return claudeSays(claudeUsage); } });
  const good = await quotas(claude);
  limitedNow = true;
  clock.advance(QUOTA_KEPT_MS);
  expect(await quotas(claude)).toMatchObject({ status: 'rate_limited', stale: true, checkedAt: good.checkedAt, windows: good.windows, extraUsage: good.extraUsage, messageCode: 'usage.probe.claudeRateLimited' });
});

test('an error that is not a probe\'s says nothing of itself, and has a code of its own', async () => {
  const unknown = await ports({ claudeUsage: async () => ({ account: {}, get usage(): unknown { throw new TypeError(`broken ${SECRET}`); } }) }).quotas(claude);
  expect(unknown).toMatchObject({ status: 'error', message: 'the check failed', messageCode: 'usage.probe.failed', messageParams: {} });
  expect(JSON.stringify([unknown, logged])).not.toContain(SECRET);
});

test('nothing a CLI says reaches a snapshot or the log', async () => {
  const outcomes = [
    await ports({ run: async () => { throw errorWith('EACCES'); } }).quotas({ provider: 'agy' }),
    await ports({ spawnRpc: fakeRpc({ limits: { error: { message: `rate limits unreadable ${SECRET}` } } }).spawnRpc }).quotas({ provider: 'codex' }),
  ];
  expect(outcomes.map((o) => o.status)).toEqual(['error', 'error']);
  expect(JSON.stringify([outcomes, logged])).not.toContain(SECRET);
  expect(logged.length).toBeGreaterThan(0);
});

test('the real port starts claude with no turn, no hooks and no MCP servers, as the account, and always closes it', async () => {
  const started: { prompt: unknown; options: Record<string, unknown> }[] = [];
  let closed = 0;
  let answers: () => Promise<unknown> = async () => claudeUsage;
  const query = ((given: (typeof started)[number]) => {
    started.push(given);
    return { initializationResult: async () => ({ account: { email: 'a' } }), usage_EXPERIMENTAL_MAY_CHANGE_DO_NOT_RELY_ON_THIS_API_YET: () => answers(), close: () => void closed++ };
  }) as unknown as Parameters<typeof claudeUsageOver>[0];
  const ask = claudeUsageOver(query, (command) => command ?? '/bin/claude');
  expect(await ask({ configDir: '/cfg', timeoutMs: 1000 })).toEqual({ account: { email: 'a' }, usage: claudeUsage });
  expect(started[0]!.options).toMatchObject({ pathToClaudeCodeExecutable: '/bin/claude', persistSession: false, settings: { disableAllHooks: true }, strictMcpConfig: true, env: { CLAUDE_CONFIG_DIR: '/cfg' } });
  answers = () => new Promise(() => {});
  await expect(ask({ timeoutMs: 5 })).rejects.toMatchObject({ code: 'ETIMEDOUT' });
  expect(closed).toBe(2);
  await expect(claudeUsageOver(query, () => { throw new Error('none'); })({ timeoutMs: 5 })).rejects.toMatchObject({ code: 'ENOENT' });
});

// ---- Codex

const codexLimits = {
  result: {
    rateLimits: { limitId: 'codex', primary: { usedPercent: 12, windowDurationMins: 300, resetsAt: 1_800_000_900 }, secondary: { usedPercent: 140, windowDurationMins: 10_080, resetsAt: 1_800_050_000 }, credits: { hasCredits: true, unlimited: false, balance: '5.00' }, planType: 'plus' },
    rateLimitsByLimitId: {
      codex: { limitId: 'codex', primary: { usedPercent: 12, windowDurationMins: 300, resetsAt: 1_800_000_900 }, secondary: { usedPercent: 140, windowDurationMins: 10_080, resetsAt: 1_800_050_000 } },
      spark: { limitId: 'spark', limitName: 'Spark', primary: { usedPercent: 99, windowDurationMins: 300, resetsAt: 1_800_000_100 }, secondary: null },
    },
    rateLimitResetCredits: { availableCount: 1, credits: [] },
  },
};
const codex = { provider: 'codex' } as const;

test('codex ok: initialize, then account/rateLimits/read; model buckets never replace the main windows', async () => {
  const rpc = fakeRpc({ limits: codexLimits });
  const snapshot = await ports({ spawnRpc: rpc.spawnRpc }).quotas(codex);
  expect(rpc.sent.map((l) => JSON.parse(l).method)).toEqual(['initialize', 'initialized', 'account/rateLimits/read']);
  expect(snapshot).toEqual({
    provider: 'codex',
    status: 'ok',
    checkedAt: NOW,
    planType: 'plus',
    windows: [
      { id: 'codex:primary', label: '5h', usedPercent: 12, resetsAt: 1_800_000_900_000 },
      { id: 'codex:secondary', label: '7d', usedPercent: 100, resetsAt: 1_800_050_000_000 },
      { id: 'spark:primary', label: 'Spark 5h', group: 'spark', usedPercent: 99, resetsAt: 1_800_000_100_000 },
    ],
    credits: { hasCredits: true, unlimited: false, balance: '5.00' },
    rateLimitResetCredits: { availableCount: 1, credits: [] },
  });
  expect(rpc.killed()).toBeGreaterThan(0);
});

test('codex without a secondary window, or a weekly-only plan, still reads', async () => {
  const limits = { result: { rateLimits: { primary: { usedPercent: 98, windowDurationMins: 43_200, resetsAt: 1_800_000_900 }, secondary: null } } };
  expect((await ports({ spawnRpc: fakeRpc({ limits }).spawnRpc }).quotas(codex)).windows).toEqual([{ id: 'codex:primary', label: '30d', usedPercent: 98, resetsAt: 1_800_000_900_000 }]);
});

test('codex statuses: no binary is missing, an auth error is signed out, a 429 is rate limited, an early exit is unavailable', async () => {
  const startError = Object.assign(new Error('spawn codex ENOENT'), { code: 'ENOENT' });
  expect((await ports({ spawnRpc: fakeRpc({ startError, silent: true }).spawnRpc }).quotas(codex)).status).toBe('missing');
  expect((await ports({ spawnRpc: fakeRpc({ limits: { error: { message: 'codex account authentication required to read rate limits' } } }).spawnRpc }).quotas(codex)).status).toBe('signed_out');
  expect((await ports({ spawnRpc: fakeRpc({ limits: { error: { message: 'HTTP 429 Too Many Requests' } } }).spawnRpc }).quotas(codex)).status).toBe('rate_limited');
  expect((await ports({ spawnRpc: fakeRpc({ startError: new Error('exited'), silent: true }).spawnRpc }).quotas(codex)).status).toBe('unavailable');
  expect((await ports({ spawnRpc: fakeRpc({ limits: { result: { nonsense: true } } }).spawnRpc }).quotas(codex)).status).toBe('error');
});

test('codex rate limited keeps the last known windows, stale', async () => {
  let reply: unknown = codexLimits;
  const { quotas, clock } = ports({ spawnRpc: () => fakeRpc({ limits: reply }).spawnRpc() });
  const good = await quotas(codex);
  reply = { error: { message: '429' } };
  clock.advance(QUOTA_KEPT_MS);
  expect(await quotas(codex)).toMatchObject({ status: 'rate_limited', stale: true, windows: good.windows, credits: good.credits });
});

test('codex that never answers is an error at the limit and its child is ended', async () => {
  const rpc = fakeRpc({ silent: true });
  const { quotas, clock } = ports({ spawnRpc: rpc.spawnRpc });
  const pending = quotas(codex);
  await clock.expire();
  expect(await pending).toMatchObject({ status: 'error', message: 'the check timed out' });
  expect(rpc.killed()).toBeGreaterThan(0);
});

// ---- Antigravity

const agyAnswer = {
  status: 'SUCCESS',
  command: {
    data: {
      groups: [
        { name: 'Gemini Models', buckets: [{ id: 'gemini-weekly', name: 'Weekly Limit Remaining', remaining_fraction: 0.88, reset_time: '2026-11-18T03:22:14Z' }, { id: 'gemini-5h', name: 'Five Hour Limit Remaining', remaining_fraction: 1.2, reset_time: '2026-11-13T06:50:36Z' }] },
        { name: 'Claude and GPT models', buckets: [{ id: '3p-5h', name: 'Five Hour Limit Remaining', description: 'it will fully refresh in 2 hours', remaining_fraction: 0.25 }] },
        { name: 'Dynamic Pool', buckets: [{ id: 'dyn', name: 'Weekly', remaining_fraction: 0, reset_time: '2026-11-20T04:22:01Z' }] },
      ],
    },
  },
};
const agy = { provider: 'agy' } as const;

test('agy ok: every pool the CLI reports, remaining turned into used, a reset time or its own words, and the credits notice', async () => {
  const ran: [string, string[], NodeJS.ProcessEnv][] = [];
  const { quotas } = ports({ run: async (command, args, { env }) => (ran.push([command, args, env]), { code: 0, stdout: JSON.stringify(agyAnswer) }) });
  const snapshot = await quotas(agy);
  expect(ran[0]![0]).toBe('agy');
  expect(ran[0]![1]).toEqual(['-p', '/usage', '--output-format', 'json']);
  expect(ran[0]![2].BROWSER).toBe('true');
  expect(snapshot.aiCreditsNotice).toBe('Unavailable via native CLI');
  expect(snapshot.windows.map((w) => [w.id, w.group, Math.round(w.usedPercent)])).toEqual([
    ['gemini-weekly', 'Gemini Models', 12],
    ['gemini-5h', 'Gemini Models', 0],
    ['3p-5h', 'Claude and GPT models', 75],
    ['dyn', 'Dynamic Pool', 100],
  ]);
  expect(snapshot.windows[0]!.resetsAt).toBe(Date.parse('2026-11-18T03:22:14Z'));
  expect(snapshot.windows[2]).toMatchObject({ resetLabel: 'it will fully refresh in 2 hours' });
  expect(snapshot.windows[2]!.resetsAt).toBeUndefined();
});

test('agy statuses: no binary is missing, a timeout and an unreadable answer are errors, a login prompt is signed out', async () => {
  expect((await ports({ run: async () => { throw errorWith('ENOENT'); } }).quotas(agy)).status).toBe('missing');
  expect((await ports({ run: async () => { throw errorWith('ETIMEDOUT'); } }).quotas(agy)).status).toBe('error');
  expect((await ports({ run: async () => ({ code: 0, stdout: '<html>' }) }).quotas(agy)).status).toBe('error');
  expect((await ports({ run: async () => ({ code: 1, stdout: '' }) }).quotas(agy)).status).toBe('unavailable');
  expect((await ports({ run: async () => ({ code: 0, stdout: JSON.stringify({ status: 'ERROR', response: 'Please sign in to Antigravity' }) }) }).quotas(agy)).status).toBe('signed_out');
  expect((await ports({ run: async () => ({ code: 0, stdout: JSON.stringify({ status: 'SUCCESS', response: 'hi' }) }) }).quotas(agy)).status).toBe('error');
});

// ---- Local servers

const local = { provider: 'local' } as const;

test('local servers: which answer, with the models they have', async () => {
  const { quotas } = ports({ localModels: async (kind) => { if (kind === 'ollama') throw new Error('down'); return ['qwen']; } });
  expect(await quotas(local)).toEqual({
    provider: 'local',
    status: 'ok',
    checkedAt: NOW,
    windows: [],
    servers: [{ kind: 'lmstudio', running: true, models: ['qwen'] }, { kind: 'ollama', running: false, models: [] }],
  });
});

// ---- The cache

function counted() {
  let calls = 0;
  const release: (() => void)[] = [];
  const t = ports({
    claudeUsage: () => (calls++, new Promise((resolve) => release.push(() => resolve(claudeSays(claudeUsage))))),
  });
  return { ...t, calls: () => calls, release: () => release.splice(0).forEach((r) => r()) };
}

test('calls that arrive while a probe runs share it', async () => {
  const t = counted();
  const all = [t.quotas(claude), t.quotas(claude), t.quotas(claude, { refresh: true })];
  await vi.waitFor(() => expect(t.calls()).toBe(1));
  t.release();
  const [a, b, c] = await Promise.all(all);
  expect(t.calls()).toBe(1);
  expect(a).toBe(b);
  expect(a).toBe(c);
});

test('providers and accounts are cached apart, and one failing does not touch the others', async () => {
  const { quotas } = ports({ claudeUsage: async () => claudeSays(claudeUsage) });
  const [a, b] = await Promise.all([quotas(claude), quotas({ provider: 'claude', configDir: '/other' }), quotas(local)]);
  expect(a.status).toBe('ok');
  expect(b.status).toBe('ok');
  expect((await quotas(local)).status).toBe('unavailable');
  expect((await quotas(claude)).status).toBe('ok');
});
