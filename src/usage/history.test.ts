import { appendFileSync, mkdirSync, mkdtempSync, rmSync, utimesSync, writeFileSync } from 'node:fs';
import { tmpdir } from 'node:os';
import { join } from 'node:path';
import Database from 'better-sqlite3';
import { afterEach, beforeEach, expect, test, vi } from 'vitest';
import type { ChatAgent } from '../sessions/config.ts';
import { openSessionsDatabase } from '../sessions/db.ts';
import { chatTurns, sessions } from '../sessions/schema.ts';
import type { Providers } from '../config/providers.ts';
import { openDatabase } from '../storage/db.ts';
import { epics } from '../storage/schema.ts';
import { executions, type ExecutionUsage } from '../storage/executions.ts';
import { protoFields } from './agy.ts';
import { createHistory, SCAN_VERSION, type HistoryFilter, type HistoryPorts, type HistoryRoots } from './history.ts';
import { realHistoryPorts } from './real.ts';

const warn = vi.hoisted(() => vi.fn());
vi.mock('@ashulab/universal-logger', () => ({ createScopedLogger: () => ({ debug() {}, info() {}, warn, error() {} }) }));

const NOW = new Date(2026, 10, 13, 12).getTime(); // local noon, so the day does not depend on the time zone
const HOUR = 3_600_000;
const DAY = 24 * HOUR;
const iso = (ms: number) => new Date(ms).toISOString();
const week: HistoryFilter = { days: 7 };

let dir: string;
let bytesRead: number;
let reads: string[]; // the paths that were opened
let ports: HistoryPorts;
beforeEach(() => {
  dir = mkdtempSync(join(tmpdir(), 'history-'));
  bytesRead = 0;
  reads = [];
  ports = {
    clock: { now: () => NOW, after: () => () => {} },
    ...realHistoryPorts,
    files: { ...realHistoryPorts.files, read: async (path, from) => { reads.push(path); const buffer = await realHistoryPorts.files.read(path, from); bytesRead += buffer.length; return buffer; } },
  };
});
afterEach(() => rmSync(dir, { recursive: true, force: true }));

const roots = (): HistoryRoots => ({ claude: [join(dir, 'claude')], codex: [join(dir, 'codex')], agy: [join(dir, 'agy')] });
function setup(accounts: Providers = {}, agents: ChatAgent[] = []) {
  const sessionsDb = openSessionsDatabase(join(dir, 'sessions.db'));
  const engineDbFile = join(dir, 'engine', 'carrier.db');
  const history = createHistory(ports, { db: sessionsDb, engineDbFile });
  return { sessionsDb, engineDbFile, run: (filter: HistoryFilter = week, r = roots()) => history(filter, { accounts, agents, roots: r }) };
}
const write = (path: string, lines: string[]) => (mkdirSync(join(path, '..'), { recursive: true }), writeFileSync(path, lines.map((l) => `${l}\n`).join('')));

const claudeLine = (o: { id: string; req?: string; session?: string; model?: string; at?: number; input?: number; cacheRead?: number; cacheWrite?: number; output?: number; cwd?: string }) =>
  JSON.stringify({ type: 'assistant', sessionId: o.session ?? 'c1', requestId: o.req ?? 'r1', timestamp: iso(o.at ?? NOW - HOUR), cwd: o.cwd ?? '/work/app', message: { id: o.id, model: o.model ?? 'claude-sonnet-4-5', usage: { input_tokens: o.input ?? 0, cache_read_input_tokens: o.cacheRead ?? 0, cache_creation_input_tokens: o.cacheWrite ?? 0, output_tokens: o.output ?? 0 } } });

const codexLog = (session: string, snapshots: { input: number; cached: number; output: number; reasoning?: number }[], model = 'gpt-5-codex', at = NOW - HOUR) => [
  JSON.stringify({ type: 'session_meta', payload: { id: session, cwd: '/work/cx' } }),
  JSON.stringify({ type: 'turn_context', payload: { model } }),
  ...snapshots.flatMap((s, i) => {
    const line = JSON.stringify({ type: 'event_msg', timestamp: iso(at + i), payload: { type: 'token_count', info: { total_token_usage: { total: s.input + s.output }, last_token_usage: { input_tokens: s.input, cached_input_tokens: s.cached, output_tokens: s.output, reasoning_output_tokens: s.reasoning ?? 0 } } } });
    return [line];
  }),
];

function insertChat(sessionsDb: ReturnType<typeof openSessionsDatabase>, o: { id: string; nativeId?: string | null; agent?: string; harness?: 'claude' | 'codex' | 'agy'; at?: number; model?: string | null; usage: Record<string, number> }) {
  sessionsDb.insert(sessions).values({ id: o.id, agent: o.agent ?? 'claude', harness: o.harness ?? 'claude', folder: `/work/${o.id}`, nativeId: o.nativeId ?? null, createdAt: 1, lastActiveAt: 1 }).run();
  insertTurn(sessionsDb, { ...o, agent: o.agent ?? 'claude', harness: o.harness ?? 'claude', nativeId: o.nativeId ?? null });
}

/** A turn on a session that exists, with the harness, agent and conversation that ran it. */
function insertTurn(sessionsDb: ReturnType<typeof openSessionsDatabase>, o: { id: string; nativeId: string | null; agent: string; harness: 'claude' | 'codex' | 'agy'; at?: number; model?: string | null; usage: Record<string, number> }) {
  sessionsDb.insert(chatTurns).values({ sessionId: o.id, harness: o.harness, agent: o.agent, nativeId: o.nativeId, startedAt: o.at ?? NOW - HOUR, model: o.model === undefined ? 'claude-sonnet-4-5' : o.model, outcome: 'ok', durationMs: 1, toolCalls: 0, usage: o.usage }).run();
}

function insertEpicRun(file: string, o: { executionId: string; sessionId: string | null; harness?: string; provider?: string | null; option?: string | null; model?: string; usage: ExecutionUsage | null; repo?: string }) {
  mkdirSync(join(file, '..'), { recursive: true });
  const db = openDatabase(file);
  const epic = db.insert(epics).values({ repo: o.repo ?? 'acme/app', issue: Math.floor(Math.random() * 1e9) }).returning().get();
  db.insert(executions).values({ executionId: o.executionId, epicId: epic.id, stage: 'ship', sessionId: o.sessionId, harness: o.harness ?? 'claude', model: o.model ?? 'claude-sonnet-4-5', provider: o.provider ?? null, option: o.option ?? null, usage: o.usage, resultPath: '/r.json', startedAt: NOW - 2 * HOUR, finishedAt: NOW - HOUR }).run();
  db.$client.close();
}
const usage = (inputTokens: number, outputTokens: number, costUsd: number | null = null): ExecutionUsage => ({ inputTokens, cachedInputTokens: 0, cacheWriteTokens: 0, outputTokens, reasoningTokens: 0, costUsd });

// ---- Claude transcripts

test('a streamed Claude message and a forked copy of it count once, at the final token counts, and a synthetic or malformed line counts for nothing', async () => {
  write(join(dir, 'claude', 'p', 'a.jsonl'), [
    claudeLine({ id: 'm1', input: 100, output: 5 }),
    claudeLine({ id: 'm1', input: 100, output: 40, cacheRead: 1000, cacheWrite: 200 }), // the same message, written again as it grew
    'this is not json',
    '{"type":"assistant","message":"nope"}',
    claudeLine({ id: 'm2', model: '<synthetic>', input: 9999 }),
    claudeLine({ id: 'm3', req: 'r3', input: 10, output: 10 }),
  ]);
  write(join(dir, 'claude', 'p', 'b-fork.jsonl'), [claudeLine({ id: 'm1', input: 100, output: 40, cacheRead: 1000, cacheWrite: 200 }), claudeLine({ id: 'm1', req: 'other-request', input: 1, output: 1 })]);
  const { run } = setup();
  const result = await run();
  expect(result.totals.tokens).toEqual({ input: 100 + 10 + 1, cachedInput: 1000, cacheWrite: 200, output: 40 + 10 + 1, reasoning: 0 });
  expect(result.totals.turns).toBe(3);
  expect(result.byModel).toMatchObject([{ model: 'claude-sonnet-4-5', provider: 'claude', costStatus: 'priced', isLocal: false }]);
  expect(result.byWorkspace).toMatchObject([{ workspace: '/work/app', source: 'external', turns: 3 }]);
});

// A fork of a Codex thread in `legacy` history mode, as 0.174.0 writes it: its own `session_meta`, the source's, then the source's turns up to the cut with their
// `token_count` lines under new timestamps, then its own. In `paginated` mode nothing is copied. docs/research/session-fork-spike.md.
test('what a forked Codex rollout repeats of its source is not counted again, whether or not the source is still there', async () => {
  const id = (n: number) => `01a25576-000${n}-7000-8000-000000000000`; // UUIDv7: made in the order of n
  const [source, first, second, thread, own] = [id(1), id(2), id(3), id(4), id(5)];
  const meta = (session: string) => JSON.stringify({ type: 'session_meta', payload: { id: session, cwd: '/work/cx' } });
  const turnOf = (turn: string, total: number, input: number, at: number) => [
    JSON.stringify({ type: 'event_msg', timestamp: iso(at), payload: { type: 'task_started', turn_id: turn } }),
    JSON.stringify({ type: 'event_msg', timestamp: iso(at), payload: { type: 'token_count', info: { total_token_usage: { total }, last_token_usage: { input_tokens: input, output_tokens: 1 } } } }),
  ];
  const rollout = join(dir, 'codex', '2026', 'rollout-source.jsonl');
  write(rollout, [meta(source), ...turnOf(first, 101, 100, NOW - 3 * HOUR), ...turnOf(second, 303, 200, NOW - 3 * HOUR)]);
  write(join(dir, 'codex', '2026', 'rollout-fork.jsonl'), [meta(thread), meta(source), ...turnOf(first, 101, 100, NOW - HOUR), ...turnOf(own, 502, 400, NOW - HOUR)]);
  const { sessionsDb, run } = setup();
  expect((await run()).totals.tokens).toMatchObject({ input: 700, output: 3 });

  // the fork's file is the fork's: a chat on it takes what it ran, and the source's stays
  insertChat(sessionsDb, { id: 's1', nativeId: thread, harness: 'codex', usage: { inputTokens: 400, outputTokens: 1 } });
  expect((await run()).totals.tokens).toMatchObject({ input: 700, output: 3 });

  rmSync(rollout);
  expect((await run()).totals.tokens).toMatchObject({ input: 400, output: 1 });
});

test('a file that grew but whose earlier bytes changed is read again from the start', async () => {
  const file = join(dir, 'claude', 'p', 'a.jsonl');
  write(file, [claudeLine({ id: 'm1', input: 100 })]);
  const { run } = setup();
  await run();
  write(file, [claudeLine({ id: 'n1', input: 3, model: 'claude-haiku-4-5' }), claudeLine({ id: 'n2', input: 4 }), claudeLine({ id: 'n3', input: 5 })]);
  expect((await run()).totals.tokens.input).toBe(12);
});

// ---- What is not read: logs older than the window, lines that count for nothing, and files of roots that were not listed

const age = (path: string, at: number) => utimesSync(path, at / 1000, at / 1000);

test('the last 24 hours are a bar an hour, from 23 hours ago to the hour that is running, and leave out what is older', async () => {
  const log = join(dir, 'codex', '2026', 'hours.jsonl');
  write(log, [
    ...codexLog('cx-now', [{ input: 5, cached: 0, output: 1 }], 'gpt-5-codex', NOW), // 12:00 today
    ...codexLog('cx-early', [{ input: 7, cached: 0, output: 1 }], 'gpt-5-codex', NOW - 5 * HOUR), // 07:00 today
    ...codexLog('cx-edge', [{ input: 11, cached: 0, output: 1 }], 'gpt-5-codex', NOW - 23 * HOUR), // 13:00 yesterday: the first bar
    ...codexLog('cx-old', [{ input: 1000, cached: 0, output: 1 }], 'gpt-5-codex', NOW - 25 * HOUR), // 11:00 yesterday: out
  ]);
  const { run } = setup();
  const last = await run({ days: 1 });
  const hour = (ms: number) => { const d = new Date(ms); return `${d.getFullYear()}-${String(d.getMonth() + 1).padStart(2, '0')}-${String(d.getDate()).padStart(2, '0')}T${String(d.getHours()).padStart(2, '0')}`; };
  expect(last.days).toHaveLength(24);
  expect(last.days[0]?.date).toBe(hour(NOW - 23 * HOUR));
  expect(last.days.at(-1)?.date).toBe(hour(NOW));
  expect(last.days.at(-1)).toMatchObject({ turns: 1, tokens: { input: 5 } });
  expect(last.days.find((d) => d.date === hour(NOW - 5 * HOUR))).toMatchObject({ turns: 1, tokens: { input: 7 } });
  expect(last.days[0]).toMatchObject({ turns: 1, tokens: { input: 11 } });
  expect(last.totals.tokens.input).toBe(23);
  expect(last.since).toBe(new Date(NOW - 23 * HOUR).setMinutes(0, 0, 0));
});

test('a message copied into a newer log with a fresh timestamp counts once, from that copy', async () => {
  const old = join(dir, 'claude', 'p', 'a-old.jsonl');
  write(old, [claudeLine({ id: 'm1', input: 100, output: 5, at: NOW - 40 * DAY })]);
  age(old, NOW - 40 * DAY);
  write(join(dir, 'claude', 'p', 'b-fork.jsonl'), [claudeLine({ id: 'm1', input: 100, output: 5, at: NOW - HOUR })]);
  const { run } = setup();
  expect((await run(week)).totals.turns).toBe(1); // without the skip, the old copy listed first would win and be dropped
  expect(reads.map((path) => path.split('/').pop())).toEqual(['b-fork.jsonl']);
});

test('a look at one Antigravity folder does not make the next look open the databases of the other again', async () => {
  agyDb(join(dir, 'agy1', 'conv-1.db'), [generation('Gemini 2.5 Pro', agyUsage({ input: 300, output: 40, id: 'call-1' }))], []);
  agyDb(join(dir, 'agy2', 'conv-2.db'), [generation('Gemini 2.5 Pro', agyUsage({ input: 50, output: 5, id: 'call-2' }))], []);
  const opened: string[] = [];
  ports = { ...ports, openReadonly: (file) => (opened.push(file), realHistoryPorts.openReadonly(file)) };
  const { run } = setup();
  const both = { claude: [], codex: [], agy: [join(dir, 'agy1'), join(dir, 'agy2')] };
  await run(week, both);
  await run(week, { ...both, agy: [join(dir, 'agy1')] });
  opened.length = 0;
  expect((await run(week, both)).totals.tokens.input).toBe(350);
  expect(opened.filter((file) => file.endsWith('.db') && file.includes('agy'))).toEqual([]);
});

test('a message first written in an old log does not count in a week, even when a newer fork copies it', async () => {
  const old = join(dir, 'claude', 'p', 'old.jsonl');
  const line = claudeLine({ id: 'm1', input: 100, output: 5, at: NOW - 40 * DAY });
  write(old, [line]);
  age(old, NOW - 40 * DAY);
  write(join(dir, 'claude', 'p', 'fork.jsonl'), [line]);
  const { run } = setup();
  expect((await run(week)).totals.turns).toBe(0);
  expect((await run({ days: 90 })).totals.turns).toBe(1);
});

// ---- A host that restarts: what was read is kept in sessions.db

const rowsOf = (sessionsDb: ReturnType<typeof setup>['sessionsDb']) => sessionsDb.$client.prepare('select count(*) from usage_scan_files').pluck().get() as number;

function seeded() {
  write(join(dir, 'claude', 'p', 'a.jsonl'), [claudeLine({ id: 'm1', input: 100, output: 10 }), claudeLine({ id: 'm2', input: 5, output: 1 })]);
  write(join(dir, 'codex', '2026', 'r.jsonl'), codexLog('cx-1', [{ input: 1000, cached: 800, output: 50, reasoning: 20 }, { input: 300, cached: 0, output: 10 }]));
}

test('a row of another parser version is read again and written with the current one', async () => {
  seeded();
  const first = setup();
  await first.run();
  first.sessionsDb.$client.prepare('update usage_scan_files set version = 0').run();
  bytesRead = 0;
  const restarted = setup();
  expect((await restarted.run()).totals.turns).toBe(4);
  expect(bytesRead).toBeGreaterThan(0);
  expect(restarted.sessionsDb.$client.prepare('select distinct version from usage_scan_files').pluck().all()).toEqual([SCAN_VERSION]);
});

test('a file that is gone loses its row, and a row under a root that was not listed stays', async () => {
  seeded();
  const first = setup();
  await first.run();
  expect(rowsOf(first.sessionsDb)).toBe(2);

  await setup().run(week, { claude: roots().claude, codex: [], agy: [] }); // an account filter: Codex was not asked about
  expect(rowsOf(first.sessionsDb)).toBe(2);

  rmSync(join(dir, 'claude', 'p', 'a.jsonl'));
  await setup().run(week, { claude: roots().claude, codex: [], agy: [] });
  expect(rowsOf(first.sessionsDb)).toBe(1); // the Claude file's row went, the Codex one stayed
  expect(first.sessionsDb.$client.prepare('select kind from usage_scan_files').pluck().all()).toEqual(['codex']);
});

test('two looks at once, as the app asks for a week and a month, count a line that was appended once, also after a restart', async () => {
  const file = join(dir, 'codex', '2026', 'r.jsonl');
  const log = codexLog('cx-1', [{ input: 10, cached: 0, output: 1 }, { input: 20, cached: 0, output: 2 }, { input: 30, cached: 0, output: 3 }]);
  write(file, log.slice(0, 3));
  const { run } = setup();
  await run();
  appendFileSync(file, `${log.slice(3).join('\n')}\n`);
  const [week7, month] = await Promise.all([run(week), run({ days: 30 })]);
  expect([week7.totals.turns, month.totals.turns]).toEqual([3, 3]);
  expect((await setup().run()).totals.turns).toBe(3); // and what was kept is not the doubled state
});

test('a row whose state is valid JSON of another shape is read again from the file, for each kind', async () => {
  seeded();
  const first = setup();
  const before = await first.run();
  first.sessionsDb.$client.prepare("update usage_scan_files set state = '{}'").run();
  warn.mockClear();
  bytesRead = 0;
  expect(await setup().run()).toEqual(before);
  expect(bytesRead).toBeGreaterThan(0);
  expect(warn).toHaveBeenCalledTimes(2);
});

test('a group of rows that failed to be written is written by the next look, and the groups before it stay', async () => {
  for (let i = 0; i < 250; i++) write(join(dir, 'claude', 'p', `f${i}.jsonl`), [claudeLine({ id: `m${i}`, input: 1 })]);
  const { run, sessionsDb } = setup();
  sessionsDb.$client.exec("create trigger fail_second_group before insert on usage_scan_files when (select count(*) from usage_scan_files) >= 100 begin select raise(abort, 'busy'); end");
  expect((await run()).totals.turns).toBe(250); // the answer does not depend on the index
  expect(rowsOf(sessionsDb)).toBe(100);
  sessionsDb.$client.exec('drop trigger fail_second_group');
  bytesRead = 0;
  await run(); // nothing changed in the files
  expect(rowsOf(sessionsDb)).toBe(250);
  expect(bytesRead).toBe(0);
});

test('a row with the right shape and records that are not records is read again from the file', async () => {
  seeded();
  const first = setup();
  const before = await first.run();
  first.sessionsDb.$client.prepare(`update usage_scan_files set state = '{"sessionId":"x","model":"m","workspace":"","records":[{"at":1}]}' where kind = 'codex'`).run();
  first.sessionsDb.$client.prepare(`update usage_scan_files set state = '[["k",{"at":1}]]' where kind = 'claude'`).run();
  warn.mockClear();
  bytesRead = 0;
  expect(await setup().run()).toEqual(before);
  expect(bytesRead).toBeGreaterThan(0);
  expect(warn).toHaveBeenCalledTimes(2);
});

test('a look that fails does not hold the ones queued behind it', async () => {
  seeded();
  const { run } = setup();
  const now = ports.clock.now;
  let failures = 1; // the first look to read the clock fails
  ports.clock.now = () => {
    if (failures-- > 0) throw new Error('clock');
    return now();
  };
  const [failed, after] = await Promise.allSettled([run(), run()]);
  expect(failed.status).toBe('rejected');
  expect(after.status).toBe('fulfilled');
});

test('a failure writing the index does not fail the call', async () => {
  seeded();
  const first = setup();
  first.sessionsDb.$client.exec('drop table usage_scan_files');
  warn.mockClear();
  expect((await first.run()).totals.turns).toBe(4);
  expect(warn).toHaveBeenCalled();
});

// ---- Codex

test('Codex counts input without the cached tokens, once per changed snapshot, and keeps reasoning inside output', async () => {
  write(join(dir, 'codex', '2026', 'rollout-1.jsonl'), [
    ...codexLog('cx-1', [{ input: 1000, cached: 800, output: 50, reasoning: 20 }, { input: 1000, cached: 800, output: 50, reasoning: 20 }]),
    'garbage', // the second snapshot above has the same running total as the first: the same step written twice
  ]);
  appendFileSync(join(dir, 'codex', '2026', 'rollout-1.jsonl'), `${codexLog('cx-1', [{ input: 500, cached: 600, output: 5 }])[2]!.replace('"total":505', '"total":506')}\n`); // a cached count above the input never goes negative
  const { run } = setup();
  const result = await run();
  expect(result.totals.tokens).toEqual({ input: 200 + 0, cachedInput: 800 + 600, cacheWrite: 0, output: 55, reasoning: 20 });
  expect(result.totals.turns).toBe(2);
  expect(result.byModel[0]).toMatchObject({ model: 'gpt-5-codex', provider: 'codex' });
  expect(result.byWorkspace[0]).toMatchObject({ workspace: '/work/cx', source: 'external' });
});

// ---- Antigravity

const varint = (n: number) => {
  const out: number[] = [];
  for (; n >= 128; n = Math.floor(n / 128)) out.push((n % 128) | 128);
  out.push(n);
  return out;
};
const num = (field: number, value: number) => [...varint(field * 8), ...varint(value)];
const bytes = (field: number, value: number[] | string) => {
  const body = typeof value === 'string' ? [...Buffer.from(value)] : value;
  return [...varint(field * 8 + 2), ...varint(body.length), ...body];
};
const agyUsage = (o: { input?: number; output?: number; cached?: number; id?: string }) => [...num(2, o.input ?? 0), ...num(3, o.output ?? 0), ...num(5, o.cached ?? 0), ...(o.id ? bytes(11, o.id) : [])];
// field 2 as int64 -1, ten bytes long, as real databases hold next to the time
const minusOne = [0x10, ...Array<number>(9).fill(0xff), 0x01];
const generation = (model: string, usage: number[], seconds = Math.floor((NOW - HOUR) / 1000)) => Buffer.from(bytes(1, [...bytes(19, model), ...bytes(4, usage), ...bytes(9, [...minusOne, ...bytes(4, num(1, seconds))])]));
const step = (model: string, usage: number[]) => Buffer.from([...bytes(24, bytes(12, model)), ...bytes(9, usage), ...bytes(8, num(1, Math.floor((NOW - HOUR) / 1000)))]);

function agyDb(file: string, generations: Buffer[], steps: Buffer[]) {
  mkdirSync(join(file, '..'), { recursive: true });
  const db = new Database(file);
  db.exec('create table gen_metadata (idx integer, data blob); create table steps (idx integer, metadata blob)');
  generations.forEach((g, i) => db.prepare('insert into gen_metadata values (?, ?)').run(i, g));
  steps.forEach((s, i) => db.prepare('insert into steps values (?, ?)').run(i, s));
  db.close();
}

test('Antigravity conversations are read from their databases once per call id, and a corrupt file or blob does not fail the rollup', async () => {
  agyDb(join(dir, 'agy', 'conv-1.db'), [generation('Gemini 2.5 Pro', agyUsage({ input: 300, output: 40, cached: 100, id: 'call-1' }))], [
    step('gemini-2.5-pro', agyUsage({ input: 300, output: 60, cached: 100, id: 'call-1' })), // the same call, seen as a step
    step('gemini-2.5-pro', agyUsage({ input: 50, output: 5, id: 'call-2' })),
  ]);
  agyDb(join(dir, 'agy', 'conv-2.db'), [Buffer.from([0x0a, 0xff, 0xff])], []); // a blob that is cut short
  writeFileSync(join(dir, 'agy', 'conv-3.db'), 'this is not a sqlite file');
  agyDb(join(dir, 'agy', 'conv-4.db'), [], []);
  const { run } = setup();
  const result = await run();
  expect(result.totals.tokens).toEqual({ input: 350, cachedInput: 100, cacheWrite: 0, output: 65, reasoning: 0 });
  expect(result.byModel).toMatchObject([{ model: 'gemini-2.5-pro', provider: 'agy', costStatus: 'priced' }]);
  expect(result.totals.turns).toBe(2);
});

test('a negative Antigravity count is nothing, and a varint over 64 bits is refused', async () => {
  agyDb(join(dir, 'agy', 'conv-1.db'), [], [step('gemini-2.5-pro', [...minusOne, ...num(3, 5)])]); // field 2 is the input
  const { run } = setup();
  expect((await run()).totals.tokens).toMatchObject({ input: 0, output: 5 });
  expect(() => protoFields(Uint8Array.from([...minusOne.slice(0, -1), 0x7f]))).toThrow('varint too long');
});

test('an Antigravity database not written since the window began is not read, and an empty -wal is no write', async () => {
  for (const [name, wal, input] of [['idle', '', 1], ['live', 'x', 2]] as const) {
    const file = join(dir, 'agy', `${name}.db`);
    agyDb(file, [generation('gemini-2.5-pro', agyUsage({ input, id: name }))], []);
    age(file, NOW - 400 * 24 * HOUR);
    writeFileSync(`${file}-wal`, wal);
    age(`${file}-wal`, NOW);
  }
  const { run } = setup();
  expect((await run()).totals.tokens.input).toBe(2);
});

test('an Antigravity generation with no time takes the one of its step, not the last write of the file', async () => {
  const file = join(dir, 'agy', 'conv-1.db');
  agyDb(file, [generation('gemini-2.5-pro', agyUsage({ input: 7, id: 'call-1' }), 0)], [step('gemini-2.5-pro', agyUsage({ input: 7, id: 'call-1' }))]);
  age(file, NOW - 3 * DAY);
  const { run } = setup();
  const week = await run({ days: 7 });
  expect(week.days.at(-1)).toMatchObject({ date: '2026-11-13', turns: 1, tokens: { input: 7 } }); // the step's day
});

// ---- Carrier sources

test('an engine database that cannot be read is skipped', async () => {
  const { sessionsDb, run, engineDbFile } = setup();
  mkdirSync(join(engineDbFile, '..'), { recursive: true });
  writeFileSync(engineDbFile, 'not a database');
  insertChat(sessionsDb, { id: 's1', usage: { input_tokens: 10 } });
  expect((await run()).totals.tokens.input).toBe(10);
});

test('Codex chat turns subtract the cached tokens from the input', async () => {
  const { sessionsDb, run } = setup();
  insertChat(sessionsDb, { id: 's1', harness: 'codex', agent: 'codex', model: 'gpt-5-codex', usage: { inputTokens: 1000, cachedInputTokens: 900, outputTokens: 20, reasoningOutputTokens: 5 } });
  expect((await run()).totals.tokens).toEqual({ input: 100, cachedInput: 900, cacheWrite: 0, output: 20, reasoning: 5 });
});

test('Antigravity chat turns keep the cache apart from the input and count the reasoning once, inside the output', async () => {
  const { sessionsDb, run } = setup();
  insertChat(sessionsDb, { id: 's1', harness: 'agy', agent: 'agy', model: 'gemini-4-neon', usage: { inputTokens: 100, cacheReadInputTokens: 900, cacheCreationInputTokens: 7, outputTokens: 20, thoughtTokens: 5 } });
  expect((await run()).totals.tokens).toEqual({ input: 100, cachedInput: 900, cacheWrite: 7, output: 20, reasoning: 0 });
});

test('an epic run is read from the engine database by model, with the cost the CLI reported', async () => {
  const { engineDbFile, run } = setup();
  insertEpicRun(engineDbFile, { executionId: 'e1', sessionId: 'sess-e1', usage: { ...usage(30, 10, 1.5), byModel: { 'claude-sonnet-4-5': usage(20, 5, 1), 'claude-haiku-4-5': usage(10, 5, 0.5) } } });
  insertEpicRun(engineDbFile, { executionId: 'e2', sessionId: 'sess-e2', usage: null }); // an older run, with no usage
  const result = await run();
  expect(result.totals).toMatchObject({ costUsd: 1.5, turns: 2, tokens: { input: 30, output: 10 } });
  expect(result.byWorkspace).toMatchObject([{ workspace: 'acme/app', source: 'epic', turns: 2 }]);
});

test('an epic run with no usage leaves its session to the external transcripts', async () => {
  const { engineDbFile, run } = setup();
  insertEpicRun(engineDbFile, { executionId: 'e1', sessionId: 'S-KILLED', usage: null }); // killed before its result, or from before usage was recorded
  write(join(dir, 'claude', 'p', 'a.jsonl'), [claudeLine({ id: 'm1', session: 'S-KILLED', input: 77 })]);
  const result = await run();
  expect(result.totals.tokens.input).toBe(77);
  expect(result.byWorkspace).toMatchObject([{ source: 'external', turns: 1 }]);
});

test('a session in several sources counts once, in the first of epic, sessionsDb, external', async () => {
  const { sessionsDb, engineDbFile, run } = setup();
  insertEpicRun(engineDbFile, { executionId: 'e1', sessionId: 'S-EPIC', usage: usage(1000, 0) });
  insertChat(sessionsDb, { id: 'chat-a', nativeId: 'S-EPIC', usage: { input_tokens: 200 } }); // a chat that resumed the epic's session: the epic has it
  insertChat(sessionsDb, { id: 'chat-b', nativeId: 'S-CHAT', usage: { input_tokens: 30 } });
  write(join(dir, 'claude', 'p', 'a.jsonl'), [
    claudeLine({ id: 'm1', session: 'S-EPIC', input: 4000 }),
    claudeLine({ id: 'm2', session: 'S-CHAT', input: 500 }),
    claudeLine({ id: 'm3', session: 'S-EXT', input: 6 }),
  ]);
  write(join(dir, 'codex', 'r.jsonl'), codexLog('S-CHAT', [{ input: 70000, cached: 0, output: 1 }])); // the same id under another harness is another session
  const result = await run();
  expect(result.totals.tokens.input).toBe(1000 + 30 + 6 + 70000);
  const turns = (source: string) => result.byWorkspace.filter((w) => w.source === source).reduce((sum, w) => sum + w.turns, 0);
  expect([turns('epic'), turns('chat'), turns('external')]).toEqual([1, 1, 2]);
});

test('a session that changed agent is counted turn by turn on each turn\'s harness, and its first conversation is not counted again as external', async () => {
  const { sessionsDb, run } = setup();
  // the session is on Codex now, with its second conversation; its first turn ran on Claude
  insertChat(sessionsDb, { id: 's1', harness: 'codex', agent: 'codex', nativeId: 'CX-2', model: 'gpt-5-codex', usage: { inputTokens: 1000, cachedInputTokens: 900, outputTokens: 20 } });
  insertTurn(sessionsDb, { id: 's1', harness: 'claude', agent: 'claude', nativeId: 'CL-1', at: NOW - 2 * HOUR, usage: { input_tokens: 10, cache_read_input_tokens: 100, output_tokens: 5 } });
  write(join(dir, 'claude', 'p', 'a.jsonl'), [claudeLine({ id: 'm1', session: 'CL-1', input: 4000 })]);
  write(join(dir, 'codex', 'r.jsonl'), codexLog('CX-2', [{ input: 70000, cached: 0, output: 1 }]));
  const result = await run();
  expect(result.totals).toMatchObject({ turns: 2, tokens: { input: 110, cachedInput: 1000, output: 25 } });
  expect(result.byWorkspace.map((w) => [w.source, w.turns])).toEqual([['chat', 2]]);
});

// ---- Cost

test('a cloud model with no price is marked unpriced, keeps its tokens and adds no dollars', async () => {
  const { sessionsDb, run } = setup();
  insertChat(sessionsDb, { id: 's1', model: 'brand-new-model', usage: { input_tokens: 1_000_000, output_tokens: 1_000_000 } });
  insertChat(sessionsDb, { id: 's2', model: null, usage: { output_tokens: 1 } });
  const result = await run();
  expect(result.totals).toMatchObject({ costUsd: 0, tokens: { input: 1_000_000, output: 1_000_001 } });
  expect(result.byModel).toMatchObject([{ model: 'brand-new-model', costStatus: 'unpriced', costUsd: 0 }, { model: 'unknown', costStatus: 'unpriced' }]);
});

// ---- Window and filters

test('days, provider, source and search narrow the rollup and the chart has one entry per day', async () => {
  const { sessionsDb, engineDbFile, run } = setup();
  insertChat(sessionsDb, { id: 'recent', usage: { input_tokens: 1 } });
  insertChat(sessionsDb, { id: 'six-days-ago', at: NOW - 6 * 24 * HOUR, usage: { input_tokens: 2 } });
  insertChat(sessionsDb, { id: 'ten-days-ago', at: NOW - 10 * 24 * HOUR, usage: { input_tokens: 4 } });
  insertEpicRun(engineDbFile, { executionId: 'e1', sessionId: 'e', model: 'claude-opus-4-5', repo: 'acme/web', usage: usage(8, 0) });
  write(join(dir, 'codex', 'r.jsonl'), codexLog('x', [{ input: 16, cached: 0, output: 0 }]));

  const week = await run({ days: 7 });
  expect(week.days.map((d) => d.date)).toHaveLength(7);
  expect(week.days.at(-1)).toMatchObject({ date: '2026-11-13', turns: 3 });
  expect(week.totals.tokens.input).toBe(1 + 2 + 8 + 16);
  // each day is split by provider for the stacked chart
  expect(week.days.at(-1)?.providers.codex).toMatchObject({ turns: 1, tokens: { input: 16 } });
  expect(week.days.at(-1)?.providers.claude).toMatchObject({ turns: 2 });
  expect((await run({ days: 14 })).totals.tokens.input).toBe(1 + 2 + 4 + 8 + 16);
  expect((await run({ days: 7, source: 'epic' })).totals.tokens.input).toBe(8);
  expect((await run({ days: 7, source: 'external' })).totals.tokens.input).toBe(16);
  expect((await run({ days: 7, provider: 'codex' })).totals.tokens.input).toBe(16);
  expect((await run({ days: 7, search: 'OPUS' })).totals.tokens.input).toBe(8);
  expect((await run({ days: 7, search: 'acme/web' })).totals.tokens.input).toBe(8);
  expect((await run({ days: 7, search: 'nothing like it' })).totals).toMatchObject({ turns: 0, costUsd: 0 });
});

test('an account narrows the epic runs to the ones on it and the chat turns to its agents; `local` is the local servers', async () => {
  const accounts: Providers = { work: { harness: 'claude' }, home: { harness: 'claude' }, 'claude-lm': { harness: 'claude', provider: 'lmstudio' } };
  const { sessionsDb, engineDbFile, run } = setup(accounts, [{ name: 'coder', account: 'work' }, { name: 'qwen', account: 'claude-lm' }]);
  insertEpicRun(engineDbFile, { executionId: 'e1', sessionId: 'a', option: 'work', usage: usage(1, 0) });
  insertEpicRun(engineDbFile, { executionId: 'e2', sessionId: 'b', option: 'home', usage: usage(2, 0) });
  insertEpicRun(engineDbFile, { executionId: 'e3', sessionId: 'c', option: null, usage: usage(4, 0) }); // from before the account was recorded
  insertChat(sessionsDb, { id: 's1', agent: 'coder', usage: { input_tokens: 8 } });
  insertChat(sessionsDb, { id: 's2', agent: 'qwen', usage: { input_tokens: 16 } });
  insertChat(sessionsDb, { id: 's4', agent: 'coder', model: 'lmstudio:qwen/qwen3-4b', usage: { input_tokens: 128 } }); // a local model chosen in the chat
  insertChat(sessionsDb, { id: 's3', agent: 'gone', usage: { input_tokens: 32 } }); // an agent no longer in sessions.json
  write(join(dir, 'claude', 'p', 'a.jsonl'), [claudeLine({ id: 'm1', session: 'ext', input: 64 })]);
  expect((await run({ days: 7 })).totals.tokens.input).toBe(127 + 128);
  expect((await run({ days: 7 })).byModel).toContainEqual(expect.objectContaining({ model: 'qwen/qwen3-4b', provider: 'local', isLocal: true, costStatus: 'local' }));
  expect((await run({ days: 7, account: 'work' })).totals.tokens.input).toBe(1 + 8 + 64); // the external scan is narrowed by its roots, not here
  expect((await run({ days: 7, account: 'home' }, { claude: [], codex: [], agy: [] })).totals.tokens.input).toBe(2);
  expect((await run({ days: 7, account: 'local' }, { claude: [], codex: [], agy: [] })).totals.tokens.input).toBe(16 + 128);
});

test('a folder that cannot be listed is skipped and logged by the error name alone', async () => {
  warn.mockClear();
  ports.files.list = () => Promise.reject(Object.assign(new Error('EACCES: permission denied, /secret'), { name: 'PermissionError' }));
  const { run } = setup();
  expect((await run()).totals.turns).toBe(0);
  expect(warn).toHaveBeenCalledWith('a usage folder could not be listed', { name: 'PermissionError' });
});
