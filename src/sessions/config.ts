import { randomUUID } from 'node:crypto';
import { mkdirSync, readFileSync, renameSync, rmSync, writeFileSync } from 'node:fs';
import { dirname, isAbsolute } from 'node:path';
import { LogLevel } from '@ashulab/universal-logger';
import { z } from 'zod';
import { carrierHome, sessionsConfigPathOf, expandHome, projectsFolderOf } from '../config/places.ts';
import { ChatRefused } from './runner.ts';

const movedToAccount = (key: string) => z.never({ error: `${key} is declared by the account in providers.json now; name it with "account"` }).optional();

/** An agent a chat can start with: an account of `providers.json` (ADR 0020), which sets its harness, login and binary. An Antigravity account runs on `agy acp` (`src/sessions/agy.ts`). */
export const chatAgent = z.strictObject({
  account: z.string().min(1),
  harness: movedToAccount('harness'),
  command: movedToAccount('command'),
  model: z.string().min(1).optional(),
  /** Default options of the provider, by the provider's own option id. */
  options: z.record(z.string(), z.string()).optional(),
});
export const chatAgentName = /^[a-z][a-z0-9-]*$/;
export type ChatAgent = Omit<z.infer<typeof chatAgent>, 'harness' | 'command'> & { name: string };

/** Where a new session opens (ADR 0080, step 4): the base folder, or a new worktree when the folder offers one. */
export const newSessionWorkIn = ['baseFolder', 'newWorktree'] as const;
const newSessionField = { agent: z.string().min(1).max(200), model: z.string().min(1).max(200), effort: z.string().min(1).max(200), access: z.record(z.string().min(1).max(200), z.string().min(1).max(200)), workIn: z.enum(newSessionWorkIn) };
/** What an edit of `newSession` may hold: every field is checked and a wrong one is refused. */
const newSessionEdit = z.strictObject({ agent: newSessionField.agent.optional(), model: newSessionField.model.optional(), effort: newSessionField.effort.optional(), access: newSessionField.access.optional(), workIn: newSessionField.workIn.optional() });
/** What a read of `newSession` takes: a value that is wrong (or an object that is not one) is the built-in default, and the file is never written back for it. */
const newSessionRead = z
  .strictObject({ agent: newSessionField.agent.optional().catch(undefined), model: newSessionField.model.optional().catch(undefined), effort: newSessionField.effort.optional().catch(undefined), access: newSessionField.access.optional().catch(undefined), workIn: newSessionField.workIn.optional().catch(undefined) })
  .catch({});

/** The most characters the person's own instructions can have: they go to every session, so they stay a few rules. */
export const instructionsLimit = 2000;

/** Days of no activity before the session lifecycle acts (ADR 0019): a whole number, or `"never"` to turn that step off. */
const days = z.union([z.int().positive(), z.literal('never')]);
/** What a scratch session's two ages are when `sessions.json` says none (ADR 0105). */
export const scratchAges = { archive: 3, delete: 7 };
/** Days a voice call is kept when `sessions.json` does not say (ADR 0115). */
export const callAge = 30;

// The sessions service's own configuration level (ADR 0034): `<folder>/sessions.json`, every key optional, strict like the engine's config.
const sessionsConfigSchema = z.strictObject({
  agents: z.record(z.string().regex(chatAgentName, 'a chat agent name is lowercase letters, digits and hyphens, starting with a letter'), chatAgent).optional(),
  projectsFolder: z.string().min(1).transform(expandHome).refine(isAbsolute, 'must be an absolute path, or start with ~/').optional(),
  githubCallTimeoutSeconds: z.int().positive().optional(),
  logLevel: z.enum(LogLevel).optional(),
  /** A session left alone this long is archived by the host's clock pass. */
  archiveAfterDays: days.default(15),
  /** An archived session left alone this long is deleted by the same pass, unless its worktree holds unsaved work; it must be greater than `archiveAfterDays` when both are numbers. */
  deleteAfterDays: days.default(30),
  /** The same two steps for a scratch session (ADR 0105), which goes in days: 3 and 7, the same rule between them. */
  scratchArchiveAfterDays: days.default(scratchAges.archive),
  scratchDeleteAfterDays: days.default(scratchAges.delete),
  /** A voice call this long without activity is deleted (ADR 0115): one age, since a call is archived by the next one and not by the clock. */
  callDeleteAfterDays: days.default(callAge),
  /** Which copy of a branch a new worktree is cut from when the plan does not say (ADR 0037). */
  worktreeStart: z.enum(['remote', 'local']).default('remote'),
  /** Minutes an idle session that no request names stays open before its agent is closed; it wakes with the next message. */
  idleCloseMinutes: z.union([z.literal(10), z.literal(30), z.literal(60)], { error: 'must be 10, 30 or 60 (minutes)' }).default(10),
  /** When the clock's pass removes a session's worktree folder, keeping its branch (ADR 0035, 0042): once its PR is merged, and once the session is archived and untouched for `afterInactiveDays` (14 by default); `"never"` and false turn each off. */
  worktreeCleanup: z.strictObject({ afterPrMerged: z.boolean().default(true), afterInactiveDays: days.default(14) }).default({ afterPrMerged: true, afterInactiveDays: 14 }),
  /** What a session opens with when its client names none of it: the agent (an agent of this host), its model and reasoning, the access options and where it works. Each is the provider's own (or the base folder) when it is left out or wrong. */
  newSession: newSessionRead.optional(),
  /** What the person adds to what every chat session is told; empty is nothing. */
  instructions: z.string().max(instructionsLimit, `must be ${instructionsLimit} characters at most`).default(''),
})
  // each pair has the rule: delete after archive, when both are numbers
  .refine((c) => typeof c.archiveAfterDays !== 'number' || typeof c.deleteAfterDays !== 'number' || c.deleteAfterDays > c.archiveAfterDays, {
    path: ['deleteAfterDays'],
    when: (payload) => payload.issues.length === 0, // a value already refused is not also reported against the other
    error: 'must be greater than archiveAfterDays',
  })
  .refine((c) => typeof c.scratchArchiveAfterDays !== 'number' || typeof c.scratchDeleteAfterDays !== 'number' || c.scratchDeleteAfterDays > c.scratchArchiveAfterDays, {
    path: ['scratchDeleteAfterDays'],
    when: (payload) => payload.issues.length === 0,
    error: 'must be greater than scratchArchiveAfterDays',
  });

/** The sessions service's settings once the defaults are in. */
/** `agents` is undefined when `sessions.json` lists none: the agents are then the accounts of `providers.json` (see `chatAgentsOf`). */
export type SessionsSettings = { agents: ChatAgent[] | undefined; projectsFolder: string; githubCallTimeoutSeconds: number; logLevel: LogLevel; archiveAfterDays: number | 'never'; deleteAfterDays: number | 'never'; scratchArchiveAfterDays: number | 'never'; scratchDeleteAfterDays: number | 'never'; callDeleteAfterDays: number | 'never'; worktreeStart: 'remote' | 'local'; idleCloseMinutes: 10 | 30 | 60; worktreeCleanup: WorktreeCleanup; newSession: NewSessionDefaults; instructions: string };
/** What a new session opens with; an empty `agent`, `model` or `effort` is the provider's own, and `access` has the options of the access the person set. */
export type NewSessionDefaults = { agent: string; model: string; effort: string; access: Record<string, string>; workIn: (typeof newSessionWorkIn)[number] };
export type WorktreeCleanup = { afterPrMerged: boolean; afterInactiveDays: number | 'never' };
export type SessionsConfigError = { path: string; message: string };
export type SessionsConfigResult = { ok: true; settings: SessionsSettings } | { ok: false; errors: SessionsConfigError[] };

/** The sessions service's settings from the parsed contents of `sessions.json` (`{}` when there is no file), with the defaults for what it leaves out. */
export function loadSessionsConfig(user: unknown, folder = carrierHome()): SessionsConfigResult {
  const parsed = sessionsConfigSchema.safeParse(user);
  if (parsed.success === false) return { ok: false, errors: parsed.error.issues.map((issue) => ({ path: issue.path.join('.') || '(root)', message: issue.message })) };
  const { agents, projectsFolder = projectsFolderOf(folder), githubCallTimeoutSeconds = 30, logLevel = LogLevel.INFO, archiveAfterDays, deleteAfterDays, scratchArchiveAfterDays, scratchDeleteAfterDays, callDeleteAfterDays, worktreeStart, idleCloseMinutes, worktreeCleanup, newSession = {}, instructions } = parsed.data;
  const { agent = '', model = '', effort = '', access = {}, workIn = 'baseFolder' } = newSession;
  return { ok: true, settings: { agents: agents && Object.entries(agents).map(([name, agent]) => ({ name, ...agent })), projectsFolder, githubCallTimeoutSeconds, logLevel, archiveAfterDays, deleteAfterDays, scratchArchiveAfterDays, scratchDeleteAfterDays, callDeleteAfterDays, worktreeStart, idleCloseMinutes, worktreeCleanup, newSession: { agent, model, effort, access, workIn }, instructions } };
}

/** `sessions.json` read and validated; a file that is not there is the defaults, one that cannot be read or does not match is an error naming the key. */
export function readSessionsConfig(folder = carrierHome()): SessionsConfigResult {
  let user: unknown = {};
  try {
    user = JSON.parse(readFileSync(sessionsConfigPathOf(folder), 'utf8'));
  } catch (error) {
    if ((error as NodeJS.ErrnoException).code !== 'ENOENT') return { ok: false, errors: [{ path: '(file)', message: error instanceof SyntaxError ? `is not valid JSON: ${error.message}` : 'cannot be read' }] };
  }
  return loadSessionsConfig(user, folder);
}

/** The error a person sees when `sessions.json` is wrong: the file and each key with what is wrong with it. */
export const sessionsConfigProblem = (folder: string, errors: SessionsConfigError[]) => `Invalid sessions config ${sessionsConfigPathOf(folder)}:\n${errors.map((e) => `  ${e.path}: ${e.message}`).join('\n')}`;

/**
 * The settings of `sessions.json` as the service reads them now, the defaults in (`getSessionsSettings`): what a client shows and edits, so a host on another machine says its own.
 * A file that is not valid is refused as a write refuses it, naming the key, so a client does not show defaults the host is not using.
 */
export function getSessionsSettings(folder = carrierHome()) {
  const read = readSessionsConfig(folder);
  if (read.ok === false) throw new ChatRefused('config.problem', sessionsConfigProblem(folder, read.errors), { path: read.errors[0]!.path, problem: 'invalid' });
  const { archiveAfterDays, deleteAfterDays, scratchArchiveAfterDays, scratchDeleteAfterDays, callDeleteAfterDays, worktreeStart, idleCloseMinutes, newSession, instructions } = read.settings;
  return { settings: { archiveAfterDays, deleteAfterDays, scratchArchiveAfterDays, scratchDeleteAfterDays, callDeleteAfterDays, worktreeStart, idleCloseMinutes, newSession, instructions } };
}

/**
 * Changes keys of `sessions.json` (ADR 0053): reads the raw file again now (a file that is not there is `{}`), sets each key of `changes` (null removes it, every other key stays as the person wrote it),
 * validates the whole result with the file's strict schema and writes it through a temporary file and a rename. Answers the saved part: the keys of `changes` as the file now has them.
 * The keys are the two ages of the session clock and the two of a scratch session's, a call's `callDeleteAfterDays`, `worktreeStart`, `idleCloseMinutes`, `newSession` (the whole object, replaced), `instructions` and `projectsFolder` (`setProjectsFolder` changes it through the same function).
 * A file that is not a JSON object, or a result the schema refuses (a wrong `newSession` field too, which a read would only ignore), is a `ChatRefused` (`config.problem`: the key path and the kind, the schema's issue code, as parameters) and the file is left as it was.
 */
export function editSessionsSettings(changes: Partial<Record<'archiveAfterDays' | 'deleteAfterDays' | 'scratchArchiveAfterDays' | 'scratchDeleteAfterDays' | 'callDeleteAfterDays' | 'worktreeStart' | 'idleCloseMinutes' | 'newSession' | 'instructions' | 'projectsFolder', unknown>>, folder = carrierHome()): { saved: Record<string, unknown> } {
  const file = sessionsConfigPathOf(folder);
  let current: unknown = {};
  try {
    current = JSON.parse(readFileSync(file, 'utf8'));
  } catch (error) {
    if (error instanceof SyntaxError) throw new ChatRefused('config.problem', `${file} is not valid JSON, so it was not changed`, { path: '(file)', problem: 'notJson' });
    if ((error as NodeJS.ErrnoException).code !== 'ENOENT') throw error;
  }
  if (typeof current !== 'object' || current === null || Array.isArray(current)) throw new ChatRefused('config.problem', `${file} is not a JSON object, so it was not changed`, { path: '(file)', problem: 'notAnObject' });
  const next: Record<string, unknown> = { ...current };
  for (const [key, value] of Object.entries(changes)) {
    if (value === null) delete next[key];
    else if (value !== undefined) next[key] = value;
  }
  const refuse = (path: string, { message, code }: { message: string; code: string }): never => {
    throw new ChatRefused('config.problem', `${path}: ${message}`, { path, problem: code });
  };
  const checkedNewSession = changes.newSession === null || changes.newSession === undefined ? undefined : newSessionEdit.safeParse(changes.newSession);
  if (checkedNewSession?.success === false) {
    const issue = checkedNewSession.error.issues[0]!;
    refuse(['newSession', ...issue.path].join('.'), issue);
  }
  const checked = sessionsConfigSchema.safeParse(next);
  if (checked.success === false) {
    const issue = checked.error.issues[0]!;
    refuse(issue.path.join('.') || '(root)', issue);
  }
  const temporary = `${file}.${process.pid}.${randomUUID()}.tmp`;
  mkdirSync(dirname(file), { recursive: true });
  try {
    writeFileSync(temporary, `${JSON.stringify(next, null, 2)}\n`);
    renameSync(temporary, file);
  } catch (error) {
    rmSync(temporary, { force: true });
    throw error;
  }
  return { saved: Object.fromEntries(Object.keys(changes).filter((key) => key in next).map((key) => [key, next[key]])) };
}
