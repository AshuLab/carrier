import { type AnySQLiteColumn, index, integer, primaryKey, real, sqliteTable, text, uniqueIndex } from 'drizzle-orm/sqlite-core';
import { accountHarnessNames } from '../harnesses/names.ts';
import type { ForkPlan, Plan } from './plan.ts';
import type { ChatEvent } from './runner.ts';
import type { StartState } from './snapshot.ts';

export const sessionStates = ['working', 'waiting_approval', 'idle', 'preparing'] as const;

export type DraftAttachment = {
  id: string;
  name: string;
  path: string;
  size: number;
};

export type DraftReference = {
  kind: 'session' | 'agent' | 'host';
  sessionId?: string;
  agent?: string;
  serverId?: string;
  name?: string;
  label: string;
};

/** Unsent text, files and references kept on an existing session (ADR 0110). */
export type SessionDraftData = {
  text: string;
  files?: DraftAttachment[];
  references?: DraftReference[];
  updatedAt: number; // ms since epoch
};

/** The workspace, branch and agent settings of an unsent New session draft (ADR 0110). */
export type NewSessionDraftPlan = {
  workspaceKind: 'folder' | 'repo' | 'newProject' | 'scratch' | 'none';
  folder?: string;
  repo?: string;
  newProject?: string;
  worktree?: boolean;
  worktreeName?: string;
  branch?: string;
  startFrom?: 'local' | 'remote';
  agent?: string;
  options?: Record<string, string>;
};

/** `first_line`: the first line of the first message; `provider`: the title the agent's own provider gave; `generated`: the text generator's; `renamed`: the person's. */
export const titleSources = ['first_line', 'provider', 'generated', 'renamed'] as const;

/** A wake a creator or parent is still owed; `at` orders the ones that wait. */
export type OwedWake = { at: number; text: string; event: Extract<ChatEvent, { kind: 'wake' }> };

/** A user session: one conversation with a provider's agent in a folder. */
export const sessions = sqliteTable(
  'sessions',
  {
    id: text().primaryKey(),
    agent: text().notNull(), // the configured agent's name
    harness: text({ enum: accountHarnessNames }).notNull(),
    folder: text().notNull(), // where the agent runs: the base folder, or the worktree when there is one
    workspaceKind: text({ enum: ['folder', 'worktree'] }).notNull().default('folder'),
    scratch: integer({ mode: 'boolean' }).notNull().default(false), // a scratch session (ADR 0105): its folder is its own, made at the first message, and never a project; its workspace is still a plain folder
    call: integer({ mode: 'boolean' }).notNull().default(false), // the session of a voice call: its agent is told that what it writes is read aloud
    callSeconds: integer(), // how long that call lasted, null while its app has not said (ADR 0115)
    worktreeBranch: text(), // the four below are set for a worktree session only
    worktreeFrom: text(), // the branch it was cut from, as `workspace` listed it
    worktreeBase: text(), // the folder it was made from
    worktreePath: text(),
    title: text(),
    titleSource: text({ enum: titleSources }), // where the title came from; null for a row from before it was kept, which `titleSourceOf` reads by a rule
    options: text({ mode: 'json' }).$type<Record<string, string>>(),
    plan: text({ mode: 'json' }).$type<Plan | ForkPlan>(), // what the host is preparing, or failed to: a plan until the agent answers its first message, a fork's until its agent is open
    nativeId: text(), // the provider's id for the conversation, to resume it
    state: text({ enum: sessionStates }).notNull().default('idle'),
    pid: integer(), // of the live agent process, null when closed
    pgid: integer(),
    command: text(), // what that process was started with, so a sweep knows it is still the agent
    createdAt: integer().notNull(), // ms since epoch
    lastActiveAt: integer().notNull(),
    archived: integer({ mode: 'boolean' }).notNull().default(false),
    pinned: integer({ mode: 'boolean' }).notNull().default(false), // the person's marks on the session, one set per server (ADR 0103)
    snoozedUntil: integer(), // ms since epoch: until when the person snoozed it; null when not snoozed
    seenAt: integer(), // ms since epoch: when the person last saw it; null when never
    clearedWork: text({ mode: 'json' }).$type<string[]>(), // the finished subagents (by call) and processes (by task) the person cleared from its lists
    draft: text({ mode: 'json' }).$type<SessionDraftData>(), // unsent composer text/files/references kept on the host (ADR 0110)
    keptAt: integer(), // ms since epoch: when the clock's delete spared this archived session for unsaved work; null otherwise
    prRepo: text(), // `owner/name` of the pull request the session is linked to; the five below are null until one is found, and stay once it is
    prNumber: integer(),
    prUrl: text(),
    prState: text({ enum: ['open', 'draft', 'merged', 'closed'] }),
    prChecks: text({ enum: ['passing', 'failing', 'pending'] }),
    prCheckedAt: integer(), // ms since epoch: when GitHub last said how it is; a merged or closed one is not asked again
    parentSessionId: text().references((): AnySQLiteColumn => sessions.id), // set for a child session, started by a delegation of that session
    delegationRequestId: text(), // the `requestId` of the `provider_run_start` that made this child, so a retry returns it; never in a summary
    forkedFromSessionId: text(), // set for a fork: its source, which may be deleted since
    forkedAtEventId: integer(), // the source's `turn_end` event it was cut at
    forkPending: text({ mode: 'json' }).$type<{ nativeId: string | null; turnId: string }>(), // what to fork from at each open, until the fork has a conversation of its own
    reaches: text({ mode: 'json' }).$type<string[]>(), // the sessions this one may read and drive: the ones the person named in it and the ones it created (ADR 0089)
    createdBySessionId: text(), // set for a session another one created, which may be deleted since
    creatorRequestId: text(), // the `requestId` of the `session_create` that made it, so a retry returns it
    creatorTold: integer({ mode: 'boolean' }).notNull().default(false), // set once, when the creator (or the parent of a provider run) was told how this session's first task, or the run's one task, ended (ADR 0099, 0101)
    creatorWake: text({ mode: 'json' }).$type<OwedWake>(), // the wake this session's end owes its creator or parent, until a turn of theirs took it or a wait answered it (ADR 0099, 0101)
    isPersonAway: integer({ mode: 'boolean' }).notNull().default(false), // the last message told the agent that the person is at another device, so the next one from this machine says that they are back (ADR 0129)
    ownOptions: text({ mode: 'json' }).$type<Record<string, string>>(), // the options to go back to, while a message from another session has them lowered (ADR 0090)
    startState: text({ mode: 'json' }).$type<StartState>(), // what the folder held before the first message (ADR 0092); null with no git, or when it could not be taken
    originServerId: text(), // the three below are set for a session a session of another host created (ADR 0126): where it came from, and the `requestId` a retry repeats
    originSessionId: text(),
    originRequestId: text(),
    originEnd: text({ mode: 'json' }).$type<{ outcome: 'ok' | 'failed'; answer: string }>(), // how its first task ended, which the creator's host reads (`firstTasks`)
  },
  (table) => [uniqueIndex('sessions_delegation_request').on(table.parentSessionId, table.delegationRequestId), uniqueIndex('sessions_origin_request').on(table.originServerId, table.originSessionId, table.originRequestId)],
);

/** The sessions this server's sessions created on other hosts (ADR 0126). */
export const createdElsewhere = sqliteTable(
  'created_elsewhere',
  {
    creatorSessionId: text().notNull(),
    serverId: text().notNull(), // the host it lives on
    requestId: text().notNull(),
    sessionId: text().notNull(), // its id there
    title: text().notNull(), // as known when it was created
    creatorTold: integer({ mode: 'boolean' }).notNull().default(false), // the creator was told how its first task ended, or asked not to be
    creatorWake: text({ mode: 'json' }).$type<OwedWake>(), // as `sessions.creatorWake`, for a session that lives on the other host
    asked: integer(), // the last wait for an approval there the creator has a row of
    working: integer({ mode: 'boolean' }).notNull().default(true), // counts towards the creator's limit of sessions working at once
  },
  (table) => [primaryKey({ columns: [table.creatorSessionId, table.serverId, table.requestId] })],
);

/**
 * What was said and done in a session, already redacted and bounded (`transcript.ts`). The id is the cursor of the `events`
 * request. A `delta` is never stored. `data` holds the event's fields other than its kind.
 */
export const chatEvents = sqliteTable(
  'chat_events',
  {
    id: integer().primaryKey({ autoIncrement: true }),
    sessionId: text().notNull().references(() => sessions.id),
    at: integer().notNull(), // ms since epoch
    kind: text().notNull(),
    data: text({ mode: 'json' }).$type<Record<string, unknown>>().notNull(),
  },
  (table) => [index('chat_events_session').on(table.sessionId, table.id)],
);

/** The identity of this `sessions.db`: one row with a random id, written by the migration that made the table, so it is the same for as long as the file lives. A client that keeps events compares it. */
export const databaseIdentity = sqliteTable('database_identity', {
  id: text().primaryKey(),
});

/** One row per finished turn, so statistics can be built later without touching the transcripts. */
export const chatTurns = sqliteTable(
  'chat_turns',
  {
    id: integer().primaryKey({ autoIncrement: true }),
    sessionId: text().notNull().references(() => sessions.id),
    startedAt: integer().notNull(),
    harness: text({ enum: accountHarnessNames }), // who ran it, as the session had them when it ended, so a later switch of agent leaves them
    agent: text(),
    nativeId: text(), // the provider's conversation that ran it
    model: text(),
    outcome: text({ enum: ['ok', 'interrupted', 'error'] }).notNull(),
    durationMs: integer().notNull(),
    toolCalls: integer().notNull(),
    usage: text({ mode: 'json' }).$type<Record<string, number>>(), // as the provider gave it
    endEventId: integer(), // the `chat_events` id of its stored `turn_end`
    snapshot: text(), // the ref of its turn snapshot; null when none was taken
    noCommit: integer({ mode: 'boolean' }), // set when there was nothing to take a snapshot of: not a repository, or one with no commit
    leftOut: text({ mode: 'json' }).$type<string[]>(), // the untracked files over the size cap its snapshot does not have
    providerTurnId: text(), // the provider's own id of it, what a fork is cut at; null when it gave none
    isPersonAway: integer({ mode: 'boolean' }).notNull().default(false), // the session's own at its end, which a fork of it starts with
  },
  (table) => [index('chat_turns_session').on(table.sessionId)],
);

export const priceOverrideModes = ['zero', 'alias', 'custom'] as const;

export const usageScanKinds = ['claude', 'codex'] as const;

/** What the usage history read of a CLI's log, so a restarted host reads only what was appended (`src/usage/history.ts`). */
export const usageScanFiles = sqliteTable('usage_scan_files', {
  path: text().primaryKey(),
  kind: text({ enum: usageScanKinds }).notNull(),
  version: integer().notNull(), // the parser's: a row of another one is read again from the start
  size: integer().notNull(),
  mtimeMs: real().notNull(), // fractional, as stat gives it
  offset: integer().notNull(),
  guard: text().notNull(),
  state: text({ mode: 'json' }).$type<unknown>().notNull(),
});

/** What the person said a model costs, keyed by the normalized model id; it wins over the built-in price table. */
export const usagePriceOverrides = sqliteTable('usage_price_overrides', {
  model: text().primaryKey(),
  mode: text({ enum: priceOverrideModes }).notNull(),
  aliasModel: text(), // alias: the catalog model whose price applies
  inputUsdPerMillion: real(), // custom: a null cached or cache write rate falls back to the input rate
  cachedInputUsdPerMillion: real(),
  cacheWriteUsdPerMillion: real(),
  outputUsdPerMillion: real(),
  updatedAt: integer().notNull(), // ms since epoch
});

/** What a project takes on disk, as the host last measured it (`disk.ts`): a cache, so losing the file only means measuring again. */
export const projectSizes = sqliteTable('project_sizes', {
  folder: text().primaryKey(), // the project's folder, as the app asked for it
  bytes: integer().notNull(), // its main clone and its worktrees together
  parts: text({ mode: 'json' }).$type<Record<string, number>>().notNull(), // bytes of each folder measured, by path
  measuredAt: integer().notNull(), // ms since epoch
});

/** Unsent New session drafts kept on this host, listed in the sidebar's Drafts group and never expired by the clock (ADR 0110). */
export const newSessionDrafts = sqliteTable('new_session_drafts', {
  id: text().primaryKey(),
  text: text().notNull().default(''),
  files: text({ mode: 'json' }).$type<DraftAttachment[]>(),
  references: text({ mode: 'json' }).$type<DraftReference[]>(),
  plan: text({ mode: 'json' }).$type<NewSessionDraftPlan>().notNull(),
  updatedAt: integer().notNull(), // ms since epoch
});
