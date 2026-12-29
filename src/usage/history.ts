import { isChatHarness } from '../harnesses/names.ts';
import { basename, sep } from 'node:path';
import { createScopedLogger } from '@ashulab/universal-logger';
import { eq, gte, inArray, isNotNull } from 'drizzle-orm';
import { localModel } from '../sessions/local-models.ts';
import type { SessionsDb } from '../sessions/db.ts';
import { chatTurns, sessions, usageScanFiles, type usageScanKinds } from '../sessions/schema.ts';
import type { ChatAgent } from '../sessions/config.ts';
import type { Providers } from '../config/providers.ts';
import type { Clock } from '../orchestration/clock.ts';
import type { ExecutionUsage, ModelUsage } from '../storage/executions.ts';
import { readAgyRecords, type AgyRecord, type RowSource } from './agy.ts';
import { createPriceOverrides, normalizeModel, priceOf, type PriceOverride, type Tokens } from './pricing.ts';

const log = createScopedLogger('usage');

export type HistorySource = 'epic' | 'chat' | 'external';
export type HistoryHarness = 'claude' | 'codex' | 'agy';

export interface HistoryFilter {
  /** How many days back, a day a bar. `1` is the last 24 hours instead, an hour a bar, so the chart has something finer than a day to show. */
  days: 1 | 7 | 14 | 30 | 90;
  /** `local` is any turn on a local server, whatever harness ran it. */
  provider?: 'all' | HistoryHarness | 'local';
  source?: 'all' | HistorySource;
  /** A word of the model or of the workspace, whatever the case. */
  search?: string;
  /**
   * An account of `providers.json`, or `local` for the local servers: Carrier's epic runs and chat turns that ran on it. The external scans
   * are not filtered here; the caller narrows them by passing only that account's roots.
   */
  account?: string;
}

/** The folders the external scans walk: Claude's `projects`, Codex's `sessions` and Antigravity's `conversations`, one per account. */
export interface HistoryRoots {
  claude: string[];
  codex: string[];
  agy: string[];
}

export interface HistoryPorts {
  clock: Clock;
  files: {
    /** The files under root whose name ends with suffix; none when root does not exist. */
    list(root: string, suffix: string): Promise<string[]>;
    stat(path: string): Promise<{ size: number; mtimeMs: number }>;
    /** The bytes of the file from the offset to its end. */
    read(path: string, from: number): Promise<Buffer>;
  };
  /** A SQLite file opened read-only: undefined when there is no such file, a throw when it cannot be read. */
  openReadonly(file: string): (RowSource & { close(): void }) | undefined;
}

export interface UsageRow {
  tokens: Tokens;
  costUsd: number;
  turns: number;
}

export interface UsageHistory {
  /** Epoch milliseconds of the start of the first day. */
  since: number;
  /** `providers` splits a day by who ran it (`local` for local compute and for a model priced `$0.00`), for a chart stacked by provider. */
  days: (UsageRow & { date: string; providers: Partial<Record<HistoryHarness | 'local', UsageRow>> })[];
  totals: UsageRow;
  byModel: (UsageRow & { model: string; provider: HistoryHarness | 'local'; isLocal: boolean; costStatus: 'priced' | 'unpriced' | 'local'; overridden: boolean })[];
  byWorkspace: (UsageRow & { workspace: string; source: HistorySource })[];
}

interface Turn {
  /** `harness:nativeId` of the Carrier session behind it, to tell whether an epic ran it too. */
  key?: string;
  at: number;
  source: HistorySource;
  harness: HistoryHarness;
  model: string;
  workspace: string;
  /** The account of `providers.json` it ran on, when Carrier knows it. */
  account?: string;
  isLocal: boolean;
  tokens: Tokens;
  reportedCostUsd: number | null;
}

interface External {
  harness: HistoryHarness;
  at: number;
  sessionId: string;
  model: string;
  workspace: string;
  tokens: Tokens;
}

const GUARD_BYTES = 64;
const MAX_LINE = 32 * 1024 * 1024;
const channels = ['input', 'cachedInput', 'cacheWrite', 'output', 'reasoning'] as const;

const count = (value: unknown) => (typeof value === 'number' && Number.isFinite(value) && value > 0 ? value : 0);
const text = (value: unknown) => (typeof value === 'string' ? value : undefined);
const empty = (): Tokens => ({ input: 0, cachedInput: 0, cacheWrite: 0, output: 0, reasoning: 0 });
const spent = (t: Tokens) => t.input + t.cachedInput + t.cacheWrite + t.output;
const object = (value: unknown): Record<string, unknown> => (typeof value === 'object' && value !== null ? (value as Record<string, unknown>) : {});

function mergeMax(into: Tokens, from: Tokens) {
  for (const channel of channels) into[channel] = Math.max(into[channel], from[channel]);
}

interface Cached<T> {
  size: number;
  mtimeMs: number;
  /** Where the next unread line starts. */
  offset: number;
  /** The bytes before the offset: if they changed, the file was rewritten and not appended to. */
  guard: string;
  state: T;
}

/** Bump it when `claudeLine`, `codexLine` or `External` change: a row kept by another version is read again from the start. */
export const SCAN_VERSION = 2;

/** What one kind of log keeps between calls: in memory, and in `usage_scan_files` for the next host. */
interface Store<T> {
  kind: (typeof usageScanKinds)[number];
  cache: Map<string, Cached<T>>;
  /** What was read and is not in the index yet: a write that failed is tried again by the next look. */
  unsaved: Map<string, Cached<T>>;
  /** The state as plain JSON, and back; `unpack` throws on a shape it does not know. */
  pack: (state: T) => unknown;
  unpack: (value: unknown) => T;
}

/**
 * Reads the new complete lines of a JSONL file into its state; a file that was not just appended to is read again from its start.
 * `previous` is asked for once the file is known to be in range. A file not written since `since` is not read and gives undefined, and it is
 * not forgotten: a longer window reads it. `read` says whether the entry is new (it has to be kept) or is `previous` itself.
 */
async function scanLines<T>(ports: HistoryPorts, path: string, previous: () => Cached<T> | undefined, since: number, fresh: () => T, onLine: (state: T, line: string) => void): Promise<{ entry: Cached<T>; read: boolean } | undefined> {
  const stat = await ports.files.stat(path);
  // ponytail: a record's time is taken to be at or before its file's last write, so a file not written since the window began holds nothing in it; a log whose mtime was set back by hand is missed, drop this check if a CLI ever does that.
  // A message copied into a newer file with a fresh timestamp counts from that copy: which copy `merged` keeps already depended on the listing order.
  if (stat.mtimeMs < since) return undefined;
  const prev = previous();
  if (prev !== undefined && prev.size === stat.size && prev.mtimeMs === stat.mtimeMs) return { entry: prev, read: false };
  let state = fresh();
  let base = 0;
  let resumeAt = 0;
  let buffer: Buffer | undefined;
  if (prev !== undefined && stat.size > prev.size) {
    const head = Math.max(0, prev.offset - GUARD_BYTES);
    const tail = await ports.files.read(path, head);
    if (tail.subarray(0, prev.offset - head).toString('base64') === prev.guard) {
      ({ state } = prev);
      buffer = tail;
      base = head;
      resumeAt = prev.offset;
    }
  }
  buffer ??= await ports.files.read(path, 0);
  const body = buffer.subarray(resumeAt - base);
  const end = body.lastIndexOf(10) + 1; // a last line without its newline is still being written
  for (const line of body.subarray(0, end).toString('utf8').split('\n')) {
    if (line === '' || line.length > MAX_LINE) continue;
    try {
      onLine(state, line);
    } catch {
      // a line that is not JSON, or not the shape this reads, counts for nothing
    }
  }
  const offset = resumeAt + end;
  return { entry: { size: stat.size, mtimeMs: stat.mtimeMs, offset, guard: buffer.subarray(Math.max(0, offset - base - GUARD_BYTES), offset - base).toString('base64'), state }, read: true };
}

/** The files of a folder; undefined, with the reason in the log, when it could not be listed: that says nothing about its files, so none is forgotten. */
function listed(ports: HistoryPorts, root: string, suffix: string): Promise<string[] | undefined> {
  return ports.files.list(root, suffix).catch((error: unknown) => {
    log.warn('a usage folder could not be listed', { name: error instanceof Error ? error.name : typeof error });
    return undefined;
  });
}

const errorName = (error: unknown) => (error instanceof Error ? error.name : typeof error);

/**
 * The cached files that are gone from the folders that were listed; those of folders that were not asked about (another account's) stay.
 * The rows and states of a folder no longer asked about at all (an account removed from providers.json) stay too.
 */
function goneFrom(paths: Iterable<string>, roots: string[], listedPaths: Set<string>) {
  const folders = roots.map((root) => root + sep);
  return [...paths].filter((path) => listedPaths.has(path) === false && folders.some((folder) => path.startsWith(folder)));
}

function forgetGone<V>(cache: Map<string, V>, roots: string[], listedPaths: Set<string>) {
  const gone = goneFrom(cache.keys(), roots, listedPaths);
  for (const path of gone) cache.delete(path);
  return gone;
}

/** A record as `External` says, down to its token counts: what a row of the index has to hold for its file to be trusted. */
function isExternal(value: unknown): boolean {
  const record = object(value);
  const tokens = object(record.tokens);
  const finite = (n: unknown) => typeof n === 'number' && Number.isFinite(n);
  return finite(record.at) && ['sessionId', 'model', 'workspace'].every((key) => typeof record[key] === 'string') && channels.every((channel) => finite(tokens[channel]));
}

/** What the last host kept of this file, or undefined when nothing, another parser's, or something that cannot be read (said in the log). */
function storedScan<T>(db: SessionsDb, store: Store<T>, path: string): Cached<T> | undefined {
  try {
    const row = db.select().from(usageScanFiles).where(eq(usageScanFiles.path, path)).get();
    if (row === undefined || row.kind !== store.kind || row.version !== SCAN_VERSION) return undefined;
    return { size: row.size, mtimeMs: row.mtimeMs, offset: row.offset, guard: row.guard, state: store.unpack(row.state) };
  } catch (error) {
    log.warn('a kept usage scan could not be read', { name: errorName(error) });
    return undefined;
  }
}

/**
 * The index is a cache: a write that fails is said in the log and the call goes on, and what did not get written (`store.unsaved`) is tried again by the next
 * look. Written in groups, yielding between them, so a first scan of many logs does not hold the host's event loop for the whole write; each group is a
 * transaction, and an index with some groups missing is incomplete, never wrong, since each row carries its own size, offset and guard.
 */
async function keepScans<T>(db: SessionsDb, store: Store<T>, gone: string[]) {
  for (const path of gone) store.unsaved.delete(path);
  const pending = [...store.unsaved];
  for (let at = 0; at < pending.length; at += SCANS_PER_WRITE) {
    const group = pending.slice(at, at + SCANS_PER_WRITE);
    try {
      if (at > 0) await new Promise<void>((resolve) => setImmediate(resolve));
      db.transaction((tx) => {
        for (const [path, entry] of group) {
          const row = { path, kind: store.kind, version: SCAN_VERSION, size: entry.size, mtimeMs: entry.mtimeMs, offset: entry.offset, guard: entry.guard, state: store.pack(entry.state) };
          tx.insert(usageScanFiles).values(row).onConflictDoUpdate({ target: usageScanFiles.path, set: row }).run();
        }
      });
      for (const [path, entry] of group) if (store.unsaved.get(path) === entry) store.unsaved.delete(path);
    } catch (error) {
      log.warn('the usage scan index could not be written', { name: errorName(error) });
    }
  }
  try {
    for (let at = 0; at < gone.length; at += 500) db.delete(usageScanFiles).where(inArray(usageScanFiles.path, gone.slice(at, at + 500))).run();
  } catch (error) {
    log.warn('the usage scan index could not be cleaned', { name: errorName(error) });
  }
}

const SCANS_PER_WRITE = 100;

async function scanRoots<T>(ports: HistoryPorts, db: SessionsDb, store: Store<T>, roots: string[], suffix: string, since: number, fresh: () => T, onLine: (state: T, line: string, path: string) => void): Promise<[string, T][]> {
  const { cache } = store;
  const listings = await Promise.all(roots.map((root) => listed(ports, root, suffix)));
  const paths = new Set(listings.flat().filter((path): path is string => path !== undefined));
  const seen = roots.filter((_, at) => listings[at] !== undefined); // only a folder that was listed can say that a file is gone
  const known = new Set(cache.keys());
  try {
    for (const { path } of db.select({ path: usageScanFiles.path }).from(usageScanFiles).where(eq(usageScanFiles.kind, store.kind)).all()) known.add(path);
  } catch (error) {
    log.warn('the usage scan index could not be listed', { name: errorName(error) });
  }
  const gone = goneFrom(known, seen, paths);
  for (const path of gone) cache.delete(path);
  const states: [string, T][] = [];
  for (const path of paths) {
    try {
      const scanned = await scanLines(ports, path, () => cache.get(path) ?? storedScan(db, store, path), since, fresh, (state, line) => onLine(state, line, path));
      if (scanned === undefined) continue;
      cache.set(path, scanned.entry);
      states.push([path, scanned.entry.state]);
      if (scanned.read) store.unsaved.set(path, scanned.entry);
    } catch (error) {
      log.warn('a usage file could not be read', { name: errorName(error) });
    }
  }
  await keepScans(db, store, gone);
  return states;
}

function claudeLine(state: Map<string, External>, line: string, path: string) {
  // ponytail: a superset of the types read below, so a branch for a new type must add its literal here or its lines are lost; changing what a line adds to the state bumps SCAN_VERSION.
  if (line.includes('"assistant"') === false) return;
  const event = object(JSON.parse(line));
  const message = object(event.message);
  const usage = object(message.usage);
  const id = text(message.id);
  const model = text(message.model);
  const at = Date.parse(text(event.timestamp) ?? '');
  if (event.type !== 'assistant' || id === undefined || model === undefined || model === '<synthetic>' || Number.isNaN(at)) return;
  const tokens: Tokens = { input: count(usage.input_tokens), cachedInput: count(usage.cache_read_input_tokens), cacheWrite: count(usage.cache_creation_input_tokens), output: count(usage.output_tokens), reasoning: 0 };
  const key = `${id}:${text(event.requestId) ?? ''}`;
  const seen = state.get(key);
  // A streamed message is written again as it grows: the last write has the real counts, so each channel keeps its largest.
  if (seen === undefined) state.set(key, { harness: 'claude', at, sessionId: text(event.sessionId) ?? basename(path, '.jsonl'), model, workspace: text(event.cwd) ?? '', tokens });
  else mergeMax(seen.tokens, tokens);
}

interface CodexState {
  sessionId: string;
  model: string;
  workspace: string;
  lastTotal?: string;
  /** Set while the lines being read are a source's turn that a fork copied. */
  copied?: boolean;
  records: External[];
}

const CODEX_TYPES = ['"token_count"', '"session_meta"', '"turn_context"', '"task_started"'];

const isUuid7 = (id: string) => /^[0-9a-f]{8}-[0-9a-f]{4}-7/.test(id);

function codexLine(state: CodexState, line: string) {
  // ponytail: a superset of the types read below, so a branch for a new type must add its literal here or its lines are lost; changing what a line adds to the state bumps SCAN_VERSION.
  if (CODEX_TYPES.some((type) => line.includes(type)) === false) return;
  const event = object(JSON.parse(line));
  const payload = object(event.payload);
  if (event.type === 'session_meta') {
    // a fork's rollout may copy its source's after its own: the file is the first one's
    if (state.sessionId !== '' && payload.id !== state.sessionId) return;
    state.sessionId = text(payload.id) ?? state.sessionId;
    state.workspace = text(payload.cwd) ?? state.workspace;
  } else if (event.type === 'turn_context') {
    state.model = text(payload.model) ?? state.model;
    state.workspace = text(payload.cwd) ?? state.workspace;
  } else if (event.type === 'event_msg' && payload.type === 'task_started') {
    // A fork of a thread in Codex's `legacy` history mode starts its rollout with the source's turns, `token_count` lines included, under new timestamps.
    // Thread and turn ids are UUIDv7, which sort by when they were made: a turn older than the file's thread is one of those copies.
    const turn = text(payload.turn_id) ?? '';
    state.copied = isUuid7(turn) && isUuid7(state.sessionId) && turn < state.sessionId;
  } else if (event.type === 'event_msg' && payload.type === 'token_count') {
    const info = object(payload.info);
    const total = JSON.stringify(info.total_token_usage);
    const last = object(info.last_token_usage);
    const at = Date.parse(text(event.timestamp) ?? '');
    // Codex writes the same snapshot again and again: only a changed running total is a new step.
    if (total === state.lastTotal || Number.isNaN(at)) return;
    state.lastTotal = total;
    if (state.copied) return;
    const cached = count(last.cached_input_tokens);
    const tokens: Tokens = { input: Math.max(0, count(last.input_tokens) - cached), cachedInput: cached, cacheWrite: 0, output: count(last.output_tokens), reasoning: count(last.reasoning_output_tokens) };
    if (spent(tokens) > 0) state.records.push({ harness: 'codex', at, sessionId: state.sessionId, model: state.model, workspace: state.workspace, tokens });
  }
}

/** A database and its write-ahead log. An empty log is left out: opening a database to read it creates or touches one. */
async function agyStats(ports: HistoryPorts, path: string) {
  const [db, wal] = await Promise.all([path, `${path}-wal`].map((p) => ports.files.stat(p).catch(() => undefined)));
  return [db, wal?.size ? wal : undefined] as const;
}

const dayKey = (ms: number) => {
  const d = new Date(ms);
  return `${d.getFullYear()}-${String(d.getMonth() + 1).padStart(2, '0')}-${String(d.getDate()).padStart(2, '0')}`;
};

const HOURS_SHOWN = 24;

/** The hour of `ms`, as the key of a bar of the last 24 hours: `2026-11-13T09`. */
const hourKey = (ms: number) => `${dayKey(ms)}T${String(new Date(ms).getHours()).padStart(2, '0')}`;

/** What a chat turn used, in the channels of the harness that wrote it. Claude's input excludes the cached tokens, Codex's includes them. */
function chatTokens(harness: 'claude' | 'codex' | 'agy', usage: Record<string, number>): Tokens {
  // agy's `inputTokens` leaves out what it read from the cache, and its `outputTokens` already holds the reasoning
  if (harness === 'agy') return { input: count(usage.inputTokens), cachedInput: count(usage.cacheReadInputTokens), cacheWrite: count(usage.cacheCreationInputTokens), output: count(usage.outputTokens), reasoning: 0 };
  if (harness === 'claude') return { input: count(usage.input_tokens), cachedInput: count(usage.cache_read_input_tokens), cacheWrite: count(usage.cache_creation_input_tokens), output: count(usage.output_tokens), reasoning: 0 };
  const cached = count(usage.cachedInputTokens);
  return { input: Math.max(0, count(usage.inputTokens) - cached), cachedInput: cached, cacheWrite: 0, output: count(usage.outputTokens), reasoning: count(usage.reasoningOutputTokens) };
}

const modelTokens = (u: ModelUsage): Tokens => ({ input: count(u.inputTokens), cachedInput: count(u.cachedInputTokens), cacheWrite: count(u.cacheWriteTokens), output: count(u.outputTokens), reasoning: count(u.reasoningTokens) });

/**
 * The history of what was used: Carrier's epics (read-only from the engine's database, which may not exist yet), Carrier's chats and
 * the sessions the agent CLIs wrote on their own. A session in more than one source counts once, in the first of epic, chat,
 * external. The external scans are kept between calls and read only what was added.
 */
export function createHistory(ports: HistoryPorts, deps: { db: SessionsDb; engineDbFile: string }) {
  const claudeStore: Store<Map<string, External>> = {
    kind: 'claude',
    cache: new Map(),
    unsaved: new Map(),
    pack: (state) => [...state],
    unpack(value) {
      if (Array.isArray(value) === false || (value as unknown[]).every((entry) => Array.isArray(entry) && entry.length === 2 && typeof entry[0] === 'string' && isExternal(entry[1])) === false) throw new TypeError('not a list of records');
      return new Map(value as [string, External][]);
    },
  };
  const codexStore: Store<CodexState> = {
    kind: 'codex',
    cache: new Map(),
    unsaved: new Map(),
    pack: (state) => state,
    unpack(value) {
      const state = object(value);
      if (['sessionId', 'model', 'workspace'].some((key) => typeof state[key] !== 'string') || Array.isArray(state.records) === false || state.records.every(isExternal) === false) throw new TypeError('not a Codex state');
      return state as unknown as CodexState;
    },
  };
  const agyCache = new Map<string, { fingerprint: string; records: AgyRecord[] }>();
  const overrides = createPriceOverrides(deps.db, () => ports.clock.now());

  function epicTurns(): { turns: Turn[]; keys: Set<string> } {
    const result = { turns: [] as Turn[], keys: new Set<string>() };
    let db: ReturnType<HistoryPorts['openReadonly']>;
    try {
      db = ports.openReadonly(deps.engineDbFile);
    } catch (error) {
      log.warn('the engine database could not be opened', { name: error instanceof Error ? error.name : typeof error });
      return result;
    }
    if (db === undefined) return result;
    try {
      // `option` is the account of providers.json the run was started on (config/resolve.ts); null on a run from before it was recorded.
      for (const row of db.rows('select x.sessionId, x.harness, x.model, x.provider, x.option, x.usage, x.startedAt, x.finishedAt, e.repo from executions x join epics e on e.id = x.epicId')) {
        const harness = row.harness;
        if (harness !== 'claude' && harness !== 'codex' && harness !== 'agy') continue;
        if (typeof row.usage !== 'string') continue; // a run with no usage leaves its session to the other sources
        const sessionId = text(row.sessionId);
        if (sessionId !== undefined) result.keys.add(`${harness}:${sessionId}`);
        const usage = JSON.parse(row.usage) as ExecutionUsage;
        const parts: [string, ModelUsage][] = Object.entries(usage.byModel ?? { [text(row.model) ?? 'unknown']: usage });
        for (const [model, part] of parts) {
          const tokens = modelTokens(part);
          const cost = part.costUsd;
          if (spent(tokens) > 0) result.turns.push({ at: Number(row.finishedAt ?? row.startedAt), source: 'epic', harness, model, workspace: text(row.repo) ?? '', account: text(row.option), isLocal: row.provider === 'lmstudio' || row.provider === 'ollama', tokens, reportedCostUsd: typeof cost === 'number' ? cost : null });
        }
      }
    } catch (error) {
      log.warn('the engine database could not be read', { name: error instanceof Error ? error.name : typeof error });
    } finally {
      db.close();
    }
    return result;
  }

  function chatSide(since: number, accounts: Providers, agents: ChatAgent[]): { turns: Turn[]; keys: Set<string> } {
    const accountOf = new Map(agents.map((a) => [a.name, a.account]));
    // The pairs come from the turns, not from the session's current native id: a session that changed agent has more than one.
    const keys = new Set(deps.db.select({ nativeId: chatTurns.nativeId, harness: chatTurns.harness }).from(chatTurns).where(isNotNull(chatTurns.nativeId)).all().map((t) => `${t.harness}:${t.nativeId}`));
    const rows = deps.db
      .select({ nativeId: chatTurns.nativeId, harness: chatTurns.harness, agent: chatTurns.agent, folder: sessions.folder, at: chatTurns.startedAt, model: chatTurns.model, usage: chatTurns.usage })
      .from(chatTurns)
      .innerJoin(sessions, eq(chatTurns.sessionId, sessions.id))
      .where(gte(chatTurns.startedAt, since))
      .all();
    // ponytail: a Claude result's total_cost_usd may run across the whole session, so a chat turn is priced from the table and not from it.
    // A session stores its agent's name; the agent names its account, and the account says whether it runs on a local server.
    const turns = rows.flatMap((r): Turn[] => {
      const account = r.agent === null ? undefined : accountOf.get(r.agent);
      const harness = r.harness!; // the migration fills it for the turns that predate it
      if (isChatHarness(harness)) return []; // Copilot says no count of a turn, and neither has a table of prices here
      const local = localModel(r.model ?? undefined); // chosen in the session (ADR 0123), so the account it ran under spent nothing
      return [{ key: r.nativeId === null ? undefined : `${harness}:${r.nativeId}`, at: r.at, source: 'chat', harness, model: local?.model ?? r.model ?? 'unknown', workspace: r.folder, ...(account !== undefined && local === undefined && { account }), isLocal: local !== undefined || account !== undefined && accounts[account]?.provider !== undefined, tokens: chatTokens(harness, r.usage ?? {}), reportedCostUsd: null }];
    });
    return { turns: turns.filter((t) => spent(t.tokens) > 0), keys };
  }

  /** `agents` are the chat's agents, to tell the account a chat session ran on. */
  async function compute(filter: HistoryFilter, { accounts, agents, roots }: { accounts: Providers; agents: ChatAgent[]; roots: HistoryRoots }): Promise<UsageHistory> {
    const now = ports.clock.now();
    const first = new Date(now);
    if (filter.days === 1) {
      // the last 24 hours: from the start of the hour 23 hours ago to the hour that is running now
      first.setMinutes(0, 0, 0);
      first.setHours(first.getHours() - (HOURS_SHOWN - 1));
    } else {
      first.setHours(0, 0, 0, 0);
      first.setDate(first.getDate() - (filter.days - 1));
    }
    const since = first.getTime();

    const epic = epicTurns();
    const chat = chatSide(since, accounts, agents);
    // ponytail: a run or session whose account is not known (an epic run from before `option`, an agent gone from sessions.json) is left out of an account's view.
    const onAccount = (t: Turn) => filter.account === undefined || t.account === filter.account || (filter.account === 'local' && t.isLocal);
    const turns: Turn[] = [...epic.turns, ...chat.turns.filter((t) => t.key === undefined || epic.keys.has(t.key) === false)].filter(onAccount);
    const taken = new Set([...epic.keys, ...chat.keys]);

    const merged = new Map<string, External & { copiedIn: string[] }>();
    for (const [, records] of await scanRoots(ports, deps.db, claudeStore, roots.claude, '.jsonl', since, () => new Map<string, External>(), claudeLine)) {
      for (const [key, record] of records) {
        const seen = merged.get(key);
        if (seen === undefined) merged.set(key, { ...record, tokens: { ...record.tokens }, copiedIn: [] });
        else {
          mergeMax(seen.tokens, record.tokens); // a forked or resumed file writes the same message again, a fork under its own session id
          seen.copiedIn.push(record.sessionId);
        }
      }
    }
    const codex = await scanRoots(ports, deps.db, codexStore, roots.codex, '.jsonl', since, (): CodexState => ({ sessionId: '', model: 'unknown', workspace: '', records: [] }), codexLine);
    const external: (External & { copiedIn?: string[] })[] = [...merged.values(), ...codex.flatMap(([path, state]) => state.records.map((r) => ({ ...r, sessionId: r.sessionId || basename(path, '.jsonl') }))), ...(await scanAgy(roots.agy, since))];
    for (const r of external) {
      // a message one of whose files is a session another source counts is counted there, whichever file was listed first
      if ([r.sessionId, ...(r.copiedIn ?? [])].every((id) => taken.has(`${r.harness}:${id}`) === false)) turns.push({ at: r.at, source: 'external', harness: r.harness, model: r.model, workspace: r.workspace, isLocal: false, tokens: r.tokens, reportedCostUsd: null });
    }

    return rollup(turns, filter, since, overrides.list());
  }

  // One look at a time: a second one that resumed a file from the same cached state would count the lines the first one is reading again, and the
  // app asks for a week and a month in the same refresh. The second one finds the first one's work in the cache.
  let queue: Promise<unknown> = Promise.resolve();
  return function history(filter: HistoryFilter, context: { accounts: Providers; agents: ChatAgent[]; roots: HistoryRoots }): Promise<UsageHistory> {
    const result = queue.then(() => compute(filter, context));
    queue = result.catch(() => {});
    return result;
  };

  async function scanAgy(dirs: string[], since: number): Promise<External[]> {
    const listings = await Promise.all(dirs.map((dir) => listed(ports, dir, '.db')));
    const paths = new Set(listings.flat().filter((path): path is string => path !== undefined));
    forgetGone(agyCache, dirs.filter((_, at) => listings[at] !== undefined), paths);
    const found: External[] = [];
    for (const path of paths) {
      try {
        const stats = await agyStats(ports, path);
        // as in `scanLines`: nothing written since the window began holds nothing in it
        if (Math.max(...stats.map((s) => s?.mtimeMs ?? 0)) < since) continue;
        const fingerprint = stats.map((s) => (s === undefined ? '-' : `${s.size}:${s.mtimeMs}`)).join('/');
        let cached = agyCache.get(path);
        if (cached?.fingerprint !== fingerprint) {
          const db = ports.openReadonly(path);
          if (db === undefined) continue;
          try {
            cached = { fingerprint, records: readAgyRecords(db, stats[0]!.mtimeMs) };
          } finally {
            db.close();
          }
          agyCache.set(path, cached);
        }
        found.push(...cached.records.map((r) => ({ ...r, harness: 'agy' as const, sessionId: basename(path, '.db'), workspace: '' })));
      } catch (error) {
        agyCache.delete(path);
        log.warn('an Antigravity database could not be read', { name: error instanceof Error ? error.name : typeof error });
      }
    }
    return found;
  }
}

function rollup(turns: Turn[], filter: HistoryFilter, since: number, overrides: ReadonlyMap<string, PriceOverride>): UsageHistory {
  const row = (): UsageRow => ({ tokens: empty(), costUsd: 0, turns: 0 });
  const add = (into: UsageRow, tokens: Tokens, costUsd: number) => {
    for (const channel of channels) into.tokens[channel] += tokens[channel];
    into.costUsd += costUsd;
    into.turns++;
  };
  // a bar a day, or a bar an hour for the last 24 hours (`date` is then `YYYY-MM-DDTHH`, in the local time of the host)
  const hourly = filter.days === 1;
  const keyOf = hourly ? hourKey : dayKey;
  const days = new Map<string, UsageHistory['days'][number]>();
  const cursor = new Date(since);
  const bars = hourly ? HOURS_SHOWN : filter.days;
  for (let i = 0; i < bars; i++) {
    days.set(keyOf(cursor.getTime()), { date: keyOf(cursor.getTime()), ...row(), providers: {} });
    if (hourly) cursor.setHours(cursor.getHours() + 1);
    else cursor.setDate(cursor.getDate() + 1);
  }
  const totals = row();
  const models = new Map<string, UsageHistory['byModel'][number] & { unpriced: boolean }>();
  const workspaces = new Map<string, UsageHistory['byWorkspace'][number]>();
  const search = filter.search?.trim().toLowerCase() ?? '';

  for (const turn of turns) {
    const day = days.get(keyOf(turn.at));
    if (day === undefined) continue;
    const priced = turn.isLocal ? ({ costUsd: 0, status: 'local' } as const) : priceOf(turn.model, turn.tokens, overrides, turn.reportedCostUsd);
    const provider = priced.status === 'local' ? 'local' : turn.harness;
    if (filter.source !== undefined && filter.source !== 'all' && filter.source !== turn.source) continue;
    if (filter.provider !== undefined && filter.provider !== 'all' && filter.provider !== provider) continue;
    if (search !== '' && `${turn.model}\n${turn.workspace}`.toLowerCase().includes(search) === false) continue;
    add(day, turn.tokens, priced.costUsd);
    add((day.providers[provider] ??= row()), turn.tokens, priced.costUsd);
    add(totals, turn.tokens, priced.costUsd);
    const modelKey = `${turn.model}\0${provider}`;
    let model = models.get(modelKey);
    if (model === undefined) models.set(modelKey, (model = { ...row(), model: turn.model, provider, isLocal: provider === 'local', costStatus: 'local', overridden: false, unpriced: false }));
    add(model, turn.tokens, priced.costUsd);
    model.unpriced ||= priced.status === 'unpriced';
    model.overridden ||= overrides.has(normalizeModel(turn.model));
    model.costStatus = model.unpriced ? 'unpriced' : provider === 'local' ? 'local' : 'priced';
    const workspaceKey = `${turn.workspace}\0${turn.source}`;
    let workspace = workspaces.get(workspaceKey);
    if (workspace === undefined) workspaces.set(workspaceKey, (workspace = { ...row(), workspace: turn.workspace, source: turn.source }));
    add(workspace, turn.tokens, priced.costUsd);
  }

  const heaviest = <R extends UsageRow>(a: R, b: R) => b.costUsd - a.costUsd || spent(b.tokens) - spent(a.tokens);
  return {
    since,
    days: [...days.values()],
    totals,
    byModel: [...models.values()].map(({ unpriced: _, ...m }) => m).sort(heaviest),
    byWorkspace: [...workspaces.values()].sort(heaviest),
  };
}
