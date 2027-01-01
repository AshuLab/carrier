import { accessSync, constants, existsSync, lstatSync, readdirSync, realpathSync, rmSync, statSync, unlinkSync } from 'node:fs';
import { mkdir, rm } from 'node:fs/promises';
import { basename, dirname, join, sep } from 'node:path';
import { hostname, tmpdir } from 'node:os';
import { createHash, randomUUID } from 'node:crypto';
import { and, asc, count, desc, eq, getTableColumns, gt, gte, inArray, isNotNull, isNull, lt, lte, max, min, notInArray, or, placeholder, sql } from 'drizzle-orm';
import { createScopedLogger } from '@ashulab/universal-logger';
import { carrierHome, enginePlacesOf, expandHome, sessionsPlacesOf } from '../config/places.ts';
import { updateProjectsFile, readProjectsFile, type ProjectEntry } from '../config/projects.ts';
import { type ChatAgents, chatAccount, readAccounts } from './account.ts';
import { readProvidersFile, type Providers } from '../config/providers.ts';
import { claimAttachments, releaseAttachments, removePendingAttachments, sentAttachment, sessionFolder } from './attachments.ts';
import { callAge, type ChatAgent, type NewSessionDefaults, scratchAges, type SessionsSettings, type WorktreeCleanup } from './config.ts';
import { resolveBinary } from '../harnesses/common.ts';
import type { Clock } from '../orchestration/clock.ts';
import type { SessionsDb } from './db.ts';
import { checkFolder, checkNewSessionFolder, checkProjectFolder, repositoryKey } from './folder.ts';
import { buildHandoff, wakeText } from './handoff.ts';
import { chatInstructions } from './instructions.ts';
import { realMachine, type Machine } from '../doctor/detect.ts';
import { ACCESS, currentOptions, FREE, keptAccess, withFree } from './access.ts';
import { localModel, withLocal, withLocalModels, type LocalModels } from './local-models.ts';
import { childOptions, CODEX_DELEGATION_FLOOR, createdOptions, delegationRefusal, harnessLabel, isScaleHarness, type Level, levelOf, type ScaleHarness } from './levels.ts';
import type { ChildReport, McpSessionRegistry, SessionReport } from './mcp.ts';
import type { AllowedHost } from './allowed-hosts.ts';
import { createElsewhere, type CreateElsewhere, type FirstTasks, type CreatedElsewhere } from './elsewhere.ts';
import { resolveProject } from './mcp/projects.ts';
import { refusal } from './project-edits.ts';
import { createOtherHosts, type OtherHosts } from './other-hosts.ts';
import { createProviders } from './providers.ts';
import type { Git } from './git.ts';
import { type ActionWhen, type ForkPlan, newProjectKind, type Plan, type PlanRequest, scratchKind, type Step, type StepEvent } from './plan.ts';
import { realShell, type Shell } from './shell.ts';
import { redact } from '../logging/redact.ts';
import type { CodedText, TextParams } from '../orchestration/text-params.ts';
import { ChatRefused, refusedFor, type Reason, type BackgroundTask, type ChatChoice, type ChatCommand, type ChatConversation, type ChatEvent, type ChatOption, type ChatQuestion, type ChatRunner, type OnHost } from './runner.ts';
import { clean } from '../execution/events.ts';
import type { ConnectedDevice } from '../protocol/messages.ts';
import { chatEvents, chatTurns, databaseIdentity, newSessionDrafts, sessions, type OwedWake, type DraftAttachment, type DraftReference, type NewSessionDraftPlan, type SessionDraftData } from './schema.ts';
import { hasContext, withContext, type Context } from './context.ts';
import { wordsFor, type Reference } from './references.ts';
import { sessionDiff as readDiff } from './diff.ts';
import { sessionLinks as readLinks } from './links.ts';
import { sessionSearch as readSearch } from './search.ts';
import { sessionChanges as readChanges, sessionFile as readFileContent, sessionFolder as readFolder, sessionRoot as readRoot } from './explorer.ts';
import { deleteSnapshots, inRepository, restoreSnapshot, takeSnapshot, takeStartState } from './snapshot.ts';
import { noTextGenerator, TEXT_GENERATOR_LIMIT_MS, TextGeneratorFailed, type TextGenerator } from './text-generator.ts';
import { titleSystemMessage, titleText } from './title-prompt.ts';
import { keepPage, readKeptPage } from './pages.ts';
import { boundEvent, chatCaps, previewOf, titleOf } from './transcript.ts';
import { checkName, checkWorktreeClash, samePath, suggestName } from './names.ts';
import { checkDeletableProject } from './project-delete.ts';
import { projectEdits } from './project-edits.ts';
import { createProject, projectFolder, type createProjects } from './projects.ts';
import type { PullRequests } from './pull-requests.ts';
import { createProjectRefs } from './project-refs.ts';
import { runningEpics } from './engine-epics.ts';
import { createChangeHub } from './changes.ts';
import { endedWorkEvents, withCleared } from './ended-work.ts';
import { watchFolder } from './file-watch.ts';
import { projectsRev } from './projects-rev.ts';
import { engineConfigRev } from './engine-config-rev.ts';
import { accountsOffered, contentRevision, type OffersReply, offersDigest } from './offers.ts';
import { MODELS_LIMIT_MS, ModelsRunFailed, parseAgyModels, runModels, type HarnessModelsHarness, type HarnessModelsReply } from './harness-models.ts';
import { resolveAgentBinary } from './group.ts';
import { createSessionData } from './session-data.ts';
import { githubWorkOf } from './shell-effects.ts';
import { clearWorktree, createWorktree, deleteWorktree, detachedUnpushed, folderBytes, headDetached, hiddenWork, isAncestor, isWorktreeFolder, listWorktrees, previewMain, previewWorktree, REMOVE_TIMEOUT_MS, removeWorktree, restoreWorktree } from './worktree.ts';
import { BRANCH_PREFIX, worktreesDir } from './names.ts';
import { checkout, FETCH_FRESH_MS, fetchFolder, inspectFolder, projectOfRepository, resolveOrigin } from './workspace.ts';

const log = createScopedLogger('sessions');

const real = (path: string) => (existsSync(path) ? realpathSync(path) : path);

const noPullRequests: PullRequests = { find: async () => null, heads: async () => new Map(), states: async () => new Map() };

/** An idle session that no request has named for this long is closed: its agent, with every MCP server the person has, holds most of a gigabyte. */
export const IDLE_CLOSE_MS = 10 * 60_000;
/** The children of one session that may work or wait for an approval at the same time ([ADR 0033](../../docs/adr/sessions/0033-an-agent-delegates-to-another-agent-through-child-sessions-and-every-delegation-asks-the-person.md)). */
const MAX_RUNNING_CHILDREN = 4;
/** The sessions one session created that may work, wait or be stuck in their preparation at the same time. */
const MAX_RUNNING_CREATED = 4;
// ponytail: the 100 most recent; paging when someone has more that matter
const LISTED_SESSIONS = 100;
/** How much of a done child's last message `provider_run_wait` answers. */
const CHILD_MESSAGE = 4000;
/** How many of the approvals a child waits for, and how much of each one's argument, `provider_run_wait` says. */
const CHILD_APPROVALS = 4;
const CHILD_APPROVAL_ARG = 500;
/** `text` of at most `max` characters, ending in an ellipsis when it was cut, and never in the middle of a character. */
const cut = (text: string, max: number) => {
  const characters = [...text];
  return characters.length > max ? `${characters.slice(0, max - 1).join('')}…` : text;
};
/** How long a session whose last subagent just ended waits for the turn the SDK opens by itself (it follows at once) before it is idle. */
export const FOLLOW_UP_MS = 3_000;

const DAY = 86_400_000;
/** A page of `events` is cut when its serialized events pass this many bytes (a message can hold 64,000 characters, so 200 of them are megabytes). */
const PAGE_BYTES = 1024 * 1024;
/** The kinds the service stores, which `events` can be asked for (`delta`, `turn_start`, `title` and `background` are never stored; `inherited` is a fork's copy of the history, never sent as such). */
const STORED_KINDS = ['user', 'assistant', 'reasoning', 'tool_start', 'tool_end', 'task', 'process', 'approval', 'approval_answered', 'option', 'turn_end', 'compact', 'error', 'notice', 'wake', 'handback', 'page', 'step'];
/** The lifecycle's ages (ADR 0019) and where a new worktree starts (ADR 0037), as `sessions.json` gives them. */
export type LiveSettings = Pick<SessionsSettings, 'archiveAfterDays' | 'deleteAfterDays'> & Partial<Pick<SessionsSettings, 'scratchArchiveAfterDays' | 'scratchDeleteAfterDays' | 'callDeleteAfterDays' | 'worktreeCleanup' | 'worktreeStart' | 'idleCloseMinutes' | 'newSession' | 'instructions'>>;
/** The two ages that rule a session: a scratch session's own (ADR 0105), a voice call's one for both (ADR 0115), or the common pair; settings that name none have the defaults. */
const agesOf = ({ scratch, call }: { scratch: boolean; call: boolean }, settings: LiveSettings) => {
  const { callDeleteAfterDays: kept = callAge } = settings;
  if (call) return { archive: kept, delete: kept };
  return scratch
    ? { archive: settings.scratchArchiveAfterDays ?? scratchAges.archive, delete: settings.scratchDeleteAfterDays ?? scratchAges.delete }
    : { archive: settings.archiveAfterDays, delete: settings.deleteAfterDays };
};
const idleFor = (row: { state: State; lastActiveAt: number }, live: boolean, now: number, days: number | 'never') => days !== 'never' && row.state === 'idle' && !live && now - row.lastActiveAt >= days * DAY;

type ProjectDefaults = NonNullable<ProjectEntry['defaults']>;
type Harness = (typeof sessions.$inferSelect)['harness'];
type State = (typeof sessions.$inferSelect)['state'];
export type TitleSource = NonNullable<(typeof sessions.$inferSelect)['titleSource']>;

/** Where a session works: the folder it was opened in, or a worktree made for it from that base folder. */
export type SessionWorkspace = { kind: 'folder' } | { kind: 'worktree'; branch: string; from: string; base: string; path: string };

/** Whose a worktree is: a session's (under the sessions service's worktrees folder, or with a session), an epic's or a reviewer's (under the engine's worktrees or reviews folder), else the person's own. */
export type ProjectWorktreeKind = 'session' | 'epic' | 'reviewer' | 'own';

/** One worktree of a project's page: the session that made it (or none), what is happening to it and where its work stands, see `listProjectWorktrees`. */
export type ProjectWorktree = {
  path: string;
  kind: ProjectWorktreeKind;
  branch: string | null;
  session: { id: string; title: string | null } | null;
  lastActiveAt: number;
  activity: 'sessionOpen' | 'uncommitted' | null;
  integration: 'merged' | 'inMain' | 'notPushed' | 'prOpen' | 'prClosed' | 'pushed';
  /** The session's saved pull request; null with no session or none linked. */
  pullRequest: { number: number; url: string } | null;
};
/** What the project's own folder holds that would be lost with it: uncommitted changes, commits on its branch that no other branch or remote holds, else clean. */
export type ProjectWorktrees = { main: { path: string; branch: string | null; state: 'uncommitted' | 'notPushed' | 'clean' }; worktrees: ProjectWorktree[] };
/** What `listProjectWorktrees` answers for one folder asked: its worktrees, or why that folder was refused (the code, words and parameters the single call refused with). */
export type ProjectWorktreesOf = ({ folder: string } & ProjectWorktrees) | { folder: string; error: CodedText };
/** What stops `deleteProjectFolder`: where the work is (the project's own folder or a worktree of it) and what would be lost. */
export type DeleteBlocker = { path: string; kind: 'main' | 'worktree'; reason: 'uncommitted' | 'notPushed' | 'sessionOpen' };
export type DeleteProjectFolderReply =
  | { deleted: false; blockers: DeleteBlocker[] }
  /** `removedWorktrees`: session worktrees outside the project's folder, whose folders were removed (their branches and sessions stay); `leftWorktrees`: worktrees outside it that are not this service's, left as they are. */
  | { deleted: true; path: string; removedWorktrees: string[]; leftWorktrees: { path: string; kind: ProjectWorktreeKind }[] };

/** How many projects `listProjectWorktrees` reads at once: each reads a few git processes. */
const WORKTREES_PARALLEL = 4;

/** A child session as its parent's summary lists it; `title` is its task's first line, `level` the permission level it runs at, `needsPerson` says that it waits for an approval or a question, and `lastOutcome` how its last turn ended (null before any). */
export type ChildSummary = { id: string; agent: string; harness: Harness; state: State; title: string | null; level: Level | null; needsPerson: boolean; lastOutcome: string | null };

export type SessionSummary = Omit<typeof sessions.$inferSelect, 'titleSource' | 'clearedWork' | 'call' | 'callSeconds' | 'keptAt' | 'prRepo' | 'prNumber' | 'prUrl' | 'prState' | 'prChecks' | 'prCheckedAt' | 'options' | 'pid' | 'pgid' | 'command' | 'plan' | 'workspaceKind' | 'worktreeBranch' | 'worktreeFrom' | 'worktreeBase' | 'worktreePath' | 'delegationRequestId' | 'forkedFromSessionId' | 'forkedAtEventId' | 'forkPending' | 'reaches' | 'creatorRequestId' | 'creatorTold' | 'creatorWake' | 'isPersonAway' | 'ownOptions' | 'startState' | 'originServerId' | 'originSessionId' | 'originRequestId' | 'originEnd'> & {
  /** Set for a session a session of another host created: that host and that session. */
  origin?: { serverId: string; sessionId: string };
  /** The sessions this one created on other hosts that have not finished (ADR 0126). */
  createdElsewhere?: CreatedElsewhere[];
  workspace: SessionWorkspace;
  /** Set for the session of a voice call. */
  call?: true;
  /** How long that call lasted, null while it was not said; only on a call. */
  callSeconds?: number | null;
  /** Set for a fork: the session it was cut from, with the title it has now (null once it is deleted). */
  forkedFrom?: { id: string; title: string | null };
  /** The sessions that this one started by delegating, oldest first. */
  children: ChildSummary[];
  /** `running` while the host prepares the session, `failed` when a step failed and the plan is kept, null otherwise. */
  preparation: 'running' | 'failed' | null;
};

export type PendingApproval = { approvalId: string; tool: string; arg?: string; choices: ChatChoice[]; questions?: ChatQuestion[] };

/** A session whose agent process runs: what is only true while it does. */

/** What another host asks to create here (`createSession`). */
export type FromHost = { task: string; account: string; model?: string; effort?: string; project?: string; /** The creator's GitHub repository, `owner/name`; sent only with no `project`. */ repository?: string; origin: { serverId: string; sessionId: string }; requestId: string };

/** A turn in progress: when it began, its own tool calls, whether anything ran in it (its subagents' too), the shell commands still running by call id, and the ones that ended well. */
type Turn = {
  /** Whether a message of the person opened it: only then may the agent create, write to or stop a session (ADR 0090). */
  byPerson: boolean;
  startedAt: number;
  toolCalls: number;
  acted: boolean;
  shell: Map<string, string>;
  commands: string[];
};
type Live = {
  conversation: ChatConversation;
  state: State;
  /** The text of the message being written, not stored until it ends. */
  streaming: string;
  /** Names the message being written (and the last one, when none is), so a client can tell that the one it holds ended and another began. */
  streamId: number;
  /** The approvals asked and not yet answered, as they are stored (redacted and bounded). */
  approvals: Map<string, PendingApproval>;
  /** What it asked when it last started waiting, and the event that says so. */
  asks?: { id: number; text: string };
  turn?: Turn;
  /** The subagents running, by task id: from their `started` until `completed`, `failed` or `stopped`. */
  tasks: Set<string>;
  /** True while the `message` step of a preparation waits for the agent's first answer. */
  awaitingAnswer?: boolean;
  cancelIdle?: () => void;
  /** What the agent has running in the background after its turn ended, each with when the host first saw it (ms); kept in memory, as the agent says it, and gone with the conversation. */
  background: (BackgroundTask & { startedAt: number })[];
  /** Ends the wait for the turn the SDK opens after the last subagent ended (`FOLLOW_UP_MS`). */
  cancelFollowUp?: () => void;
  /** The invocation its MCP token was issued for. */
  invocationId: string;
  /** Set when a switch of agent replaced this conversation: its events are no longer recorded. */
  detached?: boolean;
};

export type LiveSessionsDeps = {
  db: SessionsDb;
  /** The agents a chat can start with, in the order `sessions.json` lists them, or the accounts of `providers.json`. */
  agents: ChatAgents;
  clock: Clock;
  /** The runner of each harness; a harness with none cannot be opened. */
  runners: Partial<Record<Harness, ChatRunner>>;
  env: NodeJS.ProcessEnv;
  /** The `git` of the machine. */
  git: Git;
  /** What runs a project's actions; the machine's own `sh` unless a test replaces it. */
  shell?: Shell;
  /** What brings a repository onto the Mac, for a plan that clones one. */
  projects: Pick<ReturnType<typeof createProjects>, 'cloneRepo' | 'repoFolder' | 'stepOf'>;
  /** Whether an agent's binary is there. */
  binaryFound: (command: string) => boolean;
  /** What the `providers` request asks of the machine; the real one unless a test replaces it. */
  machine?: Machine;
  /** How long a CLI that lists models (`harnessModels`) has before it is ended and the request refused. */
  modelsTimeoutMs?: number;
  /** Where a session's pull request is read from; without it a row has none unless it was found before. */
  pulls?: PullRequests;
  /** The lifecycle's ages now: `list` says from them when the clock will delete each archived session. */
  ages: () => LiveSettings;
  /** How long an idle session that no request names stays open, asked each time one is armed; `IDLE_CLOSE_MS` when none is given. */
  idleCloseMs?: () => number;
  /** Called when a session becomes or stops being live, so the host can start or cancel its own countdown. */
  onLiveChange: () => void;
  /** The models of the local servers (ADR 0123); a host that is given none has none. */
  localModels?: LocalModels;
  /** What writes a session's title (ADR 0038); a host that is given none refuses the request in words. */
  textGenerator?: TextGenerator;
  /** The other hosts the agents can ask (ADR 0126); left out, there is none. */
  otherHosts?: OtherHosts;
  /** This server's id, made when it has none yet: what another host is told a session it is asked to create comes from. */
  serverId?: () => string;
  /** The sessions MCP: the registry that issues each conversation's token and the URL of the endpoint, which is undefined when the host could not start it. Without this a host has no MCP and says nothing of it. */
  mcp?: { registry: McpSessionRegistry; url: () => string | undefined; /** Every tool of the sessions MCP, by name, which the adapters are told when a conversation opens. */ tools: string[] };
};

/** The key the sessions MCP is registered under in each harness, so it cannot collide with a server the person configured. */
const MCP_SERVER_NAME = 'carrier-sessions';

/** Refuses, naming the option, one the provider does not list or a value it does not offer for it. */
function checkOption(options: ChatOption[], id: string, value: string) {
  const option = options.find((candidate) => candidate.id === id);
  if (option === undefined) {
    const offers = options.map((o) => o.id).join(', ') || 'none';
    throw new ChatRefused('session.option.unknown', `This agent has no option "${id}"; it offers: ${offers}`, { option: id, offers });
  }
  if (option.values.some((offered) => offered.id === value) === false) {
    const offers = option.values.map((v) => v.id).join(', ');
    throw new ChatRefused('session.option.valueUnknown', `"${value}" is not a value of the option "${id}"; it offers: ${offers}`, { option: id, value, offers });
  }
}

export function binaryFound(command: string): boolean {
  try {
    if (command.includes('/')) accessSync(command, constants.X_OK);
    else resolveBinary(command);
    return true;
  } catch {
    return false;
  }
}

/** The sessions of the sessions service: what the socket's requests do, over `sessions.db` and the runners. */
export function createSessions({ db, agents, clock, runners, env, git, shell = realShell, projects, binaryFound, machine = realMachine, ages, idleCloseMs = () => IDLE_CLOSE_MS, onLiveChange, mcp, pulls = noPullRequests, textGenerator = noTextGenerator, localModels = { list: async () => [], context: async () => undefined }, modelsTimeoutMs = MODELS_LIMIT_MS, otherHosts = createOtherHosts({ clock }), serverId = () => randomUUID() }: LiveSessionsDeps) {
  const data = createSessionData({ db, git, pulls, clock, changed: (sessionId) => rowChanged(sessionId) });
  const listed = () => (typeof agents === 'function' ? agents() : agents).map((agent) => (agent.options === undefined ? agent : { ...agent, options: currentOptions(agent.options) }));
  const providers = createProviders({ clock, machine, binaryFound });
  const lives = new Map<string, Live>();
  // seeded from the clock so a message of a host that restarted is never taken for one a client held before; it assumes the clock does not go back between runs
  let lastStreamId = clock.now();
  /** Set by closeAll, the host's shutdown: a clock pass in flight leaves the sessions it has not reached alone. */
  let closed = false;
  // Sessions being deleted: no agent may open in their folder while it is removed.
  const deleting = new Set<string>();
  // Sessions switching agent: a marker of its own, so nothing that touches the session runs while the new conversation opens and the old one ends.
  const switching = new Set<string>();
  // Children whose row exists and whose conversation is still opening, until each is attached or discarded: what a repeated call waits on, and what archive and delete refuse over.
  const opening = new Map<string, Promise<void>>();
  // Sessions whose worktree folder the clock's cleanup is reading or removing, until it is done: an agent about to open in the folder waits for it.
  const clearing = new Map<string, Promise<void>>();
  const notSwitching = (sessionId: string) => {
    if (switching.has(sessionId)) throw new ChatRefused('session.switching', 'This session is switching to another agent; try again in a moment');
  };

  const exists = (sessionId: string) => db.select({ id: sessions.id }).from(sessions).where(eq(sessions.id, sessionId)).get() !== undefined;
  const row = (sessionId: string) => {
    const found = db.select().from(sessions).where(eq(sessions.id, sessionId)).get();
    if (found === undefined) throw new ChatRefused('session.unknown', 'There is no such session');
    return found;
  };
  const childActions = { switchAgent: 'switched to another agent', resume: 'resumed', send: 'sent a message', setOption: 'given other options', archive: 'archived', restore: 'restored', rename: 'renamed', retitle: 'retitled', delete: 'deleted', fork: 'forked' };
  /** Refuses, in words, a request that treats a child as a conversation of the person's: it belongs to its parent session (ADR 0033). An unknown session is refused as `row` does. */
  const refuseChild = (sessionId: string, action: keyof typeof childActions) => {
    if (row(sessionId).parentSessionId !== null) throw new ChatRefused('session.child.owned', `This provider run belongs to its parent session and cannot be ${childActions[action]}`, { action });
  };
  /** The options a session has now: its live conversation's, else the ones stored. */
  const optionsOf = (sessionId: string, stored: Record<string, string> | null) => {
    const live = lives.get(sessionId);
    return live === undefined ? currentOptions(stored ?? {}) : Object.fromEntries(live.conversation.options.map((option) => [option.id, option.current]));
  };
  // The reads the list makes of each session are prepared once: building each query again took most of the list's time.
  const kidClocks = db.select({ id: sessions.id, lastActiveAt: sessions.lastActiveAt }).from(sessions).where(eq(sessions.parentSessionId, placeholder('id'))).prepare();
  /** A session aged with its children as one (ADR 0033): the latest activity of the family, live when any member is. */
  const familyClock = (found: { id: string; lastActiveAt: number }) => {
    const kids = kidClocks.all({ id: found.id });
    return { lastActiveAt: Math.max(found.lastActiveAt, ...kids.map((kid) => kid.lastActiveAt)), live: [found, ...kids].some((member) => lives.has(member.id) || opening.has(member.id)) };
  };
  const worktreeOf = (found: typeof sessions.$inferSelect) => ({ path: found.worktreePath!, branch: found.worktreeBranch!, from: found.worktreeFrom!, base: found.worktreeBase! });

  /** The folder a session works in, checked; a worktree the cleanup removed comes back on its kept branch first, with its actions (`restore`). */
  const folderOf = async (found: typeof sessions.$inferSelect) => {
    await clearing.get(found.id)?.catch(() => undefined); // its failure is the clock's to log; what it left is looked at below
    if (found.workspaceKind === 'worktree') await restore(found);
    return checkFolder(found.folder, carrierHome());
  };
  /**
   * Where a restore that stopped began, as the id just before its first event: the steps that end the session's log, the `action` ones and the `worktree` marker a restore opens with
   * (`bringBack`), when the last of them is not done. The original preparation ends with the agent's steps, and a restore that finished ends with a done action or marker, so a log
   * that ends with a step running or failed is a restore to go on with. The run begins at the latest marker, so restores one after another are not taken for one.
   */
  const unfinishedRestore = (sessionId: string) => {
    const steps = db.select({ id: chatEvents.id, data: chatEvents.data }).from(chatEvents).where(and(eq(chatEvents.sessionId, sessionId), eq(chatEvents.kind, 'step'))).orderBy(desc(chatEvents.id)).all();
    const run: typeof steps = [];
    for (const event of steps) {
      if (event.data.step !== 'action' && event.data.step !== 'worktree') break;
      run.push(event);
      if (event.data.step === 'worktree' && event.data.status === 'running') break; // where the marker began
    }
    return run.length > 0 && run[0]!.data.status !== 'done' ? run.at(-1)!.id - 1 : undefined;
  };
  /**
   * Makes the folder of a worktree session ready, once at a time: callers that come in while it runs share it, and the folder is not touched by anything else meanwhile
   * (`restoring`: the clock's cleanup, removing a worktree, delete and archive all refuse). A folder that is there is only checked, unless the last restore stopped.
   * ponytail: the actions of a stopped restore go on from the one that stopped (the folder stays, its finished actions are skipped as in Try again); a restore that stopped and a
   * cleanup that took the folder after it start over, as ADR 0035 says a folder that comes back does. Edit the actions so none is left to run and the log still reads as stopped, harmlessly.
   */
  const restore = async (found: typeof sessions.$inferSelect): Promise<void> => {
    const running = restoring.get(found.id);
    if (running !== undefined) return running.done;
    const there = existsSync(found.worktreePath!);
    const unfinished = there ? unfinishedRestore(found.id) : undefined;
    if (there && unfinished === undefined) return restoreWorktree(git, worktreeOf(found)); // checks the record only
    if (deleting.has(found.id)) throw new ChatRefused('session.deleting', 'This session is being deleted');
    const entry = { abort: new AbortController(), done: Promise.resolve() };
    restoring.set(found.id, entry);
    rowChanged(found.id); // its summary says the preparation runs
    entry.done = bringBack(found, entry.abort.signal, unfinished).finally(() => {
      restoring.delete(found.id);
      progress.delete(found.id);
      rowChanged(found.id);
      wakeCreatorSoon(found.id);
    });
    return entry.done;
  };
  /**
   * The new-worktree actions of the project in a folder just brought back (ADR 0039), as the `action` steps of a preparation: the same progress and failure, and Cancel aborts the
   * one that runs. When one stops the session or the person cancels, the folder stays and the open is refused; the next open goes on from the action that stopped.
   * The folder coming back is the `worktree` step that opens a restore, so the app has a row to show before the first action; a restore that goes on from one that stopped (`unfinished`)
   * finds its folder and keeps the marker of the first try. `after` is where this restore begins in the log, so what an earlier restore finished is not taken for this one's.
   */
  const bringBack = async (found: typeof sessions.$inferSelect, signal: AbortSignal, unfinished: number | undefined) => {
    if (unfinished === undefined) {
      stepEvent(found.id, 'worktree', 'running');
      try {
        await restoreWorktree(git, worktreeOf(found));
      } catch (error) {
        if (error instanceof ChatRefused === false) log.error('bringing back a worktree failed', error);
        failStep(found.id, 'worktree', refusalOr(error, { code: 'session.step.worktreeNotBack', words: 'The worktree could not be brought back', params: {} }));
        throw error;
      }
      stepEvent(found.id, 'worktree', 'done');
    }
    const file = readProjectsFile();
    if (file.ok) told.delete(found.id); // a notice that says the file is invalid is told again only once it was valid in between
    const after = unfinished ?? db.select({ id: chatEvents.id }).from(chatEvents).where(eq(chatEvents.sessionId, found.id)).orderBy(desc(chatEvents.id)).limit(1).get()?.id ?? 0;
    if (await runActions(found.id, file, found.worktreeBase!, 'newWorktree', found.worktreePath!, signal, after)) return;
    const stopped = db.select().from(chatEvents).where(and(eq(chatEvents.sessionId, found.id), eq(chatEvents.kind, 'step'), gt(chatEvents.id, after))).orderBy(desc(chatEvents.id)).limit(1).get()?.data;
    throw signal.aborted
      ? new ChatRefused('session.restoreCancelled', 'Setting up the worktree was cancelled; open the session again to go on from where it stopped')
      : new ChatRefused('session.restoreActionFailed', `${stopped?.detail ?? 'An action failed'}. Open the session again to go on from that action`); // the step's detail is a sentence of its own, so it is not a parameter
  };

  /** The cleanup of `sessions.json`'s `worktreeCleanup`: removes the folder of an idle session's worktree whose PR is merged or that is archived and has had no activity for `afterInactiveDays`, never one with uncommitted work, and keeps its branch. */
  const cleanWorktrees = async ({ afterPrMerged, afterInactiveDays }: WorktreeCleanup, now: number) => {
    if (afterPrMerged === false && afterInactiveDays === 'never') return;
    for (const found of db.select().from(sessions).where(and(eq(sessions.workspaceKind, 'worktree'), isNull(sessions.parentSessionId))).all()) {
      if (closed) return;
      if (switching.has(found.id) || deleting.has(found.id) || restoring.has(found.id) || existsSync(found.worktreePath!) === false) continue;
      /** Whether the row is still due: merged, or archived and idle, and not open. Asked again after git is read, as the person may have come back meanwhile. */
      const dueNow = (row: typeof found) => {
        const { lastActiveAt, live } = familyClock(row);
        return row.state === 'idle' && live === false && ((afterPrMerged && row.prState === 'merged') || (row.archived && idleFor({ state: row.state, lastActiveAt }, live, now, afterInactiveDays)));
      };
      if (dueNow(found) === false) continue;
      const clear = async () => {
        if (isWorktreeFolder(found.worktreePath!) === false) {
          log.warn('kept a worktree folder git cannot read (it has no .git, a removal killed halfway leaves that); Carrier does not delete it, see docs/troubleshooting.md', { sessionId: found.id });
          return;
        }
        const [{ dirty }, detached] = await Promise.all([previewWorktree(git, worktreeOf(found), [found.worktreeBranch!]), headDetached(git, worktreeOf(found))]);
        const hidden = dirty > 0 || detached ? null : await hiddenWork(git, worktreeOf(found));
        if (dirty > 0 || detached || hidden !== null) {
          log.info(detached ? 'kept a worktree whose HEAD is detached' : dirty > 0 ? 'kept a worktree with uncommitted work' : `kept a worktree that holds ${hidden}`, { sessionId: found.id, dirty });
          return;
        }
        const row = db.select().from(sessions).where(eq(sessions.id, found.id)).get();
        if (closed || row === undefined || switching.has(found.id) || deleting.has(found.id) || restoring.has(found.id) || dueNow(row) === false) return; // the host stopped or the session was taken up while git read it
        await clearWorktree(git, worktreeOf(row), REMOVE_TIMEOUT_MS);
        log.info('removed the folder of a worktree, its branch is kept', { sessionId: found.id, branch: found.worktreeBranch });
      };
      const cleared = clear();
      clearing.set(found.id, cleared);
      try {
        await cleared;
      } catch (error) {
        log.error('the clock could not clean up a worktree; the next pass tries again', error);
      } finally {
        clearing.delete(found.id);
      }
    }
  };
  const sessionOpen: Reason = { code: 'worktree.sessionOpen', words: 'Its session is open' };
  /** What `listProjectWorktrees` reads of each worktree, with what removing it needs: its session's row and whether it is open. */
  type Entry = { worktree: ProjectWorktree; found: typeof sessions.$inferSelect | undefined; live: boolean; dirty: number };
  const readProjectWorktrees = async (folder: string, { refresh = false } = {}) => {
    const base = checkFolder(folder, carrierHome());
    const [main, ...linked] = await listWorktrees(git, base);
    const under = (folder: string) => {
      const root = real(folder) + sep;
      return (path: string) => real(path).startsWith(root);
    };
    const inSessions = under(worktreesDir());
    const inEpics = under(enginePlacesOf(carrierHome()).worktrees);
    const inReviews = under(enginePlacesOf(carrierHome()).reviews);
    const sessionsByPath = () => new Map(db.select().from(sessions).where(and(eq(sessions.workspaceKind, 'worktree'), isNull(sessions.parentSessionId))).all().map((found) => [real(found.worktreePath!), found]));
    // every worktree git lists for the clone that is still on disk, wherever it lives
    const shown = linked.filter(({ path }) => existsSync(path));
    if (refresh) {
      // the pull requests the page is about to say, one request for all; without an answer the saved states are used
      const known = sessionsByPath();
      try {
        await data.refresh(shown.flatMap(({ path }) => known.get(real(path)) ?? []));
      } catch (error) {
        log.warn('could not refresh the pull request states of a project page, the saved ones are shown', { folder: base, error: error instanceof Error ? error.message : String(error) });
      }
    }
    const bySession = sessionsByPath();
    const entries: Entry[] = [];
    // the remote default branch, which `origin/HEAD` points at; with none (or one pointing at a branch that is not there) nothing is in main, the host does not guess `main`
    const remoteHead = await git.run(base, ['rev-parse', '--verify', '--quiet', 'refs/remotes/origin/HEAD^{commit}']);
    const remoteTip = remoteHead.ok ? remoteHead.out.trim() : null;
    // one worktree after another: each reads a few git processes, and this is one project's page opening
    for (const { path, branch } of shown) {
      const found = bySession.get(real(path));
      // a session's has its session (or lies where sessions' worktrees go, its session gone); the engine's lie under its folders; any other is the person's own
      const kind: ProjectWorktreeKind = found !== undefined ? 'session' : inEpics(path) ? 'epic' : inReviews(path) ? 'reviewer' : inSessions(path) ? 'session' : 'own';
      const family = found === undefined ? undefined : familyClock(found);
      const preview = await previewWorktree(git, { path, branch: branch ?? '', from: '', base }, branch === null ? [] : [branch]);
      const { dirty } = preview;
      // a detached HEAD has no branch to hold its commits: those that no branch holds are not pushed
      const unpushed = branch === null ? await detachedUnpushed(git, path) : preview.unpushed;
      const inMain = remoteTip !== null && (await isAncestor(git, path, remoteTip));
      const pr = found?.prState;
      const activity = family?.live ? 'sessionOpen' : dirty > 0 ? 'uncommitted' : null;
      const integration = pr === 'merged' ? 'merged' : inMain ? 'inMain' : unpushed > 0 ? 'notPushed' : pr === 'open' || pr === 'draft' ? 'prOpen' : pr === 'closed' ? 'prClosed' : 'pushed';
      const pullRequest = found?.prNumber != null && found.prUrl != null ? { number: found.prNumber, url: found.prUrl } : null;
      const worktree: ProjectWorktree = { path, kind, branch, session: found === undefined ? null : { id: found.id, title: found.title }, lastActiveAt: family?.lastActiveAt ?? statSync(path).mtimeMs, activity, integration, pullRequest };
      entries.push({ worktree, found, live: family?.live === true, dirty });
    }
    return { base, main: { path: base, branch: main?.branch ?? null }, entries };
  };
  /** Why a worktree cannot be removed now, or null. */
  const blockOf = ({ live, dirty, found }: Entry): Reason | null =>
    live || (found !== undefined && (switching.has(found.id) || deleting.has(found.id) || restoring.has(found.id))) ? sessionOpen : dirty > 0 ? { code: 'worktree.uncommitted', words: 'It has uncommitted changes' } : null;
  /** Removes the folder of one worktree, as the clock's cleanup does: its session waits for it before opening the folder, and it is checked again just before git is asked. */
  const removeProjectEntry = async (base: string, entry: Entry) => {
    const { worktree, found } = entry;
    const reason = blockOf(entry);
    if (reason !== null) throw refusedFor(reason);
    // the branch Carrier recorded, not the one checked out now: a session may have switched
    const made = { path: worktree.path, branch: found?.worktreeBranch ?? `${BRANCH_PREFIX}${basename(worktree.path)}`, from: '', base };
    if ((await hiddenWork(git, made)) !== null) throw new ChatRefused('worktree.uncommitted', 'It has uncommitted changes');
    const clear = async () => {
      // taken up while git read it
      if (found !== undefined && (familyClock(found).live || switching.has(found.id) || deleting.has(found.id) || restoring.has(found.id))) throw refusedFor(sessionOpen);
      await clearWorktree(git, made);
      log.info('removed the folder of a worktree with its project, its branch is kept', { branch: worktree.branch });
    };
    const cleared = clear();
    if (found !== undefined) clearing.set(found.id, cleared);
    try {
      await cleared;
    } finally {
      if (found !== undefined) clearing.delete(found.id);
    }
  };
  /** One project's main clone and worktrees, as `listProjectWorktrees` answers each folder. */
  const worktreesOf = async (folder: string): Promise<ProjectWorktrees> => {
    const { main, entries } = await readProjectWorktrees(folder, { refresh: true });
    const unsaved = await previewMain(git, main.path, main.branch);
    return { main: { ...main, state: unsaved.dirty > 0 ? 'uncommitted' : unsaved.unpushed > 0 ? 'notPushed' : 'clean' }, worktrees: entries.map(({ worktree }) => worktree) };
  };
  /** Removes the folders of the session worktrees of a project that are Merged or In main (each one checked again just before), keeping their branches, and says the bytes each held. */
  const cleanup = async (folder: string) => {
    const { base, entries } = await readProjectWorktrees(folder, { refresh: true });
    const removed: { path: string; bytes: number }[] = [];
    const skipped: { path: string; reason: string; code: string; params: TextParams }[] = [];
    for (const entry of entries.filter(({ found, worktree }) => worktree.kind === 'session' && found !== undefined && (worktree.integration === 'merged' || worktree.integration === 'inMain'))) {
      const { path } = entry.worktree;
      const reason = blockOf(entry);
      if (reason !== null) {
        skipped.push({ path, reason: reason.words, code: reason.code, params: reason.params ?? {} });
        continue;
      }
      const bytes = await folderBytes(path);
      try {
        await removeProjectEntry(base, entry);
      } catch (error) {
        if (error instanceof ChatRefused === false) throw error;
        skipped.push({ path, reason: error.message, code: error.code, params: error.params });
        continue;
      }
      removed.push({ path, bytes });
    }
    return { removed, skipped };
  };
  const projectRefs = createProjectRefs({
    git,
    pulls,
    clock,
    worktreeSessions: () =>
      db.select().from(sessions).where(and(eq(sessions.workspaceKind, 'worktree'), isNull(sessions.parentSessionId))).all().map((found) => ({ id: found.id, title: found.title, path: found.worktreePath!, branch: found.worktreeBranch!, lastActiveAt: familyClock(found).lastActiveAt })),
    openSessions: () =>
      db.select({ id: sessions.id, folder: sessions.folder, state: sessions.state }).from(sessions).all().filter(({ id, state }) => state === 'preparing' || [lives, opening, restoring, switching, deleting].some((marked) => marked.has(id))),
    runningEpics: () => runningEpics(carrierHome()),
    stop: async (sessionId) => {
      notSwitching(sessionId);
      await close({ sessionId });
      log.info('stopped a session to remove its worktree, by request', { sessionId });
    },
    holding: async (sessionIds, work) => {
      const run = work();
      const settled = run.then(() => undefined, () => undefined);
      for (const id of sessionIds) clearing.set(id, settled);
      try {
        return await run;
      } finally {
        for (const id of sessionIds) clearing.delete(id);
      }
    },
  });
  // how each child last ended comes from the same query, not one more per child on every list; the columns are named with their table, which drizzle leaves out in a single-table select
  const lastOutcome = sql<'ok' | 'interrupted' | 'error' | null>`(select ${chatTurns.outcome} from ${chatTurns} where ${chatTurns}.${sql.identifier(chatTurns.sessionId.name)} = ${sessions}.${sql.identifier(sessions.id.name)} order by ${chatTurns}.${sql.identifier(chatTurns.id.name)} desc limit 1)`;
  const childRows = db.select({ ...getTableColumns(sessions), lastOutcome }).from(sessions).where(eq(sessions.parentSessionId, placeholder('id'))).orderBy(asc(sessions.createdAt)).prepare();
  const childrenOf = (parentId: string): ChildSummary[] =>
    childRows.all({ id: parentId }).map((child) => ({
      id: child.id,
      agent: child.agent,
      harness: child.harness,
      state: child.state,
      title: child.title,
      level: isScaleHarness(child.harness) ? (levelOf(child.harness, optionsOf(child.id, child.options)) ?? null) : null,
      needsPerson: child.state === 'waiting_approval',
      lastOutcome: child.lastOutcome,
    }));
  const summary = ({ call, callSeconds, titleSource: _titleSource, clearedWork: _clearedWork, keptAt: _keptAt, prRepo: _prRepo, prNumber: _prNumber, prUrl: _prUrl, prState: _prState, prChecks: _prChecks, prCheckedAt: _prCheckedAt, options: _options, pid: _pid, pgid: _pgid, command: _command, delegationRequestId: _delegationRequestId, forkedFromSessionId, forkedAtEventId: _forkedAtEventId, forkPending: _forkPending, reaches: _reaches, creatorRequestId: _creatorRequestId, creatorTold: _creatorTold, creatorWake: _creatorWake, isPersonAway: _isPersonAway, ownOptions: _ownOptions, startState: _startState, originServerId, originSessionId, originRequestId: _originRequestId, originEnd: _originEnd, plan, workspaceKind, worktreeBranch, worktreeFrom, worktreeBase, worktreePath, ...rest }: typeof sessions.$inferSelect): SessionSummary => ({
    ...rest,
    ...(call && { call: true as const, callSeconds }),
    ...(originServerId !== null && { origin: { serverId: originServerId, sessionId: originSessionId! } }),
    ...(forkedFromSessionId !== null && { forkedFrom: { id: forkedFromSessionId, title: db.select({ title: sessions.title }).from(sessions).where(eq(sessions.id, forkedFromSessionId)).get()?.title ?? null } }),
    children: childrenOf(rest.id),
    ...elsewhere.summaryOf(rest.id),
    preparation: rest.state === 'preparing' || restoring.has(rest.id) ? 'running' : plan === null ? null : 'failed',
    workspace: workspaceKind === 'worktree' ? { kind: 'worktree', branch: worktreeBranch!, from: worktreeFrom!, base: worktreeBase!, path: worktreePath! } : { kind: 'folder' },
  });

  const activeDraftAttachmentIds = (): Set<string> => {
    const ids = new Set<string>();
    for (const found of db.select({ draft: sessions.draft }).from(sessions).where(isNotNull(sessions.draft)).all()) {
      for (const file of found.draft?.files ?? []) ids.add(file.id);
    }
    for (const found of db.select({ files: newSessionDrafts.files }).from(newSessionDrafts).where(isNotNull(newSessionDrafts.files)).all()) {
      for (const file of found.files ?? []) ids.add(file.id);
    }
    return ids;
  };
  const cleanupUnreferencedDraftFiles = (files: DraftAttachment[]) => {
    const kept = activeDraftAttachmentIds();
    const stale = files.map((f) => f.id).filter((id) => kept.has(id) === false);
    if (stale.length > 0) removePendingAttachments(stale);
  };

  const lastSaid = db.select({ data: chatEvents.data }).from(chatEvents).where(and(eq(chatEvents.sessionId, placeholder('id')), eq(chatEvents.kind, 'assistant'), sql`json_extract(${chatEvents.data}, '$.parentCallId') is null`)).orderBy(desc(chatEvents.id)).limit(1).prepare();
  const turnCount = db.select({ n: count() }).from(chatTurns).where(eq(chatTurns.sessionId, placeholder('id'))).prepare();
  const latestTurn = db.select({ model: chatTurns.model, outcome: chatTurns.outcome }).from(chatTurns).where(eq(chatTurns.sessionId, placeholder('id'))).orderBy(desc(chatTurns.id)).limit(1).prepare();
  /** What a list says of how a session went: the words its agent last wrote, not a subagent's (one line, already redacted as stored), the turns that finished, the model of the last and how it ended (`ok`, `interrupted` or `error`; null before any), which is how a client knows an idle session stopped on a failure. */
  const activity = (sessionId: string) => {
    const message = lastSaid.get({ id: sessionId });
    const turns = turnCount.get({ id: sessionId })?.n ?? 0;
    const last = latestTurn.get({ id: sessionId });
    const text = message?.data.text;
    return { lastMessage: typeof text === 'string' && text.trim() !== '' ? previewOf(text) : null, turns, model: last?.model ?? null, lastOutcome: last?.outcome ?? null };
  };

  /** The first message of a session, as stored (redacted and bounded): what its title is written from and what the legacy rule compares. */
  const firstMessage = (sessionId: string) => {
    const found = db.select({ id: chatEvents.id, data: chatEvents.data }).from(chatEvents).where(and(eq(chatEvents.sessionId, sessionId), eq(chatEvents.kind, 'user'))).orderBy(asc(chatEvents.id)).limit(1).get();
    return found === undefined ? undefined : { id: found.id, text: typeof found.data.text === 'string' ? found.data.text : '' };
  };
  /** The first reply of the session's own agent (not a subagent's) after that message, when it has one. */
  const firstReply = (sessionId: string, after: number) => {
    const found = db.select({ data: chatEvents.data }).from(chatEvents).where(and(eq(chatEvents.sessionId, sessionId), eq(chatEvents.kind, 'assistant'), gt(chatEvents.id, after), sql`json_extract(${chatEvents.data}, '$.parentCallId') is null`)).orderBy(asc(chatEvents.id)).limit(1).get();
    const text = found?.data.text;
    return typeof text === 'string' && text.trim() !== '' ? text : undefined;
  };
  /** Where a row's title came from. A row from before the column has none: a title equal to the first line of its first message is a first-line one, any other was set by the person. */
  const titleSourceOf = (found: typeof sessions.$inferSelect): TitleSource | null => {
    if (found.titleSource !== null || found.title === null) return found.titleSource;
    const first = firstMessage(found.id);
    return first !== undefined && found.title === titleOf(first.text) ? 'first_line' : 'renamed';
  };
  // One call to the generator at a time: two sessions that ask together do not make a server load a model twice. A call that passes the limit is a failure, whatever the generator does after.
  let generating: Promise<unknown> = Promise.resolve();
  const generate = (input: { system: string; text: string }) => {
    const call = () =>
      new Promise<string>((resolve, reject) => {
        const cancel = clock.after(TEXT_GENERATOR_LIMIT_MS, async () => reject(new TextGeneratorFailed(`the text generator did not answer within ${TEXT_GENERATOR_LIMIT_MS / 1000} seconds`)));
        textGenerator.generate(input).then(resolve, reject).finally(cancel);
      });
    const run = generating.then(call, call);
    generating = run.catch(() => {});
    return run;
  };
  // Sessions whose title is being written in the background, so a second turn ending meanwhile does not ask twice.
  const titling = new Set<string>();
  /** Generates a cleaned title from `message` and `reply` (when there is one), logging and rethrowing on failure. */
  const generateTitle = async (sessionId: string, message: string, reply?: string) => {
    try {
      const title = titleOf(await generate({ system: titleSystemMessage, text: titleText(message, reply) }));
      if (title === '') throw new TextGeneratorFailed('the text generator answered with no text');
      return title;
    } catch (error) {
      log.error('the text generator could not write a title', error, { sessionId });
      throw error;
    }
  };
  /**
   * The title the agent's provider gave the conversation goes over the first line and over an earlier one of the provider's, so that the order is the
   * person's, the provider's, the text generator's and the first line. Never over a generated title (the generator ran, or the person asked it to
   * write one again) or a renamed one, and never on a child.
   */
  const takeProviderTitle = (sessionId: string, title: string) => {
    const found = db.select().from(sessions).where(eq(sessions.id, sessionId)).get();
    if (found === undefined || found.parentSessionId !== null) return;
    const source = titleSourceOf(found);
    if (source !== 'first_line' && source !== 'provider') return;
    const named = titleOf(title);
    if (hasContext(title)) return; // it copied the message as it got it: the first line the person wrote is the better title
    if (named === '' || (source === 'provider' && named === found.title)) return;
    db.update(sessions).set({ title: named, titleSource: 'provider' }).where(eq(sessions.id, sessionId)).run();
  };
  /**
   * Titles a session in the background after a turn ends well: never a child, never over a renamed, provider or already generated title,
   * never when there is no reply yet, and never failing or delaying the session.
   */
  const autoTitle = async (sessionId: string) => {
    if (closed || titling.has(sessionId)) return;
    const found = db.select().from(sessions).where(eq(sessions.id, sessionId)).get();
    if (found === undefined || found.parentSessionId !== null || titleSourceOf(found) !== 'first_line') return;
    const first = firstMessage(sessionId);
    if (first === undefined || first.text.trim() === '') return;
    const reply = firstReply(sessionId, first.id);
    if (reply === undefined) return;
    titling.add(sessionId);
    try {
      const title = await generateTitle(sessionId, first.text, reply);
      if (closed) return;
      const current = db.select().from(sessions).where(eq(sessions.id, sessionId)).get();
      if (current === undefined || current.parentSessionId !== null || titleSourceOf(current) !== 'first_line') return;
      updateRow(sessionId, { title, titleSource: 'generated' });
    } catch {
      // already logged in generateTitle; the title stays the first line and the next turn tries again
    } finally {
      titling.delete(sessionId);
    }
  };

  // Worktrees are made one at a time: what a request checked (a free name) is still true when git adds.
  let making: Promise<unknown> = Promise.resolve();
  const exclusive = <T>(work: () => Promise<T>): Promise<T> => {
    const run = making.then(work, work);
    making = run.catch(() => {});
    return run;
  };

  // An idle session that no request has named for IDLE_CLOSE_MS is closed (reading its events, sending to it or changing its options names it; listing the
  // sessions does not); working or waiting ones are kept, and so is one that waits for something it started in the background, and one a connection is subscribed to (`subscribe`).
  const armIdle = (sessionId: string, live: Live) => {
    live.cancelIdle?.();
    live.cancelIdle = live.state === 'idle' && live.background.length === 0 && !switching.has(sessionId) && !changes.watched(sessionId)
      ? clock.after(idleCloseMs(), async () => {
          log.info('closing a session that no request had named', { sessionId });
          await close({ sessionId });
        })
      : undefined;
  };
  /** A request named this session: a live one that is idle starts its idle time again. */
  const renew = (sessionId: string) => {
    const live = lives.get(sessionId);
    if (live !== undefined) armIdle(sessionId, live);
  };
  // The one place that says the sessions changed (ADR 0076): every write that `list` or `events` shows goes through `rowChanged`, `store` or one of the notes below.
  const changes = createChangeHub({
    clock,
    cursorOf: (sessionId) => (exists(sessionId) ? (db.select({ id: chatEvents.id }).from(chatEvents).where(eq(chatEvents.sessionId, sessionId)).orderBy(desc(chatEvents.id)).limit(1).get()?.id ?? 0) : undefined),
    watchedChanged: (sessionIds) => sessionIds.forEach(renew),
    // the explorer's folder: a session that is gone or not prepared has none, and then nothing is watched
    watchFiles: (sessionId, changed) => {
      const found = db.select({ folder: sessions.folder, plan: sessions.plan }).from(sessions).where(eq(sessions.id, sessionId)).get();
      return found === undefined || found.plan !== null ? undefined : watchFolder(found.folder, changed);
    },
    offersRev: () => offersRev(),
    projectsRev: () => projectsRev(),
    engineConfigRev: () => engineConfigRev(),
  });
  /** What `provider_run_wait` and `session_wait` are waiting on: called whenever a session changes state. */
  const waiters = new Set<() => void>();
  const notifyWaiters = () => [...waiters].forEach((wake) => wake());
  /** A session's row, or what `list` and `events` say beside it (live, background, preparation), changed. The parent shows its children's states, so it hears too. */
  function rowChanged(sessionId: string) {
    notifyWaiters();
    changes.sessionsChanged();
    changes.sessionChanged(sessionId);
    const parent = db.select({ id: sessions.parentSessionId }).from(sessions).where(eq(sessions.id, sessionId)).get()?.id;
    if (parent != null) changes.sessionChanged(parent);
  }
  /** Writes to a session's row and says it changed. */
  const updateRow = (sessionId: string, set: Partial<typeof sessions.$inferInsert>) => {
    db.update(sessions).set(set).where(eq(sessions.id, sessionId)).run();
    rowChanged(sessionId);
  };
  /** What a session keeps of its conversation's id, once it has one: a fork with one of its own is not forked again. */
  const nativeIdOf = ({ nativeId }: ChatConversation) => (nativeId === undefined ? {} : { nativeId, forkPending: null });
  const touch = (sessionId: string, live: Live, state: State = live.state) => {
    // an agent can still speak while it is being closed (agy fails the call it was asking about): a closed session is idle, whatever it says
    if (state !== 'idle' && lives.get(sessionId) !== live) return;
    live.state = state;
    updateRow(sessionId, { state, lastActiveAt: clock.now(), ...nativeIdOf(live.conversation) });
    armIdle(sessionId, live);
    if (state === 'idle') {
      abandonWaits(sessionId); // a session_wait still open here was abandoned with its turn: the answers it held are wakes now
      wakeCreatorSoon(sessionId); // what its sessions' ends owe it is told once it is idle
    }
  };
  /** Stores what was said or done and answers the event's id, or nothing for one that is not kept. */
  const store = (sessionId: string, event: ChatEvent | StepEvent) => {
    const data = boundEvent(event);
    if (data === undefined) return undefined;
    const { id } = db.insert(chatEvents).values({ sessionId, at: clock.now(), kind: event.kind, data }).returning({ id: chatEvents.id }).get();
    changes.sessionChanged(sessionId);
    return id;
  };

  // The snapshot of each session that is being taken, one at a time per session: a delete and the host's stop wait for it.
  const snapshotting = new Map<string, Promise<void>>();
  // written by the migration that made the table, so a missing row is a database that was not migrated
  const identity = db.select({ id: databaseIdentity.id }).from(databaseIdentity).get();
  if (identity === undefined) throw new Error('the sessions database has no identity row: its migrations did not run');
  const dbId = identity.id;
  // The `turn_end` events whose `forkable` mark waits for a snapshot: `events` holds them back, since a client reads each event once.
  const unmarked = new Set<number>();
  /** The `turn_end` events among `ids` a fork can be cut at (docs/specs/session-fork.md); none of a child session's, and none of a scratch session's, whose folder is its own and goes with it (ADR 0105). */
  const forkableEnds = (found: typeof sessions.$inferSelect, ids: number[]) => {
    if (found.parentSessionId !== null || found.scratch || found.call || ids.length === 0) return new Set<number>();
    const turns = db.select({ end: chatTurns.endEventId, snapshot: chatTurns.snapshot, noCommit: chatTurns.noCommit }).from(chatTurns).where(and(eq(chatTurns.sessionId, found.id), inArray(chatTurns.endEventId, ids), eq(chatTurns.outcome, 'ok'), isNotNull(chatTurns.providerTurnId))).all();
    // a worktree needs one whether or not its folder is there (a cleanup may have taken it); any other folder is forked without files when there was nothing to snapshot
    let repository: boolean | undefined;
    const withoutFiles = (noCommit: boolean | null) => found.workspaceKind !== 'worktree' && (noCommit === true || (repository ??= inRepository(found.folder)) === false);
    return new Set(turns.filter((turn) => turn.snapshot !== null || withoutFiles(turn.noCommit)).map((turn) => turn.end!));
  };
  /** Tells, once in a session, of a file its snapshots leave out. */
  const tellLeftOut = (sessionId: string, path: string) => {
    const file = clean(path, chatCaps.arg);
    const said = db.select({ id: chatEvents.id }).from(chatEvents).where(and(eq(chatEvents.sessionId, sessionId), eq(chatEvents.kind, 'notice'), sql`json_extract(${chatEvents.data}, '$.code') = 'session.notice.leftOutOfSnapshot'`, sql`json_extract(${chatEvents.data}, '$.params.file') = ${file}`)).get();
    if (said === undefined) store(sessionId, { kind: 'notice', text: `${file} is untracked and over 10 MB, so a fork of this session will not have it.`, code: 'session.notice.leftOutOfSnapshot', params: { file } });
  };
  /** Keeps the folder as a turn that ended `ok` left it (ADR 0082). The turn has ended and is stored whatever comes of this: a failure is logged. */
  // ponytail: runs beside what comes next, so a message sent in the fraction of a second it takes could reach the files first; hold the send until it ends if that is seen.
  const keepSnapshot = (sessionId: string, folder: string, turn: number, held?: number) => {
    if (held !== undefined) unmarked.add(held);
    const done: Promise<void> = (snapshotting.get(sessionId) ?? Promise.resolve())
      .then(async () => {
        const taken = await takeSnapshot(git, folder, sessionId, turn);
        db.update(chatTurns).set(taken === null ? { noCommit: true } : { snapshot: taken.ref, leftOut: taken.leftOut }).where(eq(chatTurns.id, turn)).run();
        if (taken === null) return;
        for (const path of taken.leftOut) tellLeftOut(sessionId, path);
      })
      .catch((error) => log.error('the snapshot of a turn could not be taken', error, { sessionId }))
      .finally(() => {
        if (held !== undefined) unmarked.delete(held);
        if (snapshotting.get(sessionId) === done) snapshotting.delete(sessionId);
        changes.sessionChanged(sessionId); // `events` marks the turn forkable now
      });
    snapshotting.set(sessionId, done);
  };
  // The sessions whose first message waits for the starting state: another message is refused meanwhile.
  const starting = new Set<string>();
  /** The starting state is taken once, before the first message reaches the agent (ADR 0092): a session in a repository with none and no message yet. */
  const needsStart = (sessionId: string, folder: string) => {
    const found = row(sessionId);
    return found.startState === null && found.parentSessionId === null && inRepository(folder) && db.select({ id: chatEvents.id }).from(chatEvents).where(and(eq(chatEvents.sessionId, sessionId), eq(chatEvents.kind, 'user'))).limit(1).get() === undefined;
  };
  /** Takes it, in the same queue as the turn snapshots, so a delete and the host's stop wait for it. Never rejects: without it the message goes all the same. */
  const takeStart = (sessionId: string, folder: string) => {
    const done: Promise<void> = (snapshotting.get(sessionId) ?? Promise.resolve())
      .then(async () => {
        if (needsStart(sessionId, folder) === false) return; // another caller's took it while this one waited
        const startState = await takeStartState(git, folder, sessionId);
        if (startState !== null) db.update(sessions).set({ startState }).where(eq(sessions.id, sessionId)).run();
      })
      .catch((error) => log.error('the starting state of a session could not be taken', error, { sessionId }))
      .finally(() => {
        if (snapshotting.get(sessionId) === done) snapshotting.delete(sessionId);
      });
    snapshotting.set(sessionId, done);
    return done;
  };

  // Sessions whose steps run in the background and are not live yet: the host is not idle while one does. `abort` stops the running step, `done` ends when the steps stopped.
  const preparing = new Map<string, { abort: AbortController; done: Promise<void> }>();
  // The latest line of git's progress for the clone of a session that is cloning: shown by `events`, never stored.
  const progress = new Map<string, string>();
  // Sessions whose worktree folder is coming back and whose actions run: `abort` stops the one that runs, `done` ends when the restore has unwound, which whatever touches the folder waits for or refuses over.
  const restoring = new Map<string, { abort: AbortController; done: Promise<void> }>();
  // Sessions told that `projects.json` did not match, so a retry, a second moment or another restore does not say it again: a preparation forgets it when it ends, a restore once the file matched.
  const told = new Set<string>();
  const stepEvent = (sessionId: string, step: Step, status: StepEvent['status'], detail?: Reason, action?: Pick<StepEvent, 'action' | 'when'>) =>
    store(sessionId, { kind: 'step', step, status, ...(detail !== undefined && { detail: detail.words, code: detail.code, params: detail.params ?? {} }), ...action });
  /** What a step or a notice says of a failure: a refusal's own code, words and parameters, else the fallback. */
  const refusalOr = (error: unknown, fallback: Reason): Reason => (error instanceof ChatRefused ? { code: error.code, words: error.message, params: error.params } : fallback);
  /** How the last event of a step left it, undefined when the step never ran. */
  const lastStatus = (sessionId: string, step: Step) => {
    const events = db.select().from(chatEvents).where(and(eq(chatEvents.sessionId, sessionId), eq(chatEvents.kind, 'step'))).orderBy(desc(chatEvents.id)).all();
    return events.find((event) => event.data.step === step)?.data.status as StepEvent['status'] | undefined;
  };
  /** The last words the session's own agent said, not its subagents'. */
  const answerOf = (sessionId: string) => {
    const said = db.select({ data: chatEvents.data }).from(chatEvents).where(and(eq(chatEvents.sessionId, sessionId), eq(chatEvents.kind, 'assistant'), sql`json_extract(${chatEvents.data}, '$.parentCallId') IS NULL`)).orderBy(desc(chatEvents.id)).limit(1).get()?.data.text;
    return typeof said === 'string' ? said : '';
  };
  /** Sessions and provider runs whose creator or parent has a `session_wait` or `provider_run_wait` pending that names them, by creator: the wait answers there and no turn is woken (ADR 0099). */
  const waitingOn = new Map<string, Map<string, number>>();
  /** The waits pending now, by creator: one that is cut off (`abandonWaits`) answers nothing when it settles. */
  const openWaits = new Map<string, Set<{ cut: boolean }>>();
  const watchWait = <Report>(creatorId: string, targetIds: string[], waiting: Promise<Report[]>, reported: (report: Report) => [string, string]) => {
    const held = waitingOn.get(creatorId) ?? new Map<string, number>();
    waitingOn.set(creatorId, held);
    for (const id of targetIds) held.set(id, (held.get(id) ?? 0) + 1);
    const wait = { cut: false };
    openWaits.set(creatorId, (openWaits.get(creatorId) ?? new Set()).add(wait));
    // this runs when the wait answers, after the end that answered it has been told: a microtask later than that end
    const release = () => {
      if (wait.cut) return;
      const open = openWaits.get(creatorId);
      open?.delete(wait);
      if (open?.size === 0) openWaits.delete(creatorId);
      for (const id of targetIds) held.set(id, (held.get(id) ?? 1) - 1);
      for (const [id, count] of held) if (count === 0) held.delete(id);
      if (held.size === 0 && waitingOn.get(creatorId) === held) waitingOn.delete(creatorId);
    };
    return waiting.then(
      (reports) => {
        try {
          if (!wait.cut) answered(creatorId, reports.map(reported));
        } finally {
          release();
        }
        return reports;
      },
      (error) => (release(), Promise.reject(error)), // the wakes it held stay owed in the database
    );
  };
  /** The turn of a creator ended with waits still open: they answer nothing now, and the wakes they held (stored, `tellCreator`) are delivered. */
  const abandonWaits = (creatorId: string) => {
    for (const wait of openWaits.get(creatorId) ?? []) wait.cut = true;
    openWaits.delete(creatorId);
    waitingOn.delete(creatorId);
  };
  /** The notice a creator that cannot be woken gets of how a session it created ended. */
  const noticeOfEnd = (creatorId: string, { code, params, session, text, serverId, host }: Pick<Extract<ChatEvent, { kind: 'wake' }>, 'code' | 'params' | 'session' | 'text' | 'serverId' | 'host'>, waited = false) => store(creatorId, { kind: 'notice', text, code, params, session, serverId, host, ...(waited && { waited }) });
  const waking = new Set<string>();
  let lastWakeAt = 0; // wakes of one millisecond keep the order they ended in
  /**
   * Gives a creator the wakes it is owed, all in one turn and in the order the sessions ended, once it is idle with its agent open: a closed one is reopened, a busy one waits (this runs again when it is idle).
   * An archived creator gets notices instead, and a delivery that fails does too. Delivering takes the pending wakes off in the same step, so none is told twice.
   */
  const wakeCreator = async (creatorId: string): Promise<void> => {
    if (waking.has(creatorId) || closed || !exists(creatorId)) return; // a microtask after the host closed finds no database
    const owed = () => [...db.select({ id: sessions.id, wake: sessions.creatorWake }).from(sessions).where(and(or(eq(sessions.createdBySessionId, creatorId), eq(sessions.parentSessionId, creatorId)), isNotNull(sessions.creatorWake))).all(), ...elsewhere.owed(creatorId)]
      .sort((a, b) => a.wake!.at - b.wake!.at);
    /** Takes the wakes off and leaves each as a notice. */
    const settle = (pending: ReturnType<typeof owed>) => {
      for (const { id, wake } of pending) {
        db.update(sessions).set({ creatorWake: null }).where(eq(sessions.id, id)).run();
        elsewhere.taken(creatorId, id);
        noticeOfEnd(creatorId, wake!.event);
      }
    };
    const unable = () => {
      const found = row(creatorId);
      return found.plan !== null || deleting.has(creatorId) || [switching, restoring, starting, reopening, sending].some((busy) => busy.has(creatorId));
    };
    if (owed().length === 0) return;
    if (row(creatorId).archived) return settle(owed());
    if (unable()) return;
    waking.add(creatorId);
    try {
      if (!lives.has(creatorId)) await api.resume({ sessionId: creatorId });
      const pending = owed();
      const live = lives.get(creatorId);
      if (pending.length === 0 || !exists(creatorId)) return;
      if (row(creatorId).archived) return settle(pending);
      if (live === undefined || live.state !== 'idle' || live.turn !== undefined || unable()) return;
      try {
        const text = pending.map(({ wake }) => wake!.text).join('\n\n');
        deliver(creatorId, live, text, text, undefined, { byPerson: true, wake: pending.map(({ wake }) => wake!.event) }); // it takes them off in the transaction that stores them
      } catch (error) {
        log.error('waking the creator of a session failed, so it is told in a notice', error, { creatorId });
        settle(pending);
      }
    } catch (error) {
      log.error('reopening the creator of a session to wake it failed, so it is told in a notice', error, { creatorId });
      settle(owed());
    } finally {
      waking.delete(creatorId);
    }
  };
  /** Runs `wakeCreator` once what is running now has finished its own step (a turn that ended still has its last words to say). */
  const wakeCreatorSoon = (creatorId: string) => void queueMicrotask(() => void wakeCreator(creatorId));
  /**
   * Gives a creator how a session it created ended, or a parent how its provider run did: the row of the answer, and a wake owed or, for one that cannot be woken, a notice.
   * `mark` says on the row of what ended that its creator was told, with the wake owed when there is one, in the same transaction.
   * The creator is woken with a turn that carries the answer (`wakeCreator`), except one that waits for this session with `session_wait`, which gets the answer there, and one that is gone, which gets none.
   */
  const tell = (creatorId: string, { sessionId, title: named, run, finished, answer, on }: { sessionId: string; title: string; run: boolean; finished: boolean; answer: string; /** The other host it ran on. */ on?: OnHost }, mark: (wake: OwedWake | null) => void) => {
    const title = named || 'Untitled';
    const said = clean(answer, CHILD_MESSAGE); // a reason can hold the agent's words too
    const what = run ? 'The provider run' : 'The session';
    const rest = { text: `${what} "${title.replace(/"/g, '').replace(/\s+/g, ' ').trim()}", ${run ? 'started' : 'created'} here, ${finished ? 'finished' : 'stopped without finishing'}.`, session: sessionId, title, answer: said, ...on };
    // each code is written whole, which is how the golden list of codes finds it
    const event: Extract<ChatEvent, { kind: 'wake' }> = run
      ? finished
        ? { kind: 'wake', code: 'session.notice.runFinished', params: { title }, outcome: 'ok', ...rest }
        : { kind: 'wake', code: 'session.notice.runFailed', params: { title }, outcome: 'failed', ...rest }
      : finished
        ? { kind: 'wake', code: 'session.notice.createdFinished', params: { title }, outcome: 'ok', ...rest }
        : { kind: 'wake', code: 'session.notice.createdFailed', params: { title }, outcome: 'failed', ...rest };
    const text = withContext('', { kind: 'ended', session: { id: sessionId, title }, run, host: on?.host, finished, answer: said });
    // the mark, the answer row and what is owed go together: the row is there before the wake, whatever becomes of the creator after
    const owed = db.transaction(() => {
      if (!exists(creatorId) || deleting.has(creatorId)) {
        mark(null);
        return false;
      }
      store(creatorId, { kind: 'handback', session: sessionId, title, run, outcome: finished ? 'ok' : 'failed', answer: said, ...on });
      const waited = (waitingOn.get(creatorId)?.get(sessionId) ?? 0) > 0;
      const wake = { at: (lastWakeAt = Math.max(clock.now(), lastWakeAt + 1)), text, event };
      if (row(creatorId).archived) {
        mark(null);
        noticeOfEnd(creatorId, event, waited);
        return false;
      }
      mark(wake);
      return !waited; // a creator that waits is busy: the wait takes the wake off when it returns the answer (`answered`), and a turn that ends first delivers it, a host that stops first still owes it
    });
    if (owed) void wakeCreator(creatorId);
  };
  /**
   * Tells the creator how the first task of a session it created ended, or a parent how its provider run ended (ADR 0101), once (ADR 0099): the mark on the created session's row keeps a retry, a failed preparation run again and the person's turns from telling again.
   * A creator on another host is not told from here: the end stays on the row, which its server reads (`firstTasks`, ADR 0126).
   */
  const tellCreator = (sessionId: string, finished: boolean, answer: string, stopped?: string) => {
    const { createdBySessionId, parentSessionId, originSessionId, title, creatorTold } = row(sessionId);
    const creatorId = createdBySessionId ?? parentSessionId; // a provider run is told to its parent like a created session to its creator (ADR 0101)
    if ((creatorId ?? originSessionId) === null || creatorTold) return;
    // a preparation that failed has no answer: what the host says is why it stopped, never the agent's words
    const said = stopped === undefined ? answer : `It stopped: ${stopped}`;
    if (creatorId === null) return updateRow(sessionId, { creatorTold: true, originEnd: { outcome: finished ? 'ok' : 'failed', answer: clean(said, CHILD_MESSAGE) } });
    tell(creatorId, { sessionId, title: title ?? '', run: parentSessionId !== null, finished, answer: said }, (wake) => db.update(sessions).set({ creatorTold: true, ...(wake !== null && { creatorWake: wake }) }).where(eq(sessions.id, sessionId)).run());
  };
  /** A session another host created that is cut in its first task says so: nothing else would end its creator's wait (ADR 0126). */
  const tellCut = (sessionId: string) => {
    if (row(sessionId).originSessionId !== null) tellCreator(sessionId, false, '', 'it was cut before finishing; the session is still there, to go on with it in the app');
  };
  /** Leaves a creator a row of the moment something it started waits for the person; one that is gone or being deleted gets nothing. */
  const needsYou = (creatorId: string, { sessionId, title, run, asks, on }: { sessionId: string; title: string; run: boolean; asks: string; on?: OnHost }) => {
    if (!exists(creatorId) || deleting.has(creatorId)) return;
    store(creatorId, { kind: 'handback', session: sessionId, title: title || 'Untitled', run, outcome: 'needs_you', answer: clean(asks, CHILD_MESSAGE), ...on });
  };
  /** That row for the creator of a session, or the parent of a provider run, on this host (the end of its task is stored by `tellCreator`). */
  const handBack = (sessionId: string, asks: string) => {
    const { createdBySessionId, parentSessionId, title } = row(sessionId);
    const creatorId = createdBySessionId ?? parentSessionId;
    if (creatorId !== null) needsYou(creatorId, { sessionId, title: title ?? '', run: parentSessionId !== null, asks });
  };
  /** The first task of a created session, or the one task of a provider run, ends when it is idle after a turn with none of its own agent work running (ADR 0099, 0101): a turn that ended before its subagents did is not yet. */
  const firstTaskEnded = (sessionId: string, live: Live) => {
    if (live.state !== 'idle' || live.turn !== undefined || live.tasks.size > 0 || live.background.some((task) => task.agentWork)) return;
    if (!exists(sessionId)) return; // deleted while its turn ended
    const { createdBySessionId, parentSessionId, originSessionId, creatorTold } = row(sessionId);
    if ((createdBySessionId ?? parentSessionId ?? originSessionId) === null || creatorTold) return; // most sessions have no creator: no query for them
    const last = db.select({ outcome: chatTurns.outcome }).from(chatTurns).where(eq(chatTurns.sessionId, sessionId)).orderBy(desc(chatTurns.id)).limit(1).get();
    if (last === undefined) return;
    const ok = last.outcome === 'ok';
    // one that failed says why it stopped, as a failed preparation does, never its words
    tellCreator(sessionId, ok, answerOf(sessionId), ok ? undefined : stopReason(sessionId));
  };
  /** Stops a preparation at a step: the session is idle, the plan stays and the event says why. */
  const failStep = (sessionId: string, step: Step, detail: Reason, action?: Pick<StepEvent, 'action' | 'when'>) => {
    stepEvent(sessionId, step, 'failed', detail, action);
    updateRow(sessionId, { state: 'idle', lastActiveAt: clock.now() });
    tellCreator(sessionId, false, '', detail.words);
  };
  // A host that stopped mid-preparation left sessions whose last step is still running: it comes back failed as interrupted.
  for (const { id: sessionId } of db.select({ id: sessions.id }).from(sessions).where(isNotNull(sessions.plan)).all()) {
    const last = db.select().from(chatEvents).where(and(eq(chatEvents.sessionId, sessionId), eq(chatEvents.kind, 'step'))).orderBy(desc(chatEvents.id)).limit(1).get();
    if (last?.data.status === 'running') stepEvent(sessionId, last.data.step as Step, 'failed', { code: 'session.step.interrupted', words: 'Carrier stopped while this step was running', params: {} });
    db.update(sessions).set({ state: 'idle' }).where(and(eq(sessions.id, sessionId), eq(sessions.state, 'preparing'))).run();
  }
  // nothing is live yet, so a first task from another host that has not ended was cut when the last host stopped
  for (const { id } of db.select({ id: sessions.id }).from(sessions).where(and(isNotNull(sessions.originSessionId), eq(sessions.creatorTold, false))).all()) tellCut(id);

  /** A turn that begins: what the agent runs in it is kept, to know at its end what to read again (`afterTurn`). */
  const openTurn = (byPerson = false): Turn => ({ startedAt: clock.now(), byPerson, toolCalls: 0, acted: false, shell: new Map(), commands: [] });

  const onEvent = (sessionId: string, live: Live, event: ChatEvent) => {
    // What the agent waits for in the background is the state of the session, not something said in it: it is kept as it is and never stored.
    if (event.kind === 'background') {
      // a task that was there keeps the time it began; one that is new begins now
      live.background = event.tasks.map((task) => ({ id: task.id, kind: task.kind, description: clean(task.description, chatCaps.arg), agentWork: task.agentWork, ...(task.parentTaskId !== undefined && { parentTaskId: task.parentTaskId }), startedAt: live.background.find((known) => known.id === task.id)?.startedAt ?? clock.now() }));
      armIdle(sessionId, live);
      rowChanged(sessionId);
      onLiveChange();
      firstTaskEnded(sessionId, live); // the agent work its first turn left may be what just ended
      return;
    }
    // A process that ended is a record and nothing more: it moves no state (a process never holds `working`), wakes no turn and does not touch the session's time.
    if (event.kind === 'process') return store(sessionId, event);
    // The first thing the agent does after the first message ends the `message` step: an answer, or an error that fails it.
    if (live.awaitingAnswer === true && event.kind !== 'option') {
      live.awaitingAnswer = false;
      if (event.kind === 'error' || (event.kind === 'turn_end' && event.outcome === 'error')) {
        store(sessionId, event);
        failStep(sessionId, 'message', { code: 'session.step.agentErrored', words: 'The agent ended with an error before it answered', params: {} });
        live.turn = undefined;
        live.state = 'idle';
        close({ sessionId }).catch((error) => log.error('closing an agent that failed its first answer failed', error));
        return;
      }
      stepEvent(sessionId, 'message', 'done');
      updateRow(sessionId, { plan: null });
      touch(sessionId, live, 'working');
    }
    // The agent can begin a turn nobody asked for: the SDK wakes it when something it ran in the background ends. It is working from its first word,
    // and the `turn_end` the adapter says when it finishes closes it as any other. Only a live conversation does: a word that comes late from one
    // the host already closed is not a turn.
    if (live.turn === undefined && live.state === 'idle' && lives.get(sessionId) === live && ['delta', 'assistant', 'reasoning', 'tool_start', 'approval'].includes(event.kind)) {
      live.turn = openTurn();
      touch(sessionId, live, 'working');
    }
    if (event.kind === 'delta') {
      if (live.streaming === '') live.streamId = ++lastStreamId;
      live.streaming += event.text;
      return changes.sessionChanged(sessionId); // `events` answers the text so far
    }
    if (event.kind === 'title') return void takeProviderTitle(sessionId, event.title);
    if (event.kind === 'turn_start') {
      // the SDK answers a subagent that ended after the turn did: no message opened this turn, so open it here, or its `turn_end` is dropped and the session shows idle while it runs
      live.cancelFollowUp?.();
      live.turn ??= openTurn();
      return touch(sessionId, live, 'working');
    }
    if (event.kind === 'turn_end' && live.turn === undefined) return; // a turn already recorded (an interrupt, then the adapter's own end)
    if (event.kind === 'assistant' || event.kind === 'turn_end') live.streaming = '';
    const eventId = store(sessionId, event);
    if (event.kind === 'approval') {
      // once for each time it starts waiting, not for each parallel approval
      if (live.approvals.size === 0) {
        live.asks = { id: eventId!, text: clean(event.questions?.[0]?.question ?? [event.tool, event.arg].filter(Boolean).join(' '), CHILD_MESSAGE) };
        handBack(sessionId, live.asks.text);
      }
      live.approvals.set(event.approvalId, boundEvent(event) as PendingApproval);
    }
    if (event.kind === 'approval_answered') {
      live.approvals.delete(event.approvalId);
    }
    if (event.kind === 'turn_end') {
      live.approvals.clear(); // an interrupted turn drops what it was waiting for
    }
    if (event.kind === 'option') {
      const { options } = row(sessionId);
      db.update(sessions).set({ options: { ...options, [event.id]: event.value } }).where(eq(sessions.id, sessionId)).run();
    }
    if (event.kind === 'task' && event.state === 'started') live.tasks.add(event.taskId);
    const lastEnded = event.kind === 'task' && ['completed', 'failed', 'stopped'].includes(event.state) && live.tasks.delete(event.taskId) && live.tasks.size === 0 && live.turn === undefined;
    if (event.kind === 'tool_start' && live.turn && event.parentCallId === undefined) live.turn.toolCalls++; // the turn's own calls, not its subagents'
    if (live.turn !== undefined && (event.kind === 'tool_start' || event.kind === 'tool_end')) {
      // what ended well and was a shell command (Claude's `Bash`, Codex's `command`), whoever ran it: a subagent works in the same folder
      if (event.kind === 'tool_start') {
        live.turn.acted = true;
        if ((event.tool === 'Bash' || event.tool === 'command') && event.arg !== undefined) live.turn.shell.set(event.callId, event.arg);
      } else {
        const command = live.turn.shell.get(event.callId);
        live.turn.shell.delete(event.callId);
        if (command !== undefined && event.status === 'ok') live.turn.commands.push(command);
      }
    }
    if (event.kind === 'turn_end') {
      const startedAt = live.turn?.startedAt ?? clock.now();
      const { harness, agent, folder, parentSessionId } = row(sessionId);
      const turn = db.insert(chatTurns).values({ sessionId, startedAt, harness, agent, nativeId: live.conversation.nativeId ?? null, model: event.model ?? null, outcome: event.outcome, durationMs: clock.now() - startedAt, toolCalls: live.turn?.toolCalls ?? 0, usage: event.usage ?? null, endEventId: eventId, providerTurnId: event.providerTurnId ?? null }).returning({ id: chatTurns.id }).get();
      const waits = event.providerTurnId !== undefined && parentSessionId === null && inRepository(folder); // its mark is the snapshot's to give
      if (event.outcome === 'ok') keepSnapshot(sessionId, folder, turn.id, waits ? eventId : undefined);
      const ran = live.turn;
      live.turn = undefined;
      changes.filesChanged(sessionId); // what the turn wrote is in the folder now: the panel reads it again
      // what the turn ran says what to read again; a turn with no record of it reads everything
      void data.afterTurn(sessionId, ran === undefined ? undefined : { acted: ran.acted, github: githubWorkOf(ran.commands) });
      if (event.outcome === 'ok') void autoTitle(sessionId);
    }
    // The SDK runs subagents in the background, so a turn can end before them: the session is idle only when the turn is over and no task runs.
    const busy = live.turn !== undefined || live.tasks.size > 0;
    // The last subagent ending after the turn did is followed by a turn the SDK opens itself (`turn_start`): the session stays working until that turn ends, and goes idle if the SDK opens none.
    if (lastEnded) {
      live.cancelFollowUp?.();
      live.cancelFollowUp = clock.after(FOLLOW_UP_MS, async () => {
        live.cancelFollowUp = undefined;
        if (lives.get(sessionId) === live && live.turn === undefined && live.tasks.size === 0 && live.state === 'working') {
          touch(sessionId, live, 'idle');
          firstTaskEnded(sessionId, live);
        }
      });
    }
    const next = event.kind === 'turn_end' ? (busy ? 'working' : 'idle') : event.kind === 'task' ? (busy || lastEnded ? (live.state === 'idle' ? 'working' : live.state) : 'idle') : live.state;
    touch(sessionId, live, event.kind === 'approval' ? 'waiting_approval' : event.kind === 'approval_answered' ? (live.approvals.size > 0 ? 'waiting_approval' : 'working') : next);
    if (event.kind === 'turn_end') firstTaskEnded(sessionId, live);
  };

  /** The agents that were told to end and have not yet: a close that does not wait leaves them here, and the host's stop waits for them. */
  const ending = new Set<Promise<void>>();
  /** The agents that are being closed: a resume of the same session waits for its own, so two agents never hold one conversation. */
  const closing = new Map<string, Promise<void>>();

  /** Closes a live session: it is no longer live as soon as this runs, and the agent's end (SIGTERM, then SIGKILL) is waited for unless `wait` is false. */
  async function close({ sessionId }: { sessionId: string }, { wait = true }: { wait?: boolean } = {}) {
    row(sessionId);
    const live = lives.get(sessionId);
    if (live === undefined) return {};
    lives.delete(sessionId);
    revoke(live.invocationId);
    live.cancelIdle?.();
    updateRow(sessionId, { state: 'idle', pid: null, pgid: null, command: null });
    if (deleting.has(sessionId) === false) tellCut(sessionId); // a deleted one is answered as deleted
    const failed = (error: unknown) => log.error('closing a conversation failed', error);
    let finish!: () => void;
    const finished = new Promise<void>((resolve) => (finish = resolve));
    closing.set(sessionId, finished);
    const done = () => (finish(), closing.get(sessionId) === finished && closing.delete(sessionId));
    if (wait) {
      try {
        await live.conversation.close();
      } catch (error) {
        failed(error);
      } finally {
        done();
      }
    } else {
      const ended = live.conversation.close().catch(failed);
      ending.add(ended);
      void ended.then(() => (ending.delete(ended), done()));
    }
    onLiveChange();
    return {};
  }

  /** The ids of a session's children. */
  const kidsOf = (parentId: string) => db.select({ id: sessions.id }).from(sessions).where(eq(sessions.parentSessionId, parentId)).all().map((kid) => kid.id);

  /** Readies a session and its children to be archived or deleted: refuses, before closing anything, an unknown one, one working or waiting for an approval, one with agent work running in the background and a child that does; then stops the background processes of the idle live ones and closes them.
   * An archive does not wait for the agent to end, which can take seconds (the person is watching the row go); a delete does, as its worktree cannot be removed under a running agent. */
  async function settle(sessionId: string, verb: 'archive' | 'delete') {
    notSwitching(sessionId);
    if (row(sessionId).state === 'preparing' || restoring.has(sessionId)) throw new ChatRefused('session.preparing', `This session is being prepared; wait for it to finish, then ${verb} it`, { action: verb });
    const family = [sessionId, ...kidsOf(sessionId)];
    if (family.some((id) => opening.has(id))) throw new ChatRefused('session.childStarting', `A provider run of this session is starting; try again in a moment, then ${verb} it`, { action: verb });
    const refuseAgentWork = (id: string) => {
      const waiting = lives.get(id)?.background.filter((task) => task.agentWork).length ?? 0;
      if (waiting > 0) {
        const tasks = waiting === 1 ? ['a background task', 'it'] : ['background tasks', 'them'];
        if (id === sessionId) throw new ChatRefused('session.tasksRunning', `This session is waiting for ${tasks[0]}; stop ${tasks[1]} first, then ${verb} it`, { count: waiting, action: verb });
        throw new ChatRefused('session.childTasksRunning', `A provider run of this session is waiting for ${tasks[0]}; stop ${tasks[1]} first, then ${verb} the session`, { count: waiting, action: verb });
      }
    };
    const refuseBusy = (id: string) => {
      const state = lives.get(id)?.state;
      if (state !== undefined && state !== 'idle') throw new ChatRefused(id === sessionId ? 'session.busy' : 'session.childBusy', `${id === sessionId ? 'This session' : 'A provider run of this session'} is ${state === 'working' ? 'working' : 'waiting for an approval'}; interrupt or close it first, then ${verb} ${id === sessionId ? 'it' : 'the session'}`, { state, action: verb });
    };
    for (const id of family) refuseAgentWork(id);
    for (const id of family) refuseBusy(id);
    for (const id of family) {
      const live = lives.get(id);
      if (live === undefined) continue;
      // only processes are left (agent work refused above): they are stopped before the close, and one that refuses does not stop the archive
      await Promise.all(live.background.map((task) => live.conversation.stopTask?.(task.id).catch((error) => log.error('stopping a background process failed', error))));
      // A request met the session while the processes stopped: a message, a turn the SDK opened, agent work, a switch or a resume. What came in wins and the session stays open; the processes already stopped are not restored.
      const now = lives.get(id);
      if (now === undefined) continue; // closed meanwhile, by a second archive or a close
      if (now !== live) throw new ChatRefused('session.resumedMeanwhile', 'This session was resumed meanwhile; close it first');
      notSwitching(id);
      try {
        refuseAgentWork(id);
        refuseBusy(id);
      } catch (error) {
        log.info('a session was not closed for its archive or delete: it took up work while its background processes stopped', { sessionId: id, verb });
        throw error;
      }
      await close({ sessionId: id }, { wait: verb === 'delete' });
      if (lives.has(id)) throw new ChatRefused('session.resumedMeanwhile', 'This session was resumed meanwhile; close it first'); // a resume that finished during the close
    }
  }

  /** How an agent starts, from its account as `providers.json` has it now: refuses, naming the account, one that is missing. */
  const launchOf = (chosen: ChatAgent) => {
    const { harness, command, launch, provider, env: accountEnv } = chatAccount(readAccounts(), chosen, env);
    const runner = runners[harness];
    if (runner === undefined) throw new ChatRefused('agent.noRunner', `This host has no chat runner for ${harness}`, { harness });
    return { chosen, harness, provider, runner: withLocal(runner, harness, provider, localModels), command, launch, env: accountEnv };
  };
  type Launch = ReturnType<typeof launchOf>;

  /** A fresh invocation for one conversation of a real session, with the MCP to hand its runner: none when the host has no endpoint. */
  const issueMcp = (sessionId: string, child = false) => {
    const invocationId = randomUUID();
    const url = mcp?.url();
    if (mcp === undefined || url === undefined) return { invocationId, args: undefined };
    return { invocationId, args: { serverName: MCP_SERVER_NAME, url, tools: mcp.tools, token: mcp.registry.issue({ sessionId, invocationId, capabilities: child ? ['read'] : ['read', 'act'] }) } };
  };
  const revoke = (invocationId: string) => mcp?.registry.revokeByInvocation(invocationId);

  async function openConversation({ chosen, runner, command, launch, env }: Launch, args: { folder: string; options: Record<string, string>; resume?: string; fork?: { nativeId: string; turnId: string }; child?: boolean; call?: boolean; probe?: boolean; mcp?: { serverName: string; url: string; token: string; tools?: string[] }; instructions?: string }) {
    // `args.instructions` is the handoff, when there is one; a probe sends no message, so it is told nothing
    const instructions = args.probe === true ? undefined : chatInstructions({ mcp: args.mcp !== undefined, child: args.child, call: args.call, user: ages().instructions, handoff: args.instructions });
    try {
      return await withFree(runner).open({ ...args, ...(instructions !== undefined && { instructions }), command, launch, env });
    } catch (error) {
      if (error instanceof ChatRefused) throw error;
      log.error('a chat runner failed to open', error);
      throw new ChatRefused('agent.startFailed', `${chosen.name} could not be started`, { agent: chosen.name });
    }
  }

  /**
   * Opens a session's conversation again: its own, by its native id, with the instructions a switch or a handoff left it. A fork with no conversation of its own
   * yet is forked at its turn, and when the provider cannot do that it goes on by handoff from then on, which a notice tells (ADR 0082).
   */
  async function reopen({ id, nativeId, forkPending, call }: typeof sessions.$inferSelect, launch: Launch, args: Parameters<typeof openConversation>[1]) {
    if (nativeId === null && forkPending !== null) {
      if (forkPending.nativeId !== null) {
        try {
          return await openConversation(launch, { ...args, call, fork: { nativeId: forkPending.nativeId, turnId: forkPending.turnId } });
        } catch (error) {
          if (error instanceof ChatRefused === false || error.code !== 'agent.forkFailed') throw error;
          log.warn('a conversation could not be forked, so its session goes on by handoff', { sessionId: id });
        }
      }
      store(id, { kind: 'notice', text: 'The agent could not fork this conversation, so it goes on from a selection of the earlier messages and can read the rest; reasoning and tool results did not carry over.', code: 'session.notice.forkedByHandoff', params: {} });
      updateRow(id, { forkPending: null });
    }
    const instructions = instructionsOf(id);
    return openConversation(launch, { ...args, call, ...(nativeId !== null && { resume: nativeId }), ...(instructions !== undefined && { instructions }) });
  }

  /**
   * Removes what is in `sessions/scratch` or `sessions/calls` and no row points at: a folder whose delete failed or was cut short by a crash. A link is unlinked, never followed; a failure is logged and the rest go on.
   * A row keeps an entry by its name, not by the full path, so a Carrier folder spelled another way on a later start (a link, another case) does not cost a live session its folder.
   * A plain file is left as it is, on purpose: the server makes only folders there.
   */
  const sweepOwnFolders = (root: string) => {
    let names: string[];
    try {
      names = readdirSync(root);
    } catch {
      return; // none was ever made
    }
    const kept = new Set(db.select({ folder: sessions.folder }).from(sessions).all().map((found) => basename(found.folder)));
    for (const name of names) {
      const path = join(root, name);
      if (kept.has(name)) continue;
      try {
        const found = lstatSync(path);
        if (found.isSymbolicLink()) unlinkSync(path);
        else if (found.isDirectory()) rmSync(path, { recursive: true, force: true });
      } catch (error) {
        log.error('a leftover session folder could not be removed', error, { path });
      }
    }
  };

  /** Removes the session with all its events and turns. A live idle session is closed first; a working or waiting one is refused. */
  async function deleteSession({ sessionId }: { sessionId: string }) {
    // marked before the first await, so a resume that comes in meanwhile is refused
    deleting.add(sessionId);
    try {
      // a fork reads its source's snapshot until it has its worktree and its agent, a Try again included
      if (db.select({ id: sessions.id }).from(sessions).where(and(eq(sessions.forkedFromSessionId, sessionId), isNotNull(sessions.plan))).get() !== undefined) throw new ChatRefused('session.fork.unprepared', 'A fork of this session is not prepared yet; wait for it to finish, or delete the fork, then delete this one');
      await settle(sessionId, 'delete');
      const { folder, scratch, call, workspaceKind, worktreeBranch, worktreeFrom, worktreeBase, worktreePath, draft: sessionDraft } = row(sessionId);
      const family = [...kidsOf(sessionId), sessionId]; // the children first: they reference the parent
      await Promise.all(family.map((id) => snapshotting.get(id))); // git is not removing a folder another git reads
      // The worktree goes first: one that cannot be removed stops the deletion and the session stays.
      if (workspaceKind === 'worktree') await deleteWorktree(git, { path: worktreePath!, branch: worktreeBranch!, from: worktreeFrom!, base: worktreeBase! });
      // the refs are the repository's, which outlives a worktree; a session that kept none runs no git
      const kept = db.selectDistinct({ id: chatTurns.sessionId }).from(chatTurns).where(and(inArray(chatTurns.sessionId, family), isNotNull(chatTurns.snapshot))).all();
      const started = db.select({ id: sessions.id }).from(sessions).where(and(inArray(sessions.id, family), isNotNull(sessions.startState))).all();
      for (const id of new Set([...kept, ...started].map((found) => found.id))) await deleteSnapshots(git, worktreeBase ?? folder, id);
      db.transaction((tx) => {
        tx.delete(chatEvents).where(inArray(chatEvents.sessionId, family)).run();
        tx.delete(chatTurns).where(inArray(chatTurns.sessionId, family)).run();
        for (const id of family) tx.delete(sessions).where(eq(sessions.id, id)).run();
      });
      elsewhere.forget(sessionId);
      if (sessionDraft?.files?.length) cleanupUnreferencedDraftFiles(sessionDraft.files);
      changes.sessionsChanged();
      for (const id of family) {
        try {
          rmSync(sessionFolder(id), { recursive: true, force: true }); // its attached files
        } catch (error) {
          log.error('the folder of a deleted session could not be removed', error, { sessionId: id });
        }
      }
      // a scratch session's folder goes with it and with whatever it holds, unsaved work too (ADR 0105); and so does a call's; only the one made for it, `sessions/scratch/<its id>` or `sessions/calls/<its id>`, whatever the row says
      const { scratch: scratchRoot, calls: callsRoot } = sessionsPlacesOf(carrierHome());
      if ((scratch && folder === join(scratchRoot, sessionId)) || (call && folder === join(callsRoot, sessionId))) {
        try {
          rmSync(folder, { recursive: true, force: true });
        } catch (error) {
          log.error('the own folder of a deleted session could not be removed', error, { sessionId });
        }
      }
    } finally {
      deleting.delete(sessionId);
      if (exists(sessionId) === false) told.delete(sessionId);
    }
    return {};
  }

  /** Records a message, starts its turn and hands it to the agent: the person's through `send`, and a child's first one, its task, from the host itself. */
  const deliver = (sessionId: string, live: Live, shown: string, text: string, invoked?: ChatCommand, { byPerson = false, wake, ...said }: { byPerson?: boolean; references?: Reference[]; from?: { sessionId: string; title: string }; requestId?: string; /** What is stored in place of the message: a wake is not the person's. */ wake?: Extract<ChatEvent, { kind: 'wake' }> | Extract<ChatEvent, { kind: 'wake' }>[] } = {}) => {
    live.cancelFollowUp?.(); // a message sent while only subagents run: the wait for a turn of the SDK's own must not flip the session idle under this one
    live.cancelFollowUp = undefined;
    live.turn = openTurn(byPerson);
    const hand = () => {
      for (const stored of Array.isArray(wake) ? wake : [wake]) {
        store(sessionId, stored ?? { kind: 'user', text: shown, ...(invoked !== undefined && { command: invoked.name }), ...said });
        if (stored === undefined) continue;
        db.update(sessions).set({ creatorWake: null }).where(and(eq(sessions.id, stored.session), or(eq(sessions.createdBySessionId, sessionId), eq(sessions.parentSessionId, sessionId)))).run(); // stored whole or not at all, and told once
        elsewhere.taken(sessionId, stored.session);
      }
      touch(sessionId, live, 'working');
      live.conversation.send(text, invoked);
    };
    try {
      // a message another session sent is rolled back whole when the agent does not take it, the id it would have taken included, so no client ever holds it and a retry with its requestId sends it again
      // the same for a wake: with no turn to follow, no wake stays stored, and the creator is told in a notice alone
      if (said.from === undefined && wake === undefined) hand();
      else db.transaction(hand);
    } catch (error) {
      log.error('a message could not be sent to the agent', error);
      live.turn = undefined;
      touch(sessionId, live, live.tasks.size > 0 ? 'working' : 'idle');
      throw new ChatRefused('session.deliveryFailed', 'The message could not be delivered to the agent');
    }
  };

  /** Makes a conversation the live one of a session. */
  const recordProcess = (sessionId: string, conversation: ChatConversation) => {
    const { pid = null, pgid = null, command = null } = conversation.process ?? {};
    db.update(sessions).set({ pid, pgid, command }).where(eq(sessions.id, sessionId)).run();
  };
  const attach = (sessionId: string, conversation: ChatConversation, invocationId: string, state: State = 'idle', { record = true }: { record?: boolean } = {}) => {
    const live: Live = { conversation, state, streaming: '', streamId: lastStreamId, approvals: new Map(), tasks: new Set(), background: [], invocationId };
    lives.set(sessionId, live);
    if (record) recordProcess(sessionId, conversation);
    conversation.onEvent((event) => {
      if (live.detached === true) return;
      try {
        onEvent(sessionId, live, event);
      } catch (error) {
        log.error('a chat event could not be handled', error);
      }
    });
    // An agent that ends on its own ends the turn that was running (error) and then the live session, as a close does.
    conversation.onEnd(() => {
      if (lives.get(sessionId) !== live) return;
      try {
        if (live.turn !== undefined) onEvent(sessionId, live, { kind: 'turn_end', outcome: 'error' }); // the adapter normally said so already
      } catch (error) {
        log.error('the end of a turn could not be recorded', error);
      }
      close({ sessionId }).catch((error) => log.error('dropping a session whose agent ended failed', error));
    });
    // A conversation without the MCP stays usable; the person is told.
    if (mcp !== undefined && (mcp.url() === undefined || conversation.mcpProblem !== undefined)) {
      store(sessionId, conversation.mcpProblem === undefined
        ? { kind: 'notice', text: "Carrier's own tools are not available in this session: the host could not start them.", code: 'session.notice.mcpNotStarted', params: {} }
        : { kind: 'notice', text: `The agent could not use Carrier's own tools (${conversation.mcpProblem}), so it works without them.`, code: 'session.notice.mcpNotUsed', params: { problem: conversation.mcpProblem } });
    }
    armIdle(sessionId, live);
    rowChanged(sessionId); // it is live now
    onLiveChange();
    if (state === 'idle') wakeCreatorSoon(sessionId); // a resumed creator takes the wakes it was owed
    return live;
  };

  /** The name the repository lists for the branch the plan picked. A repository the plan cloned lists its other branches as `origin/<name>`, while the draft read them from GitHub as plain names. */
  const listedAs = async (folder: string, { workspace }: Plan, branch: string) => {
    if (workspace.kind !== 'repo') return branch;
    const { branches } = await inspectFolder(git, folder);
    return branches.some((listed) => listed.name === branch) ? branch : `origin/${branch}`;
  };

  /**
   * The `fetch` step of a plan that cuts a worktree from the remote branch of a folder the person already had, ahead of the `worktree` step (ADR 0037): it runs
   * only when `origin/<branch>` is on disk and the last fetch is older than the freshness window. Answers where the worktree starts: `remote`, or `local` when
   * the fetch failed, timed out or took `origin/<branch>` away and the local branch exists. That fetch ends as done and a `notice` says why, so the send goes on.
   */
  async function refresh(sessionId: string, folder: string, branch: string, signal: AbortSignal): Promise<'remote' | 'local'> {
    const remote = `origin/${branch}`;
    const before = await inspectFolder(git, folder).catch(() => undefined); // a folder git cannot read is refused by the worktree step, in words
    if (before === undefined) return 'remote';
    const fresh = before.fetchedAt !== null && clock.now() - before.fetchedAt < FETCH_FRESH_MS;
    if (branch.startsWith('origin/') || before.branches.some((listed) => listed.name === remote) === false || fresh) return 'remote';
    stepEvent(sessionId, 'fetch', 'running');
    let why: Reason;
    let known = true; // whether `origin/<branch>` is still there to count against
    try {
      const after = await fetchFolder(git, folder, { signal });
      stepEvent(sessionId, 'fetch', 'done');
      if (after.branches.some((listed) => listed.name === remote)) return 'remote';
      why = { code: 'session.fetch.remoteGone', words: `${remote} is no longer on origin`, params: { remote } };
      known = false;
    } catch (error) {
      if (signal.aborted) return 'remote'; // the person left: the preparation ends at the next check, with no fallback to record
      if (error instanceof ChatRefused === false) log.error('fetching for a new worktree failed', error);
      stepEvent(sessionId, 'fetch', 'done');
      why = refusalOr(error, { code: 'session.fetch.failed', words: 'The fetch of origin failed', params: {} });
    }
    if (before.branches.some((listed) => listed.name === branch && listed.remote === false) === false) {
      if (known) store(sessionId, { kind: 'notice', text: `${why.words}, so this worktree started from the copy of ${remote} the last fetch left.`, code: 'session.notice.startedFromFetched', params: { remote, reason: why.words, reasonCode: why.code } });
      return 'remote';
    }
    const counted = known ? await git.run(folder, ['rev-list', '--count', `refs/heads/${branch}..refs/remotes/${remote}`]) : undefined;
    const behind = counted?.ok === true ? Number.parseInt(counted.out, 10) : 0;
    store(sessionId, { kind: 'notice', text: `${why.words}, so this worktree started from the local branch ${branch}${behind > 0 ? `, which is ${behind} ${behind === 1 ? 'commit' : 'commits'} behind ${remote}` : ''}.`, code: 'session.notice.startedFromLocal', params: { branch, remote, behind, reason: why.words, reasonCode: why.code } });
    return 'local';
  }

  /**
   * The `worktree` or `checkout` step of a plan, when it has one: the folder the agent runs in, or undefined once the step failed and was recorded.
   * A worktree already recorded on the session is the one made before, so it is reused and not made twice; so is a checkout already done.
   */
  async function arrange(sessionId: string, folder: string, plan: Plan, signal: AbortSignal): Promise<string | undefined> {
    const { worktree, branch } = plan;
    if (worktree === undefined && branch === undefined) return folder;
    const step = worktree === undefined ? 'checkout' : 'worktree';
    const recorded = row(sessionId);
    if (recorded.workspaceKind === 'worktree') return recorded.worktreePath!;
    if (step === 'checkout' && lastStatus(sessionId, step) === 'done') return folder; // a retry does not switch the branch again
    let startFrom = worktree?.startFrom ?? ages().worktreeStart ?? 'remote';
    if (worktree !== undefined && branch !== undefined && startFrom === 'remote' && plan.workspace.kind === 'folder') startFrom = await refresh(sessionId, folder, branch, signal); // its `fetch` step comes before the `worktree` one
    if (signal.aborted) return undefined;
    stepEvent(sessionId, step, 'running');
    try {
      if (worktree !== undefined) {
        if (branch === undefined) throw new ChatRefused('worktree.branchMissing', 'A worktree needs the branch it starts from');
        // an empty name is the host's to generate
        const made = await exclusive(async () => createWorktree(git, folder, { from: await listedAs(folder, plan, branch), startFrom, ...(worktree.name !== undefined && worktree.name !== '' && { name: worktree.name }) }, signal));
        updateRow(sessionId, { folder: made.path, workspaceKind: 'worktree', worktreeBranch: made.branch, worktreeFrom: made.from, worktreeBase: made.base, worktreePath: made.path });
        stepEvent(sessionId, step, 'done');
        return made.path;
      }
      await checkout(git, folder, await listedAs(folder, plan, branch!));
      stepEvent(sessionId, step, 'done');
      return folder;
    } catch (error) {
      if (error instanceof ChatRefused === false) log.error(`preparing a session failed at ${step}`, error);
      failStep(sessionId, step, refusalOr(error, { code: 'session.step.couldNotBeDone', words: `The ${step} could not be done`, params: { step } }));
    }
  }

  /**
   * The folder of a scratch session (ADR 0105), made in the preparation and not before: empty, with no git, and its own, since its name is the session's id.
   * It is no step of the preparation (it takes no time worth showing); a folder an earlier try made is the one a retry goes on in. False once it could not be made and the failure was recorded.
   */
  async function makeScratchFolder(sessionId: string, folder: string): Promise<boolean> {
    try {
      await mkdir(folder, { recursive: true });
      return true;
    } catch (error) {
      log.error('preparing a session failed at its scratch folder', error);
      failStep(sessionId, 'project', { code: 'session.step.scratchFolderNotMade', words: 'The scratch folder could not be made', params: {} });
      return false;
    }
  }

  /** The `project` step of a plan: makes the folder with `git init` and records it as the session's. False once the step failed and was recorded. A project already made by an earlier try is reused. */
  async function makeNewProject(sessionId: string, name: string): Promise<boolean> {
    if (lastStatus(sessionId, 'project') === 'done') return true;
    stepEvent(sessionId, 'project', 'running');
    try {
      const { folder } = await createProject(git, name);
      updateRow(sessionId, { folder });
      stepEvent(sessionId, 'project', 'done');
      return true;
    } catch (error) {
      if (error instanceof ChatRefused === false) log.error('preparing a session failed at project', error);
      failStep(sessionId, 'project', refusalOr(error, { code: 'session.step.projectNotMade', words: 'The project could not be made', params: {} }));
      return false;
    }
  }

  /**
   * The `clone` step of a plan for a repository, or `fetch` when it is already in the projects folder; answers the folder, or undefined once the step failed and was recorded.
   * A repository that is a project already, at whatever folder (added after the plan was made), is fetched there and not cloned a second time (ADR 0063).
   * A clone or a fetch already done by an earlier try is reused.
   */
  async function bring(sessionId: string, repo: string, signal: AbortSignal): Promise<string | undefined> {
    const file = readProjectsFile();
    const existing = file.ok ? await projectOfRepository(git, repo, file.projects) : undefined;
    const folder = existing ?? projects.repoFolder(repo);
    if (lastStatus(sessionId, 'clone') === 'done' || lastStatus(sessionId, 'fetch') === 'done') return folder;
    const step = existing === undefined ? projects.stepOf(repo) : 'fetch';
    stepEvent(sessionId, step, 'running');
    try {
      await projects.cloneRepo({ repo, folder }, signal, (line) => void (progress.set(sessionId, line), changes.sessionChanged(sessionId)));
      stepEvent(sessionId, step, 'done');
      return folder;
    } catch (error) {
      if (error instanceof ChatRefused === false) log.error(`preparing a session failed at ${step}`, error);
      failStep(sessionId, step, refusalOr(error, { code: 'session.step.couldNotBeDone', words: `The ${step} could not be done`, params: { step } }));
      return undefined;
    } finally {
      progress.delete(sessionId);
    }
  }

  /**
   * Once a preparation has succeeded, the folder is a project in `projects.json` (ADR 0063, 0018): `created` for a new project, `cloned` when the clone step ran in this
   * preparation (a retry counts the one an earlier try did) and `added` for a folder that was only fetched or that the person chose. A folder that is a project already is left
   * as it is. A folder that cannot be written, or that cannot be a project (a worktree linked to another project, Carrier's own state, logs and worktrees folders: `checkProjectFolder`),
   * is told in a notice, since the session itself went well and ran there all the same.
   */
  async function register(sessionId: string, plan: Plan, folder: string) {
    const origin = plan.workspace.kind === newProjectKind ? 'created' : lastStatus(sessionId, 'clone') === 'done' ? 'cloned' : 'added';
    try {
      checkProjectFolder(folder, carrierHome());
      const listed = readProjectsFile();
      if (listed.ok) await checkWorktreeClash(git, folder, listed.projects);
      const written = updateProjectsFile((current) => (current.some((entry) => samePath(entry.path, folder)) ? current : [...current, { path: folder, origin }]));
      if (written.ok === false) throw new ChatRefused('project.fileInvalid', `projects.json ${written.errors[0]!.path} ${written.errors[0]!.message}`, { path: written.errors[0]!.path, problem: written.errors[0]!.message });
      changes.projectsChanged();
    } catch (error) {
      if (error instanceof ChatRefused === false) log.error('registering the project of a session failed', error, { folder });
      const why = refusalOr(error, { code: 'project.fileNotWritten', words: 'projects.json could not be written', params: {} });
      store(sessionId, { kind: 'notice', text: `${basename(folder)} was not added to your projects: ${why.words}.`, code: 'session.notice.projectNotAdded', params: { folder: basename(folder), reason: why.words, reasonCode: why.code } });
    }
  }

  /**
   * The `action` steps of a preparation at one moment (ADR 0039): the project's actions that are on for `when`, in the listed order, each a step of its own run through
   * `sh -c` in `folder` with the host's environment plus `CARRIER_PROJECT` (the project's base folder) and `CARRIER_FOLDER`. The project is the entry of `projects.json` whose
   * path is `base`, read once for the preparation (`file`); with no action on there is no step. One that finished in an earlier try is skipped, so Try again repeats from the one that stopped.
   * A failure that warns leaves its step done with a notice, one that stops fails the step. False once the preparation must not go on (a stop, or the person left).
   * ponytail: two actions of one moment with the same name count as one in a retry and in the app's list; the app's page can refuse a repeated name when that bites.
   */
  async function runActions(sessionId: string, file: ReturnType<typeof readProjectsFile>, base: string, when: ActionWhen, folder: string, signal: AbortSignal, after = 0): Promise<boolean> {
    if (file.ok === false) {
      // a notice once a preparation: the file's problem, and that an action that would have run did not
      if (told.has(sessionId) === false) store(sessionId, { kind: 'notice', text: `This project's actions did not run: projects.json ${file.errors[0]!.path} ${file.errors[0]!.message}.`, code: 'session.notice.actionsNotRun', params: { path: file.errors[0]!.path, problem: file.errors[0]!.message } });
      told.add(sessionId);
      return true;
    }
    const same = (path: string) => real(expandHome(path)) === real(base);
    const todo = (file.projects.find((entry) => same(entry.path))?.actions ?? []).filter((action) => action.when === when && action.on !== false);
    for (const action of todo) {
      const label = { action: clean(action.name, chatCaps.title), when };
      const finished = db.select().from(chatEvents).where(and(eq(chatEvents.sessionId, sessionId), eq(chatEvents.kind, 'step'))).orderBy(desc(chatEvents.id)).all().find((event) => event.id > after && event.data.step === 'action' && event.data.action === label.action && event.data.when === when);
      if (finished?.data.status === 'done') continue;
      stepEvent(sessionId, 'action', 'running', undefined, label);
      const result = await shell.run(folder, action.command, { env: { ...env, CARRIER_PROJECT: base, CARRIER_FOLDER: folder }, signal, onProgress: (line) => void (progress.set(sessionId, clean(line, chatCaps.preview)), changes.sessionChanged(sessionId)) });
      progress.delete(sessionId);
      if (result.ok) {
        stepEvent(sessionId, 'action', 'done', undefined, label);
        continue;
      }
      if (signal.aborted) return false; // the person left: the session goes with its steps
      const end = redact(result.output).trim().slice(-chatCaps.error);
      const words = `${label.action} failed${result.code === null ? '' : ` with exit code ${result.code}`}${end === '' ? '' : `: ${end}`}`;
      const why: Reason = result.code === null
        ? { code: 'session.action.failed', words, params: { action: label.action, output: end } }
        : { code: 'session.action.failedWithCode', words, params: { action: label.action, exitCode: result.code, output: end } };
      if (action.onFail === 'stop') {
        failStep(sessionId, 'action', why, label);
        return false;
      }
      stepEvent(sessionId, 'action', 'done', undefined, label);
      store(sessionId, { kind: 'notice', text: `${why.words}. The session went on without it.`, code: 'session.notice.actionWentOn', params: { reason: why.words, reasonCode: why.code } });
    }
    return true;
  }

  /** The steps of a plan, in the background: it never throws, a failure is recorded as a step that failed. */
  async function prepare(sessionId: string, launch: Launch, target: string, plan: Plan, signal: AbortSignal) {
    try {
      let base = target;
      if (plan.workspace.kind === scratchKind && (await makeScratchFolder(sessionId, base)) === false) return;
      if (plan.workspace.kind === newProjectKind && (await makeNewProject(sessionId, plan.workspace.name)) === false) return;
      if (plan.workspace.kind === 'repo') {
        const brought = await bring(sessionId, plan.workspace.repo, signal);
        if (brought === undefined) return;
        if (brought !== base) updateRow(sessionId, { folder: (base = brought) }); // the repository was a project already, elsewhere
      }
      const file = readProjectsFile(); // at each preparation, so a change is for the next one
      if (lastStatus(sessionId, 'clone') === 'done' && (await runActions(sessionId, file, base, 'afterClone', base, signal)) === false) return;
      const folder = await arrange(sessionId, plan.workspace.kind === newProjectKind ? row(sessionId).folder : base, plan, signal);
      if (folder === undefined || signal.aborted) return;
      if ((plan.worktree !== undefined || plan.branch !== undefined) && (await runActions(sessionId, file, base, 'newWorktree', folder, signal)) === false) return;
      // before the agent starts, after the project's actions: what they made is not a change of the session
      if (needsStart(sessionId, folder)) {
        await takeStart(sessionId, folder);
        if (signal.aborted) return;
      }
      stepEvent(sessionId, 'agent', 'running');
      const { chosen } = launch;
      const options = { [ACCESS]: FREE, ...(chosen.model && { model: chosen.model }), ...chosen.options, ...currentOptions(plan.options ?? {}) };
      let conversation: ChatConversation | undefined;
      const issued = issueMcp(sessionId);
      try {
        conversation = await openConversation(launch, { folder, options, call: plan.call !== undefined, mcp: issued.args });
        for (const [id, value] of Object.entries(options)) checkOption(conversation.options, id, value);
      } catch (error) {
        revoke(issued.invocationId);
        await conversation?.close().catch((closing) => log.error('closing a refused conversation failed', closing));
        if (error instanceof ChatRefused === false) log.error('preparing a session failed at the agent', error);
        return failStep(sessionId, 'agent', refusalOr(error, { code: 'session.step.agentNotStarted', words: 'The agent could not be started', params: {} }));
      }
      if (signal.aborted) {
        revoke(issued.invocationId);
        return void (await conversation.close().catch((closing) => log.error('closing the agent of a cancelled preparation failed', closing)));
      }
      stepEvent(sessionId, 'agent', 'done');
      // what was chosen for the session is the session's: the row holds it, so a wake opens the agent as it was and not on its defaults
      db.update(sessions).set({ options }).where(eq(sessions.id, sessionId)).run();
      const live = attach(sessionId, conversation, issued.invocationId, 'preparing');
      stepEvent(sessionId, 'message', 'running');
      live.awaitingAnswer = true;
      const creator = creatorOf(sessionId);
      live.turn = openTurn(creator === undefined);
      // a call starts with no message, and a retry sends the same one again, which the conversation already shows
      if (plan.text !== '' && db.select({ id: chatEvents.id }).from(chatEvents).where(and(eq(chatEvents.sessionId, sessionId), eq(chatEvents.kind, 'user'))).limit(1).get() === undefined) store(sessionId, { kind: 'user', text: plan.text, ...(plan.references !== undefined && { references: plan.references }), ...(creator !== undefined && { from: { sessionId: creator.sessionId, title: creator.title, ...('serverId' in creator && { serverId: creator.serverId }) } }) });
      try {
        const worded = wordsFor(plan.text, plan.references ?? [], titleNow);
        const context = creator !== undefined ? contextOf(creator) : plan.call !== undefined ? callStart(plan.call, plan.references ?? []) : whereIs(sessionId, plan.device);
        conversation.send(withContext(worded, context));
        if (context?.kind === 'device') toldWhere(sessionId, plan.device);
        if (plan.workspace.kind !== scratchKind) await register(sessionId, plan, base); // a scratch folder is never a project (ADR 0105)
      } catch (error) {
        log.error('the first message could not be sent to the agent', error);
        live.awaitingAnswer = false;
        live.turn = undefined;
        live.state = 'idle';
        failStep(sessionId, 'message', { code: 'session.step.messageNotDelivered', words: 'The message could not be delivered to the agent', params: {} });
        await close({ sessionId });
      }
    } catch (error) {
      log.error('preparing a session failed', error);
    } finally {
      preparing.delete(sessionId);
      told.delete(sessionId);
      onLiveChange();
    }
  }

  /**
   * The options `newSession` of `sessions.json` (`defaults`) gives a session of `agent` under what was chosen for it (`given`): its model and reasoning when it is the agent the file names, and the access options for any agent;
   * each only when the agent lists that value (a stale default is dropped, never refused, and an access becomes asking).
   */
  const startOptions = async (agent: string, defaults: Partial<NewSessionDefaults> | undefined, given: Record<string, string> | undefined): Promise<Record<string, string>> => {
    const wanted: Record<string, string> = { ...currentOptions(defaults?.access ?? {}), ...(defaults?.agent === agent && { model: defaults.model ?? '', effort: defaults.effort ?? '' }), ...(given?.model !== undefined && { model: given.model }) };
    for (const [id, value] of Object.entries(wanted)) if (value === '') delete wanted[id];
    let offered: ChatOption[] = [];
    if (Object.keys(wanted).length > 0) {
      try {
        offered = (await offerOf({ agent })).options;
      } catch (error) {
        log.error(`listing what the agent ${agent} offers failed, so the defaults for a new session are left out`, error);
      }
    }
    const lists = (id: string, value: string) => offered.find((option) => option.id === id)?.values.some((candidate) => candidate.id === value) === true;
    // a local model whose server is off stays, so the session is refused and its first message never goes to the cloud instead
    // a model's own reasoning levels, when it lists them, are the ones its effort is checked against
    const levels = (value: string) => offered.find((option) => option.id === 'model')?.values.find((candidate) => candidate.id === wanted.model)?.efforts?.includes(value);
    const options = Object.fromEntries(Object.entries(wanted).filter(([id, value]) => (id === 'effort' ? (levels(value) ?? lists(id, value)) : lists(id, value) || (id === 'model' && localModel(value) !== undefined))));
    // an access this agent lacks, or could not say it has, is asking: with none the session would start free
    const asks = wanted[ACCESS] !== undefined && wanted[ACCESS] !== FREE && options[ACCESS] === undefined;
    return { ...options, ...(asks && { [ACCESS]: 'default' }), ...given };
  };

  /**
   * What a start that names no agent opens with (ADR 0080, step 4): the agent `newSession` of `sessions.json` names when this host lists it and its program is found, else the first agent whose program is found, else the first;
   * with the options the file gives it (`startOptions`), under what the client gave.
   * A start that names an agent is as the client asked and takes nothing from the file.
   */
  const startingWith = async (named: string | undefined, given: Record<string, string> | undefined): Promise<{ agent: string; options: Record<string, string> | undefined }> => {
    if (named !== undefined) return { agent: named, options: given };
    const defaults = ages().newSession;
    const known = listAgents();
    const agent = (known.find((candidate) => candidate.name === defaults?.agent && candidate.found) ?? known.find((candidate) => candidate.found) ?? known[0])?.name;
    if (agent === undefined) throw new ChatRefused('agent.none', 'This host has no chat agents, so a session that names none cannot start');
    return { agent, options: await startOptions(agent, defaults, given) };
  };

  /** What a plan needs to run, refusing in words one that cannot. A project's or a repository's folder is the one it will be made or cloned at, and a scratch session's is `sessions/scratch/<its id>`, a call's `sessions/calls/<its id>`. */
  const targetOf = (plan: Plan, sessionId: string) => {
    const chosen = listed().find((candidate) => candidate.name === plan.agent);
    if (chosen === undefined) throw new ChatRefused('agent.unknown', `There is no chat agent named "${plan.agent}"`, { agent: plan.agent });
    return { launch: launchOf(chosen), folder: plan.workspace.kind === newProjectKind ? projectFolder(plan.workspace.name) : plan.workspace.kind === 'repo' ? projects.repoFolder(plan.workspace.repo) : plan.workspace.kind === scratchKind ? join(sessionsPlacesOf(carrierHome())[plan.call ? 'calls' : 'scratch'], sessionId) : checkNewSessionFolder(plan.workspace.folder, carrierHome()) };
  };
  /** Runs the steps of a plan in the background. */
  const begin = (sessionId: string, { launch, folder }: ReturnType<typeof targetOf>, plan: Plan) => {
    const running = { abort: new AbortController(), done: Promise.resolve() };
    preparing.set(sessionId, running);
    running.done = prepare(sessionId, launch, folder, plan, running.abort.signal);
  };

  /**
   * The steps of a fork, in the background: `worktree` (cut from the snapshot's `HEAD`), `restore`, the project's `newWorktree` actions and `agent`; one with no snapshot
   * has the last alone. It never throws, a failure is recorded as a step that failed, and Try again skips what finished.
   */
  async function prepareFork(sessionId: string, launch: Launch, { fork }: ForkPlan, signal: AbortSignal) {
    try {
      let folder = row(sessionId).folder;
      if (fork.snapshot !== null) {
        const made = await forkWorktree(sessionId, fork, signal);
        if (made === undefined || signal.aborted) return;
        folder = made;
        if (lastStatus(sessionId, 'restore') !== 'done') {
          stepEvent(sessionId, 'restore', 'running');
          try {
            await restoreSnapshot(git, folder, fork.snapshot);
          } catch (error) {
            log.error('preparing a fork failed at restore', error, { sessionId });
            return failStep(sessionId, 'restore', { code: 'session.step.couldNotBeDone', words: 'The restore could not be done', params: { step: 'restore' } });
          }
          for (const path of fork.leftOut) {
            const file = clean(path, chatCaps.arg);
            store(sessionId, { kind: 'notice', text: `${file} was untracked and over 10 MB, so this fork does not have it.`, code: 'session.notice.forkLeftOut', params: { file } });
          }
          stepEvent(sessionId, 'restore', 'done');
        }
        if (signal.aborted || (await runActions(sessionId, readProjectsFile(), fork.base, 'newWorktree', folder, signal)) === false) return;
      }
      stepEvent(sessionId, 'agent', 'running');
      const current = row(sessionId);
      const issued = issueMcp(sessionId);
      let conversation: ChatConversation;
      try {
        conversation = await reopen(current, launch, { folder: checkFolder(folder, carrierHome()), options: current.options ?? {}, mcp: issued.args });
      } catch (error) {
        revoke(issued.invocationId);
        if (error instanceof ChatRefused === false) log.error('preparing a fork failed at the agent', error);
        return failStep(sessionId, 'agent', refusalOr(error, { code: 'session.step.agentNotStarted', words: 'The agent could not be started', params: {} }));
      }
      if (signal.aborted) {
        revoke(issued.invocationId);
        return void (await conversation.close().catch((closing) => log.error('closing the agent of a cancelled preparation failed', closing)));
      }
      stepEvent(sessionId, 'agent', 'done');
      updateRow(sessionId, { plan: null, state: 'idle', lastActiveAt: clock.now(), ...nativeIdOf(conversation) });
      attach(sessionId, conversation, issued.invocationId);
    } catch (error) {
      log.error('preparing a fork failed', error);
    } finally {
      preparing.delete(sessionId);
      told.delete(sessionId);
      onLiveChange();
    }
  }

  /** The `worktree` step of a fork: the one made by an earlier try, else a new one on the `HEAD` of the snapshot. Undefined once the step failed and was recorded. */
  async function forkWorktree(sessionId: string, { snapshot, base, from }: ForkPlan['fork'], signal: AbortSignal): Promise<string | undefined> {
    const recorded = row(sessionId);
    if (recorded.workspaceKind === 'worktree') return recorded.worktreePath!;
    stepEvent(sessionId, 'worktree', 'running');
    try {
      const made = await exclusive(async () => createWorktree(git, checkFolder(base, carrierHome()), { ...(from !== undefined && { from }), at: `${snapshot}^` }, signal));
      updateRow(sessionId, { folder: made.path, workspaceKind: 'worktree', worktreeBranch: made.branch, worktreeFrom: made.from, worktreeBase: made.base, worktreePath: made.path });
      stepEvent(sessionId, 'worktree', 'done');
      return made.path;
    } catch (error) {
      if (error instanceof ChatRefused === false) log.error('preparing a fork failed at worktree', error);
      failStep(sessionId, 'worktree', refusalOr(error, { code: 'session.step.couldNotBeDone', words: 'The worktree could not be done', params: { step: 'worktree' } }));
    }
  }

  const beginFork = (sessionId: string, launch: Launch, plan: ForkPlan) => {
    const running = { abort: new AbortController(), done: Promise.resolve() };
    preparing.set(sessionId, running);
    running.done = prepareFork(sessionId, launch, plan, running.abort.signal);
  };

  /** What each agent offered when it was last asked (a draft lists the models before a session exists), kept ten minutes, and only while the revision of the offers is the one it was asked under. */
  const offered = new Map<string, { at: number; rev: string; offer: Promise<{ options: ChatOption[]; commands: ChatCommand[] }> }>();

  /**
   * The options and the commands an agent offers, with the values it would start with, before any session exists: it starts the agent in a folder of
   * nobody's, reads what it lists and ends it. Kept ten minutes, and a failure is not kept.
   */
  const offerOf = async ({ agent }: { agent: string }) => {
    const chosen = listed().find((candidate) => candidate.name === agent);
    if (chosen === undefined) throw new ChatRefused('agent.unknown', `There is no chat agent named "${agent}"`, { agent });
    const launch = launchOf(chosen);
    // asked each time, not kept: a server is started and stopped at any moment
    const withLocals = async (offer: { options: ChatOption[]; commands: ChatCommand[] }) => ({ ...offer, options: await withLocalModels(offer.options, launch.harness, launch.provider, localModels) });
    const known = offered.get(agent);
    const rev = offersRev();
    if (known !== undefined && known.rev === rev && clock.now() - known.at < 10 * 60_000) return withLocals(await known.offer);
    const offer = (async () => {
      const conversation = await openConversation(launch, { folder: tmpdir(), probe: true, options: { [ACCESS]: FREE, ...(chosen.model && { model: chosen.model }), ...chosen.options } });
      try {
        return { options: [...conversation.options], commands: [...conversation.commands] };
      } finally {
        await conversation.close().catch((error) => log.error('closing the agent that listed its options failed', error));
      }
    })();
    offered.set(agent, { at: clock.now(), rev, offer });
    try {
      return withLocals(await offer);
    } catch (error) {
      offered.delete(agent);
      throw error;
    }
  };

  /** What the agent's harness lists for an option, from the option probe; `unlisted` is thrown when it cannot be asked. */
  const valuesOf = async (agent: string, option: string, unlisted: () => ChatRefused) => {
    const { options } = await offerOf({ agent }).catch((error) => {
      log.error(`listing the options of the agent ${agent} failed`, error);
      throw unlisted();
    });
    return options.find((candidate) => candidate.id === option)?.values.map((value) => value.id);
  };

  /** Refuses in words a model that the agent's harness does not list: both harnesses accept an unknown one when they open and fail on the first turn, so the check is against the option probe's list. */
  const checkModel = async (agent: string, model: string) => {
    const listedModels = await valuesOf(agent, 'model', () => new ChatRefused('agent.modelsUnlisted', `The models of the agent "${agent}" could not be listed, so "${model}" cannot be checked`, { agent, model }));
    if (listedModels?.includes(model) !== true) {
      const offers = listedModels?.join(', ') || 'none';
      throw new ChatRefused('agent.modelUnknown', `"${model}" is not a model of the agent "${agent}"; it lists: ${offers}`, { agent, model, offers });
    }
  };

  /** As `checkModel`, for a reasoning effort. */
  const checkEffort = async (agent: string, effort: string) => {
    const listedEfforts = await valuesOf(agent, 'effort', () => new ChatRefused('agent.effortsUnlisted', `The reasoning efforts of the agent "${agent}" could not be listed, so "${effort}" cannot be checked`, { agent, effort }));
    if (listedEfforts?.includes(effort) !== true) {
      const offers = listedEfforts?.join(', ') || 'none';
      throw new ChatRefused('agent.effortUnknown', `"${effort}" is not a reasoning effort of the agent "${agent}"; it lists: ${offers}`, { agent, effort, offers });
    }
  };

  /** Each agent with its account's harness and whether that account's binary is found; one whose account is missing is not found, and `unknown` for its harness when it has none. */
  const listAgents = (providers: Providers = readAccounts()) => {
    return listed().map((chosen) => {
      try {
        const { harness, command } = chatAccount(providers, chosen);
        return { name: chosen.name, harness, account: chosen.account, model: chosen.model, effort: chosen.options?.effort, found: binaryFound(command ?? harness) };
      } catch (error) {
        if (error instanceof ChatRefused === false) throw error;
        return { name: chosen.name, harness: providers[chosen.account]?.harness ?? 'unknown', account: chosen.account, model: chosen.model, effort: chosen.options?.effort, found: false };
      }
    });
  };

  /**
   * What the host offers now, for a client to keep (`offers`, [ADR 0079](../../docs/adr/server/0079-a-host-says-its-own-models-and-accounts.md)): the agents as `agents` answers them, the accounts with the name and look each has, and the revision of both.
   * It launches no agent. A `providers.json` that does not match is refused as `agents` refuses it.
   */
  const offers = (): OffersReply => {
    const accounts = readAccounts();
    return { rev: digestOf(accounts), scratch: true, keepBackground: true, steer: true, allowedHosts: true, createSession: true, agents: listAgents(accounts), accounts: accountsOffered(accounts, accountFound) };
  };

  /** Whether an account's binary is there: its own `command`, else its harness's on the PATH. */
  const accountFound = ({ command, harness }: Providers[string]) => binaryFound(command ?? harness);

  /** What decides the offers, digested: the agents the host chose, the accounts whole, whether each binary is found and that the host has scratch sessions. */
  const digestOf = (providers: Providers) => offersDigest({ chosen: listed(), accounts: providers, agents: listAgents(providers), found: Object.fromEntries(Object.entries(providers).map(([name, account]) => [name, accountFound(account)])) });

  /** The revision `offers` answers, and one for a wrong `providers.json` (why it is wrong), so fixing the file changes it. Never throws: the change hub asks it after a write. */
  const offersRev = (): string => {
    const read = readProvidersFile();
    if (read.ok === false) return contentRevision({ invalid: read.errors });
    try {
      return digestOf(read.providers);
    } catch (error) {
      log.error('the revision of the offers could not be worked out', error);
      return contentRevision({ unreadable: error instanceof Error ? error.message : String(error) });
    }
  };

  /** The models each harness without a chat adapter listed when it was last asked, kept ten minutes and only while the revision of the offers is the one it was asked under; a failure is not kept. */
  const modelsKept = new Map<HarnessModelsHarness, { at: number; rev: string; models: Promise<HarnessModelsReply> }>();

  /**
   * The models of a harness as a role names them (`harnessModels`, [ADR 0079](../../docs/adr/server/0079-a-host-says-its-own-models-and-accounts.md) and [ADR 0084](../../docs/adr/server/0084-the-models-of-antigravity-that-a-role-names-come-from-the-host-even-now-that-the-chat-serves-antigravity.md)), from its own CLI run here with the binary of the first account of that harness whose binary is found and the
   * environment the host runs chats with. Answers from what it kept for this revision; refuses with a code when no account can run, the CLI fails or does not answer in time, or it lists no model.
   */
  const harnessModels = async ({ harness }: { harness: HarnessModelsHarness }): Promise<HarnessModelsReply> => {
    const providers = readAccounts();
    const rev = digestOf(providers);
    const known = modelsKept.get(harness);
    if (known !== undefined && known.rev === rev && clock.now() - known.at < 10 * 60_000) return await known.models;
    const account = Object.values(providers).find((candidate) => candidate.harness === harness && accountFound(candidate));
    if (account === undefined) throw new ChatRefused('models.noAccount', `No account of ${harness} on this host has its program`, { harness });
    const models = (async () => {
      try {
        const listed = parseAgyModels(await runModels(resolveAgentBinary(harness, account.command, env), env, modelsTimeoutMs));
        if (listed.length === 0) throw new ModelsRunFailed('failed', 'the CLI listed no model');
        return { harness, models: listed };
      } catch (error) {
        if (error instanceof ModelsRunFailed) log.warn(`listing the models of ${harness} failed`, { reason: error.message });
        else log.error(`listing the models of ${harness} failed`, error);
        const timedOut = error instanceof ModelsRunFailed && error.reason === 'timeout';
        throw new ChatRefused(timedOut ? 'models.timedOut' : 'models.failed', `The models of ${harness} could not be listed${timedOut ? ': its program did not answer in time' : ''}`, { harness });
      }
    })();
    modelsKept.set(harness, { at: clock.now(), rev, models });
    try {
      return await models;
    } catch (error) {
      if (modelsKept.get(harness)?.models === models) modelsKept.delete(harness);
      throw error;
    }
  };

  /** Takes a child that never ran out: its events, its turns and its row. */
  const discard = (sessionId: string) => {
    const parent = db.select({ id: sessions.parentSessionId }).from(sessions).where(eq(sessions.id, sessionId)).get()?.id;
    db.transaction((tx) => {
      tx.delete(chatEvents).where(eq(chatEvents.sessionId, sessionId)).run();
      tx.delete(chatTurns).where(eq(chatTurns.sessionId, sessionId)).run();
      tx.delete(sessions).where(eq(sessions.id, sessionId)).run();
    });
    changes.sessionsChanged();
    if (parent != null) changes.sessionChanged(parent);
  };

  /** The options and level a child of `chosen` would have under `parentId` now, undefined when the parent is off the scale. */
  const childPlan = (parentId: string, chosen: ChatAgent, harness: string) => {
    const parent = row(parentId);
    const parentLevel = isScaleHarness(parent.harness) ? levelOf(parent.harness, optionsOf(parentId, parent.options)) : undefined;
    return parentLevel === undefined || !isScaleHarness(harness) ? undefined : childOptions(harness, { ...(chosen.model && { model: chosen.model }), ...chosen.options }, parentLevel);
  };

  /** Why a session may not delegate now, in words (its options as they are now, so a change of mode counts). */
  const delegationReasonOf = (sessionId: string): Reason | undefined => {
    if (!exists(sessionId)) return { code: 'session.gone', words: 'This session no longer exists' };
    const found = row(sessionId);
    if (found.parentSessionId !== null) return { code: 'session.child.cannotDelegate', words: 'A provider run cannot start provider runs of its own' };
    const live = lives.get(sessionId);
    // Codex lists the MCP tools while it is still opening, before its version can be read here: offer them then, and let the call, made only once it is live, decide
    const version = live === undefined ? CODEX_DELEGATION_FLOOR : live.conversation.appServerVersion;
    const words = delegationRefusal(found.harness, optionsOf(sessionId, found.options), version);
    return words === undefined ? undefined : { code: 'session.delegation.refused', words }; // levels.ts words it for the agent and carries no code or parameters yet
  };
  const delegationRefusalOf = (sessionId: string) => delegationReasonOf(sessionId)?.words;

  /**
   * Starts a child session of `parentId` for a configured agent and sends it the task (ADR 0033). The child is a session of its own agent in the parent's folder,
   * recorded as a plain folder, with the options of that agent lowered to the parent's level. Its row is inserted first, so it holds its slot and its request id
   * while the conversation opens, and goes if the open fails. Everything between the last check and that insert is synchronous, so two calls cannot both take the last slot.
   */
  async function startChild(parentId: string, { agent, task, model, effort, requestId }: { agent: string; task: string; model?: string; effort?: string; requestId?: string }) {
    // a request id seen before is answered with its child, whatever else this call says, and before anything that could refuse it
    const earlier = () => (requestId === undefined ? undefined : db.select({ id: sessions.id }).from(sessions).where(and(eq(sessions.parentSessionId, parentId), eq(sessions.delegationRequestId, requestId))).get());
    // a child still opening is answered once it has opened, or fails the same way the call that opens it does
    const answer = async (childId: string) => {
      await opening.get(childId);
      return { childId };
    };
    const seen = earlier();
    if (seen !== undefined) return answer(seen.id);

    const parent = row(parentId);
    const refused = delegationReasonOf(parentId);
    if (refused !== undefined) throw refusedFor(refused);
    const chosen = listed().find((candidate) => candidate.name === agent);
    if (chosen === undefined) throw new ChatRefused('agent.unknown', `There is no chat agent named "${agent}"`, { agent });
    if (listAgents().find((candidate) => candidate.name === agent)?.found !== true) throw new ChatRefused('agent.notFound', `The agent "${agent}" is not found on this machine`, { agent });
    const launch = launchOf(chosen);
    // the child's level is its harness's own scale: said before anything is spent on starting or probing it
    if (!isScaleHarness(launch.harness)) throw new ChatRefused('session.delegation.targetOffScale', `The agent "${agent}" runs on ${harnessLabel(launch.harness)}, which has no permission levels, so a provider run cannot be started on it`, { agent, harness: harnessLabel(launch.harness) });
    const folder = await folderOf(parent);
    if (model !== undefined) await checkModel(agent, model);
    if (effort !== undefined) await checkEffort(agent, effort);

    // no await from here to the insert
    const again = earlier();
    if (again !== undefined) return answer(again.id);
    const current = row(parentId);
    if (deleting.has(parentId)) throw new ChatRefused('session.deleting', 'This session is being deleted');
    // the mode may have changed while the awaits above ran
    const plan = delegationRefusalOf(parentId) === undefined ? childPlan(parentId, chosen, launch.harness) : undefined;
    if (plan === undefined) {
      const refused = delegationReasonOf(parentId);
      throw refused === undefined ? new ChatRefused('session.delegation.offScale', 'This session\'s options are off the permission scale, so a provider run cannot be given a level') : refusedFor(refused);
    }
    const running = db.select({ n: count() }).from(sessions).where(and(eq(sessions.parentSessionId, parentId), inArray(sessions.state, ['working', 'waiting_approval']))).get()?.n ?? 0;
    if (running >= MAX_RUNNING_CHILDREN) throw new ChatRefused('session.childrenLimit', `This session already has ${MAX_RUNNING_CHILDREN} provider runs working or waiting for an approval; start another when one of them has finished`, { limit: MAX_RUNNING_CHILDREN });
    const options = { ...plan.options, ...(model !== undefined && { model }), ...(effort !== undefined && { effort }) };
    const now = clock.now();
    const childId = randomUUID();
    db.insert(sessions).values({ id: childId, agent: chosen.name, harness: launch.harness, folder: current.folder, options, title: titleOf(task), titleSource: 'first_line', state: 'working', createdAt: now, lastActiveAt: now, parentSessionId: parentId, delegationRequestId: requestId ?? null }).run();
    rowChanged(childId);

    const issued = issueMcp(childId, true);
    const open = (async () => {
      let conversation: ChatConversation | undefined;
      try {
        conversation = await openConversation(launch, { folder, options, child: true, mcp: issued.args });
        for (const [id, value] of Object.entries(options)) checkOption(conversation.options, id, value);
        if (!exists(parentId) || deleting.has(parentId) || row(parentId).archived) throw new ChatRefused('session.parentGone', 'The session that asked for this provider run no longer exists');
        deliver(childId, attach(childId, conversation, issued.invocationId), task, withContext(task));
      } catch (error) {
        if (lives.has(childId)) await close({ sessionId: childId }); // attached, and the task could not be sent
        else {
          revoke(issued.invocationId);
          await conversation?.close().catch((closing) => log.error('closing a refused conversation failed', closing));
        }
        discard(childId);
        throw error;
      } finally {
        opening.delete(childId);
      }
    })();
    opening.set(childId, open); // still before any await: the open above has only run up to its first
    await open;
    return { childId };
  }

  /** How a child of `parentId` stands, from its live state and, once it is not working, from how its one turn (after its last user message) ended; refuses an id that is not that parent's child like one that does not exist. */
  function childReport(parentId: string, childId: string): ChildReport {
    const child = db.select().from(sessions).where(and(eq(sessions.id, childId), eq(sessions.parentSessionId, parentId))).get();
    if (child === undefined) throw new ChatRefused('session.unknown', 'There is no such session');
    const report = { childId, agent: child.agent };
    const live = lives.get(childId);
    if (live?.state === 'working') return { ...report, state: 'working' };
    if (live?.state === 'waiting_approval') {
      const asked = [...live.approvals.values()];
      const waitingFor = asked.slice(0, CHILD_APPROVALS).map(({ tool, arg, questions }) => ({ tool, ...(arg !== undefined && { arg: cut(arg, CHILD_APPROVAL_ARG) }), ...(questions?.[0] !== undefined && { question: cut(questions[0].question, CHILD_APPROVAL_ARG) }) }));
      return { ...report, state: 'needs_approval', waitingFor, ...(asked.length > CHILD_APPROVALS && { more: asked.length - CHILD_APPROVALS }) };
    }
    return { ...report, ...lastTurn(childId) };
  }

  /** How a session's last turn (after its last user message or wake) ended, once it is not working. */
  function lastTurn(sessionId: string): { state: 'done' | 'error' | 'usage_limit' | 'interrupted'; message?: string } {
    const turn = lastTurnEvents(sessionId);
    const end = turn.find((event) => event.kind === 'turn_end');
    const error = turn.findLast((event) => event.kind === 'error');
    // a turn that never ended (closed, or its process died) and said no error was cut off
    if (end?.data.outcome === 'interrupted' || (end === undefined && error === undefined)) return { state: 'interrupted' };
    if (error?.data.reason === 'usage_limit') return { state: 'usage_limit' };
    if (error !== undefined || end?.data.outcome === 'error') return { state: 'error' };
    // the last words of its own agent: not what it said between tools, nor a subagent that ended after it
    const text = turn.findLast((event) => event.kind === 'assistant' && event.data.parentCallId === undefined)?.data.text;
    return { state: 'done', ...(typeof text === 'string' && text !== '' && { message: text.slice(0, CHILD_MESSAGE) }) };
  }

  /** The events of a session's last turn (after its last user message or wake). */
  function lastTurnEvents(sessionId: string) {
    const since = db.select({ id: chatEvents.id }).from(chatEvents).where(and(eq(chatEvents.sessionId, sessionId), inArray(chatEvents.kind, ['user', 'wake']))).orderBy(desc(chatEvents.id)).limit(1).get()?.id ?? 0;
    return db.select().from(chatEvents).where(and(eq(chatEvents.sessionId, sessionId), gt(chatEvents.id, since), inArray(chatEvents.kind, ['assistant', 'error', 'turn_end']))).orderBy(asc(chatEvents.id)).all();
  }

  /** Why a turn that did not end well stopped, in a sentence: the agent's error, the usage limit, or a turn cut off. */
  function stopReason(sessionId: string): string {
    const error = lastTurnEvents(sessionId).findLast((event) => event.kind === 'error')?.data;
    const text = typeof error?.text === 'string' ? error.text : undefined;
    if (error?.reason === 'usage_limit') return `The usage limit was reached${typeof error.resetText === 'string' ? ` (${error.resetText})` : ''}`;
    if (text !== undefined && text !== '') return text;
    return lastTurn(sessionId).state === 'interrupted' ? 'The turn was interrupted' : 'The agent ended its turn with an error';
  }

  /** The children of `parentId`, oldest first, each as `childReport` says it stands, without what it waits for or answered. */
  const listChildren = (parentId: string) =>
    childrenOf(parentId).map(({ id }) => {
      const { childId, agent, state } = childReport(parentId, id);
      return { childId, agent, state };
    });

  /** Cuts off a child: its conversation closes, which frees its place among the four. One that already ended stays as it ended. */
  async function cancelChild(parentId: string, childId: string) {
    childReport(parentId, childId); // refuses an id that is not this parent's child
    await opening.get(childId);
    await close({ sessionId: childId });
    return childReport(parentId, childId);
  }

  /** Answers when no child is working or the time is up, whichever comes first. */
  const waitChildren = (parentId: string, childIds: string[], timeoutMs: number) => {
    const waiting = waitUntilStopped(() => childIds.map((childId) => childReport(parentId, childId)), timeoutMs);
    return watchWait(parentId, childIds, waiting, ({ childId, state }): [string, string] => [childId, state]); // a run that ends while this waits is answered here and wakes no turn (ADR 0101)
  };
  /** An end a wait reports is delivered there: the wake it owed the caller before the wait began is taken off and left as a notice, so no turn tells the same end again (ADR 0099, 0101). */
  const answered = (callerId: string, reported: Array<[string, string]>) => {
    for (const [id, state] of reported) {
      if (state === 'working' || state === 'needs_approval') continue;
      const found = db.select({ wake: sessions.creatorWake, created: sessions.createdBySessionId, parent: sessions.parentSessionId }).from(sessions).where(eq(sessions.id, id)).get();
      if (found?.wake == null || (found.created ?? found.parent) !== callerId) continue;
      db.update(sessions).set({ creatorWake: null }).where(eq(sessions.id, id)).run();
      noticeOfEnd(callerId, found.wake.event, true);
    }
  };

  /** Answers the reports when none of them is working or the time is up, whichever comes first; rejects with what a report throws. */
  function waitUntilStopped<Report extends { state: string }>(reports: () => Report[], timeoutMs: number): Promise<Report[]> {
    return new Promise((resolve, reject) => {
      const finish = () => {
        cancel();
        waiters.delete(check);
        try {
          resolve(reports());
        } catch (error) {
          reject(error);
        }
      };
      const check = () => {
        try {
          if (reports().every((report) => report.state !== 'working')) finish();
        } catch (error) {
          cancel();
          waiters.delete(check);
          reject(error);
        }
      };
      const cancel = clock.after(timeoutMs, async () => finish());
      waiters.add(check);
      check();
    });
  }

  // ---- the other sessions an agent can reach (ADR 0089, 0090) ----

  const titleNow = (sessionId: string) => db.select({ title: sessions.title }).from(sessions).where(eq(sessions.id, sessionId)).get()?.title || 'Untitled';
  const reachesOf = (sessionId: string) => row(sessionId).reaches ?? [];
  /** Grants the caller reading and driving the sessions its message named. It trusts the app to send only the references whose token is in the text (the host never parses a symbol). */
  const reach = (sessionId: string, others: string[]) => {
    if (others.length > 0) db.update(sessions).set({ reaches: [...new Set([...reachesOf(sessionId), ...others])] }).where(eq(sessions.id, sessionId)).run();
  };
  const sessionIdsIn = (refs: Reference[]) => refs.flatMap((ref) => (ref.kind === 'session' ? [ref.sessionId] : []));
  /** Refuses a message that names a session or an agent that is not there; nothing is granted until every one is. */
  const checkReferences = (sessionId: string, refs: Reference[]) => {
    for (const ref of refs) {
      if (ref.kind === 'session') {
        const target = row(ref.sessionId);
        if (target.parentSessionId !== null || target.id === sessionId) throw new ChatRefused('session.unknown', 'There is no such session');
      } else if (ref.kind === 'agent' && !listed().some((candidate) => candidate.name === ref.agent)) throw new ChatRefused('agent.unknown', `There is no chat agent named "${ref.agent}"`, { agent: ref.agent });
    }
  };

  const creatorOf = (sessionId: string) => {
    const { createdBySessionId, originSessionId } = row(sessionId);
    if (originSessionId !== null) return { sessionId: originSessionId, title: 'another host', serverId: row(sessionId).originServerId!, elsewhere: true };
    return createdBySessionId === null ? undefined : { sessionId: createdBySessionId, title: titleNow(createdBySessionId) };
  };
  /** What a message that another session's agent wrote says of it. */
  const contextOf = (from: { sessionId: string; title: string; elsewhere?: boolean }): Context => {
    if (from.elsewhere === true) return { kind: 'session', from: { id: from.sessionId } };
    const isCall = db.select({ call: sessions.call }).from(sessions).where(eq(sessions.id, from.sessionId)).get()?.call === true;
    // only a turn of the person lets a call write (`actingLevel`), so what it passes on is what they just asked for aloud
    return { kind: isCall ? 'call' : 'session', from: { id: from.sessionId, title: from.title } };
  };
  /** Where the person is, for a message of theirs: nothing while they are at this machine and its agent was not told otherwise. */
  const whereIs = (sessionId: string, device: ConnectedDevice | undefined): Context | undefined => (device === undefined && row(sessionId).isPersonAway === false ? undefined : { kind: 'device', device, host: hostname().split('.')[0]! });
  /** Its agent was told where the person is. */
  const toldWhere = (sessionId: string, device: ConnectedDevice | undefined) => void db.update(sessions).set({ isPersonAway: device !== undefined }).where(eq(sessions.id, sessionId)).run();
  const callStart = ({ language, before }: NonNullable<Plan['call']>, refs: Reference[]): Context => ({
    kind: 'call_start',
    language,
    sessions: sessionIdsIn(refs).filter((id) => id !== before).map((id) => ({ id, title: titleNow(id) })),
    before,
  });

  /** The person's other sessions as an agent sees them; a child sees none. */
  function listSessions(callerId: string) {
    if (row(callerId).parentSessionId !== null) throw new ChatRefused('session.list.child', 'A provider run cannot list the other sessions');
    const reaches = new Set(reachesOf(callerId));
    return db.select().from(sessions).where(and(isNull(sessions.parentSessionId), eq(sessions.archived, false))).orderBy(desc(sessions.lastActiveAt)).limit(LISTED_SESSIONS + 1).all()
      .filter((found) => found.id !== callerId)
      .slice(0, LISTED_SESSIONS)
      .map((found) => ({ id: found.id, title: found.title || 'Untitled', repository: basename(found.worktreeBase ?? found.folder), agent: found.agent, state: lives.get(found.id)?.state ?? found.state, reachable: reaches.has(found.id) }));
  }

  /** The level of the session that asks to create, write or stop, refused where ADR 0090 does. */
  const actingLevel = (callerId: string): Level => {
    const caller = row(callerId);
    if (caller.parentSessionId !== null) throw new ChatRefused('session.drive.child', 'A provider run cannot create or drive sessions');
    if (lives.get(callerId)?.turn?.byPerson !== true) throw new ChatRefused('session.drive.notThePersons', 'Only a turn that a message of the person started can create, write to or stop a session');
    const level = isScaleHarness(caller.harness) ? levelOf(caller.harness, optionsOf(callerId, caller.options)) : undefined;
    if (level === undefined) throw new ChatRefused('session.drive.offScale', 'This session\'s options are off the permission scale, so it cannot create or drive sessions');
    return level;
  };

  /** A session the caller may drive; any other answers like one that does not exist. */
  const reachable = (callerId: string, targetId: string) => {
    elsewhere.refuse(callerId, targetId);
    if (!reachesOf(callerId).includes(targetId)) throw new ChatRefused('session.unknown', 'There is no such session');
    return row(targetId);
  };

  /** How a session the caller reaches stands: one being prepared counts as working, one whose preparation failed as an error, and a usage limit is an error too. */
  function sessionReport(callerId: string, targetId: string): SessionReport {
    const target = reachable(callerId, targetId);
    const live = lives.get(targetId)?.state;
    if (target.state === 'preparing' || restoring.has(targetId) || live === 'working' || live === 'preparing') return { id: targetId, state: 'working' };
    if (target.plan !== null) return { id: targetId, state: 'error' }; // the plan is cleared only once the first message succeeds, so one left here means the preparation failed
    if (live === 'waiting_approval') return { id: targetId, state: 'needs_approval' };
    const { state, message } = lastTurn(targetId);
    return { id: targetId, state: state === 'usage_limit' ? 'error' : state, ...(message !== undefined && { message }) };
  }

  const waitSessions = (callerId: string, targetIds: string[], timeoutMs: number) => {
    const waiting = waitUntilStopped(() => targetIds.map((targetId) => sessionReport(callerId, targetId)), timeoutMs);
    return watchWait(callerId, targetIds, waiting, ({ id, state }): [string, string] => [id, state]); // an end that comes while this waits is answered here and wakes no turn
  };

  const driveable = (harness: string, agent: string) => {
    if (!isScaleHarness(harness)) throw new ChatRefused('session.drive.targetOffScale', `The agent "${agent}" runs on ${harnessLabel(harness)}, which has no permission levels, so another session cannot drive it`, { agent, harness: harnessLabel(harness) });
    return harness;
  };

  const workingHere = (callerId: string) => db.select({ n: count() }).from(sessions).where(and(eq(sessions.createdBySessionId, callerId), or(inArray(sessions.state, ['working', 'waiting_approval', 'preparing']), isNotNull(sessions.plan)))).get()?.n ?? 0;
  const elsewhere = createElsewhere({
    db,
    hosts: otherHosts,
    ownId: serverId,
    limit: MAX_RUNNING_CREATED,
    workingHere,
    clock,
    ended: tell,
    needsYou,
    changed: onLiveChange,
    rowsChanged: rowChanged,
    guard: (callerId) => {
      actingLevel(callerId);
      if (row(callerId).call) throw new ChatRefused('session.create.callElsewhere', 'A voice call cannot create a session on another host');
    },
  });

  /** The GitHub repository of a session as `owner/name`, so nothing else of its `origin` reaches another host; a scratch session has none. */
  async function repositoryOf(sessionId: string): Promise<string | undefined> {
    const { scratch, worktreeBase, folder } = row(sessionId);
    if (scratch) return undefined;
    const url = await git.run(worktreeBase ?? folder, ['remote', 'get-url', 'origin']);
    const found = url.ok ? await resolveOrigin(git, url.out) : null;
    return found === null ? undefined : (repositoryKey(`${found.owner}/${found.name}`) ?? undefined);
  }

  /** `createSession` with another host: its account, left out, is the one of the caller's name there. */
  const createSessionOn = async (host: AllowedHost, callerId: string, { account, ...args }: Omit<CreateElsewhere, 'account' | 'repository'> & { account?: string }) => {
    const repository = args.project === undefined ? await repositoryOf(callerId) : undefined;
    return elsewhere.create(callerId, host, { ...args, account: account ?? row(callerId).agent, ...(repository !== undefined && { repository }) });
  };

  /** What this host names a refusal's alternatives with. */
  const named = (names: string[]) => names.join(', ') || 'none';

  /** The registered project another host's creator names, else the only one of its repository; or this host's projects in the refusal. */
  const projectFor = async (project: string | undefined, repository: string | undefined): Promise<{ folder: string; defaults?: ProjectDefaults }> => {
    const file = readProjectsFile();
    if (file.ok === false) throw refusal(file.errors[0]!);
    const entries = file.projects;
    const listing = (shown: ProjectEntry[]) => named(shown.map((entry) => `${entry.name ?? basename(entry.path)} (${entry.path})`));
    const projects = () => listing(entries.filter((entry) => entry.hidden !== true));
    let folder: string;
    if (project === undefined) {
      if (repository === undefined) throw new ChatRefused('session.fromHost.projectMissing', `With no project, and no GitHub repository of the asking session to match, nothing is created: name one of the projects of that host: ${projects()}`, { projects: projects() });
      // all at once: one on a disk that does not answer holds back no other
      const matches = [...new Set((await Promise.all(entries.map((entry) => projectOfRepository(git, repository, [entry])))).filter((found) => found !== undefined))];
      const [match, ...more] = matches;
      if (match === undefined) throw new ChatRefused('session.fromHost.repositoryNone', `That host has no registered project of the repository "${repository}"; name one of its projects: ${projects()}`, { repository, projects: projects() });
      if (more.length > 0) {
        const several = listing(entries.filter((entry) => matches.includes(expandHome(entry.path))));
        throw new ChatRefused('session.fromHost.repositorySeveral', `That host has several registered projects of the repository "${repository}"; name one of them: ${several}`, { repository, projects: several });
      }
      folder = match;
    } else {
      try {
        folder = resolveProject(project);
      } catch (error) {
        if (error instanceof ChatRefused === false || error.code !== 'project.unknown') throw error;
        throw new ChatRefused('session.fromHost.projectUnknown', `That host has no registered project named or located at "${project}"; it has: ${projects()}`, { project, projects: projects() });
      }
    }
    return { folder, defaults: entries.find((entry) => expandHome(entry.path) === folder)?.defaults };
  };

  /** A session for a session of another host, by this host's own rules: it starts as one the person opens here, in a worktree of its own in a repository. */
  const createForHost = async ({ task, account, model, effort, project, repository: wanted, origin, requestId }: FromHost) => {
    const agents = listAgents();
    const found = agents.find((candidate) => candidate.name === account);
    if (found === undefined) {
      const accounts = named(agents.map((candidate) => candidate.name));
      throw new ChatRefused('session.fromHost.accountUnknown', `There is no account named "${account}" on that host; it has: ${accounts}`, { account, accounts });
    }
    if (found.found === false) {
      const accounts = named(agents.filter((candidate) => candidate.found).map((candidate) => candidate.name));
      throw new ChatRefused('session.fromHost.accountNotFound', `The program of the account "${account}" is not found on that host; the accounts whose program is there: ${accounts}`, { account, accounts });
    }
    driveable(launchOf(listed().find((candidate) => candidate.name === account)!).harness, account);
    const { folder, defaults } = await projectFor(project, wanted);
    if (model !== undefined) await checkModel(account, model);
    if (effort !== undefined) await checkEffort(account, effort);
    const repository = inRepository(folder) ? await inspectFolder(git, folder) : undefined;
    const branch = repository?.defaultBranch ?? repository?.branch ?? undefined;
    // never in the project's own folder: a repository with nothing to cut a worktree from takes no session
    // `repository` and not `repository.git`: git answers that a folder it rejects (another owner) is no repository
    if (repository !== undefined && branch === undefined) throw new ChatRefused('session.fromHost.noBranch', `The project "${project ?? folder}" has no branch to cut a worktree from, or git cannot read it`, { project: project ?? folder });
    // what the app gives a new session the person opens (`startForNewSession`): a project that names an agent gives its model and reasoning to that account, and its access to any
    const general = ages().newSession;
    const start = defaults?.agent === undefined ? general : { agent: defaults.agent, model: defaults.model, effort: defaults.effort, access: { ...currentOptions(general?.access ?? {}), ...currentOptions(defaults.access ?? {}) } };
    // permissions that cannot be checked are not dropped in silence: the session could then do more than the person set
    if (Object.keys(start?.access ?? {}).length > 0) {
      await offerOf({ agent: account }).catch((error) => {
        log.error(`listing what the agent ${account} offers failed, so no session is created for another host`, error);
        throw new ChatRefused('session.fromHost.defaultsUnread', `The permissions that host has for new sessions of "${account}" cannot be checked, because its options could not be listed`, { account });
      });
    }
    const options = await startOptions(account, start, { ...(model !== undefined && { model }), ...(effort !== undefined && { effort }) });
    const { session } = await api.openPlan(
      { plan: { workspace: { kind: 'folder', folder }, agent: account, options, text: task, ...(branch !== undefined && { branch, worktree: {} }) } },
      { originServerId: origin.serverId, originSessionId: origin.sessionId, originRequestId: requestId },
    );
    return { sessionId: session.id, title: session.title ?? '' };
  };

  /** The creations for other hosts that run now: a retry that comes while one does gets its answer, not a second session. */
  const creatingForHosts = new Map<string, Promise<{ sessionId: string; title: string }>>();
  const createFromHost = async (args: FromHost) => {
    const { origin, requestId } = args;
    const seen = db.select({ id: sessions.id, title: sessions.title }).from(sessions).where(and(eq(sessions.originServerId, origin.serverId), eq(sessions.originSessionId, origin.sessionId), eq(sessions.originRequestId, requestId))).get();
    if (seen !== undefined) return { sessionId: seen.id, title: seen.title ?? '' };
    const key = JSON.stringify([origin.serverId, origin.sessionId, requestId]);
    let running = creatingForHosts.get(key);
    if (running === undefined) {
      running = createForHost(args).finally(() => creatingForHosts.delete(key));
      creatingForHosts.set(key, running);
    }
    return running;
  };

  /** Creates a user session for the caller: in its repository (or the registered project `projectFolder` names, as the folder or as a function that resolves it; another scratch session when the caller is one and names none) with a worktree of its own when that is a repository with a branch to cut from (else the folder itself), on its agent or the one named, at the higher of its level and the person's default for that agent. */
  async function createSession(callerId: string, { task, agent, model, effort, projectFolder, requestId, wake }: { task: string; agent?: string; model?: string; effort?: string; projectFolder?: string | (() => string); requestId?: string; wake?: boolean }): Promise<{ sessionId: string }> {
    const earlier = () => (requestId === undefined ? undefined : db.select({ id: sessions.id }).from(sessions).where(and(eq(sessions.createdBySessionId, callerId), eq(sessions.creatorRequestId, requestId))).get());
    const seen = earlier();
    if (seen !== undefined) return { sessionId: seen.id };
    const level = actingLevel(callerId);
    // a project is resolved after a seen request is answered and the person's turn is checked: a retry never reads `projects.json` again, and a turn that is not the person's learns nothing of it
    const projectDir = typeof projectFolder === 'function' ? projectFolder() : projectFolder;
    const caller = row(callerId);
    const name = agent ?? caller.agent;
    const chosen = listed().find((candidate) => candidate.name === name);
    if (chosen === undefined) throw new ChatRefused('agent.unknown', `There is no chat agent named "${name}"`, { agent: name });
    const harness = driveable(launchOf(chosen).harness, name);
    if (listAgents().find((candidate) => candidate.name === name)?.found !== true) throw new ChatRefused('agent.notFound', `The agent "${name}" is not found on this machine`, { agent: name });
    if (model !== undefined) await checkModel(name, model);
    if (effort !== undefined) await checkEffort(name, effort);
    // a scratch session has no repository to share: with no project named the created one is another scratch session with a folder of its own (ADR 0105)
    const inScratch = (caller.scratch || caller.call) && projectDir === undefined;
    const folder = projectDir ?? caller.worktreeBase ?? caller.folder;
    // its own worktree, cut from the default branch like one the person opens; a folder with no branch to cut from is shared
    const repository = !inScratch && inRepository(folder) ? await inspectFolder(git, folder) : undefined;
    const branch = repository?.defaultBranch ?? repository?.branch ?? undefined;

    await elsewhere.settleWhenFull(callerId);
    // no await from here until the session has its row, so two calls cannot both take the last place
    const again = earlier();
    if (again !== undefined) return { sessionId: again.id };
    elsewhere.checkPlace(callerId);
    const options = { ...createdOptions(harness, { ...(chosen.model && { model: chosen.model }), ...chosen.options }, level), ...(model !== undefined && { model }), ...(effort !== undefined && { effort }) };
    const { session } = await api.openPlan(
      { plan: { workspace: inScratch ? { kind: scratchKind } : { kind: 'folder', folder }, agent: name, options, text: task, ...(branch !== undefined && { branch, worktree: {} }) } },
      // a creator that asked not to be woken counts as told already (ADR 0099): no turn and no answer come back
      { createdBySessionId: callerId, creatorRequestId: requestId ?? null, creatorTold: wake === false || row(callerId).call }, // a call is told of every turn by the app (`tellCall`)
    );
    reach(callerId, [session.id]);
    return { sessionId: session.id };
  }

  const reopening = new Set<string>();
  const sending = new Set<string>();
  /** Closes a session's conversation and opens it again with other options. A reopen, not a change of the live one: what the person allowed for the session would outlive it. */
  async function reopenWith(sessionId: string, options: Record<string, string>, ownOptions: Record<string, string> | null): Promise<void> {
    // a second reopen would close the conversation the first just opened
    if (reopening.has(sessionId)) throw new ChatRefused('session.reopening', 'This session is being reopened with other options; try again in a moment');
    reopening.add(sessionId);
    try {
      await close({ sessionId });
      db.update(sessions).set({ options, ownOptions }).where(eq(sessions.id, sessionId)).run();
      await api.resume({ sessionId });
    } finally {
      reopening.delete(sessionId);
    }
  }

  /** Sends the caller's message to a session it reaches, which runs it at the lower of the two levels (ADR 0090). */
  async function sendToSession(callerId: string, targetId: string, { message, requestId }: { message: string; requestId?: string }): Promise<{ sent: true }> {
    const level = actingLevel(callerId);
    const target = reachable(callerId, targetId);
    const sent = requestId !== undefined && db.select({ id: chatEvents.id }).from(chatEvents).where(and(eq(chatEvents.sessionId, targetId), eq(chatEvents.kind, 'user'), sql`json_extract(${chatEvents.data}, '$.requestId') = ${requestId}`, sql`json_extract(${chatEvents.data}, '$.from.sessionId') = ${callerId}`)).get() !== undefined;
    if (sent) return { sent: true };
    const harness = driveable(target.harness, target.agent);
    if (target.archived) throw new ChatRefused('session.send.archived', 'That session is archived; the person has to restore it first');
    const busy = () => new ChatRefused('session.send.busy', 'That session is working or waiting for an approval; wait for it, or stop it if the person asks');
    const live = lives.get(targetId);
    // a voice call does not wait for the turn that runs: what the person says goes into it
    const steers = row(callerId).call && live?.state === 'working' && live.awaitingAnswer !== true && !starting.has(targetId) ? live : undefined;
    if (target.plan !== null || (steers === undefined && (live?.state ?? target.state) !== 'idle') || reopening.has(targetId) || sending.has(targetId) || switching.has(targetId) || deleting.has(targetId) || restoring.has(targetId)) throw busy();
    // one message at a time: a second one could resume the session on its stored options while the first lowers them, and run above the sender's level
    sending.add(targetId);
    try {
      return await (steers === undefined ? deliverLowered(callerId, targetId, level, harness, message, requestId, busy) : steerFromCall(callerId, targetId, steers, level, harness, message, requestId));
    } finally {
      sending.delete(targetId);
    }
  }

  /** Puts a call's message into the turn that runs, without stopping it. The turn stays whose it was, and one with more permission than the call takes none (ADR 0090). */
  async function steerFromCall(callerId: string, targetId: string, live: Live, level: Level, harness: ScaleHarness, message: string, requestId: string | undefined): Promise<{ sent: true }> {
    const running = levelOf(harness, optionsOf(targetId, null));
    const steered = live.turn;
    if ((running !== undefined && running > level) || live.approvals.size > 0 || (steered !== undefined && live.conversation.steer === undefined)) throw new ChatRefused('session.notSteerable', 'This turn cannot be steered right now');
    const from = { sessionId: callerId, title: titleNow(callerId) };
    const text = withContext(message, contextOf(from));
    const said = { from, ...(requestId !== undefined && { requestId }) };
    // only its background work runs: the message opens a turn beside it
    if (steered === undefined) {
      deliver(targetId, live, message, text, undefined, said);
      return { sent: true };
    }
    try {
      await live.conversation.steer!(text);
    } catch (error) {
      if (error instanceof ChatRefused) throw error;
      log.error('steering a turn failed', error);
      throw new ChatRefused('session.deliveryFailed', 'The message could not be delivered to the agent');
    }
    if (lives.get(targetId) !== live) throw new ChatRefused('session.closed', 'This session is closed');
    updateRow(targetId, { lastActiveAt: clock.now() });
    store(targetId, { kind: 'user', text: message, ...said, ...(live.turn === steered && { steered: true as const }) });
    return { sent: true };
  }

  async function deliverLowered(callerId: string, targetId: string, level: Level, harness: ScaleHarness, message: string, requestId: string | undefined, busy: () => ChatRefused): Promise<{ sent: true }> {
    if (!lives.has(targetId)) await api.resume({ sessionId: targetId });

    const target = row(targetId);
    const current = optionsOf(targetId, target.options);
    const own = target.ownOptions === null ? current : currentOptions(target.ownOptions);
    const ownLevel = levelOf(harness, own);
    // a session with no permission option has no level to lower: it stays as it is, and is never raised to the sender's
    const wanted = ownLevel === undefined || ownLevel <= level ? own : childOptions(harness, own, level).options;
    if (Object.entries(wanted).some(([id, value]) => current[id] !== value)) {
      // closing a conversation ends what it waits for in the background (a server, a watcher, a subagent): the person's own message does not reopen under it either
      const open = lives.get(targetId);
      if (open !== undefined && (open.tasks.size > 0 || open.background.length > 0)) throw busy();
      await reopenWith(targetId, wanted, wanted === own ? null : own);
    }

    const { folder } = row(targetId);
    if (lives.has(targetId) && needsStart(targetId, folder)) await takeStart(targetId, folder);

    // what was asked for the person's own requests while this one waited (an archive, a delete, a switch) is checked again, as is what the conversation that is live runs with: another resume may have opened it first
    const live = lives.get(targetId);
    if (live === undefined || live.state !== 'idle' || row(targetId).archived || deleting.has(targetId) || switching.has(targetId)) throw busy();
    const running = optionsOf(targetId, null);
    if (Object.entries(wanted).some(([id, value]) => running[id] !== value)) throw busy();
    const from = { sessionId: callerId, title: titleNow(callerId) };
    deliver(targetId, live, message, withContext(message, contextOf(from)), undefined, { from, ...(requestId !== undefined && { requestId }) });
    return { sent: true };
  }

  async function stopSession(callerId: string, targetId: string): Promise<{ stopped: boolean }> {
    actingLevel(callerId);
    const target = reachable(callerId, targetId);
    driveable(target.harness, target.agent);
    // a session with no conversation yet (still being prepared) has no turn to end; cancelling a preparation deletes the session, which is the person's
    const live = lives.get(targetId);
    if (live === undefined || live.state === 'idle') return { stopped: false };
    // the creator that stops its own session knows: the end of that turn tells it nothing, as a run its parent stops tells nothing
    const silenced = target.createdBySessionId === callerId && target.creatorTold === false;
    if (silenced) db.update(sessions).set({ creatorTold: true }).where(eq(sessions.id, targetId)).run();
    try {
      await api.interrupt({ sessionId: targetId });
    } catch (error) {
      if (silenced) db.update(sessions).set({ creatorTold: false }).where(eq(sessions.id, targetId)).run();
      throw error;
    }
    const title = titleNow(callerId);
    store(targetId, { kind: 'notice', text: `Stopped from the session "${title}".`, code: 'session.notice.stoppedBy', params: { title }, session: callerId });
    return { stopped: true };
  }

  /** A stored event as a reader of messages takes it: an `inherited` one (a message a fork copied from its source, which `events` never answers) is the message it copies. */
  const asMessage = ({ id, kind, data }: typeof chatEvents.$inferSelect) => ({ position: id, kind: kind === 'inherited' ? String(data.role) : kind, data });

  /** The events stored from `since` (inclusive) up to `until` (exclusive), as conditions: none for a bound that is not given. */
  const stored = (since?: number, until?: number) => [since === undefined ? undefined : gte(chatEvents.at, since), until === undefined ? undefined : lt(chatEvents.at, until)];
  /** The events of a page, newest first or oldest first as read, up to `PAGE_BYTES` bytes of their data as JSON, and always the first one: the ones left are read again by the cursor or by `more`. */
  const fitting = <T extends { data: Record<string, unknown> }>(read: T[]) => {
    let bytes = 0;
    const end = read.findIndex((event) => (bytes += Buffer.byteLength(JSON.stringify(event.data))) > PAGE_BYTES);
    return end === -1 ? read : read.slice(0, Math.max(end, 1));
  };
  /** The stored events of those kinds, the ones a fork inherited by the kind of message each copies. */
  const ofKinds = (kinds: string[]) => or(inArray(chatEvents.kind, kinds), and(eq(chatEvents.kind, 'inherited'), inArray(sql`json_extract(${chatEvents.data}, '$.role')`, kinds)));

  /** The handoff of a session: its messages stored before `before`, as the conversation after a switch opens with them (ADR 0032). Undefined when it holds no message. */
  const handoffOf = (sessionId: string, before = Number.MAX_SAFE_INTEGER) =>
    buildHandoff(db.select().from(chatEvents).where(and(eq(chatEvents.sessionId, sessionId), lt(chatEvents.id, before), ofKinds(['user', 'assistant', 'wake']))).orderBy(asc(chatEvents.id)).all().map(asMessage));

  /** What a conversation that a switch or a fork by handoff started is opened with again, at each open or resume of it: the handoff from before the notice of the latest of them. Undefined for a session with neither. */
  const instructionsOf = (sessionId: string) => {
    const notice = db.select({ id: chatEvents.id }).from(chatEvents).where(and(eq(chatEvents.sessionId, sessionId), eq(chatEvents.kind, 'notice'), or(isNotNull(sql`json_extract(${chatEvents.data}, '$.switched')`), sql`json_extract(${chatEvents.data}, '$.code') = 'session.notice.forkedByHandoff'`))).orderBy(desc(chatEvents.id)).limit(1).get();
    return notice === undefined ? undefined : handoffOf(sessionId, notice.id);
  };

  /**
   * Switches an idle session to another configured agent (ADR 0032): the session keeps its transcript and folder, takes the new agent's harness and defaults and a new
   * conversation that opens with the handoff. The old conversation is closed only after the new one opened with the sessions MCP, so a refusal leaves the session as it was.
   * The session is marked as switching from the first await to the end, which every request that touches it checks.
   */
  async function switchAgent({ sessionId, agent }: { sessionId: string; agent: string }) {
    notSwitching(sessionId);
    const current = row(sessionId);
    if (deleting.has(sessionId)) throw new ChatRefused('session.deleting', 'This session is being deleted');
    refuseChild(sessionId, 'switchAgent');
    if (current.archived) throw new ChatRefused('session.switchAgent.archived', 'This session is archived; restore it first, then switch its agent');
    if (current.plan !== null) throw new ChatRefused('session.preparationUnfinished', 'This session did not finish preparing');
    const busy = lives.get(sessionId)?.state ?? current.state;
    if (busy === 'preparing') throw new ChatRefused('session.switchAgent.preparing', 'This session is being prepared; wait for it to finish, then switch its agent');
    if (busy !== 'idle') throw new ChatRefused('session.switchAgent.busy', `This session is ${busy === 'working' ? 'working' : 'waiting for an approval'}; interrupt it or wait, then switch its agent`, { state: busy });
    if (agent === current.agent) throw new ChatRefused('session.switchAgent.same', `This session already has the agent "${agent}"`, { agent });
    const chosen = listed().find((candidate) => candidate.name === agent);
    if (chosen === undefined) throw new ChatRefused('agent.unknown', `There is no chat agent named "${agent}"`, { agent });
    const launch = launchOf(chosen);
    if (listAgents().find((candidate) => candidate.name === agent)?.found !== true) throw new ChatRefused('agent.notFound', `The agent "${agent}" is not found on this machine`, { agent });

    switching.add(sessionId);
    lives.get(sessionId)?.cancelIdle?.(); // the new agent is being opened: the old one may not close under it, and a refused switch leaves the session as it was
    try {
      const folder = await folderOf(current);
      // the person set how much this session may do, not how much its old agent may
      const options = { ...(chosen.model && { model: chosen.model }), ...chosen.options, ...keptAccess(optionsOf(sessionId, current.options)) };
      if (options.model !== undefined) await checkModel(agent, options.model);

      // the model the old agent ran, read before the new conversation takes its place: its own last turn's, which is what a turn's footer says, else its option
      const fromModel = db.select({ model: chatTurns.model }).from(chatTurns).where(and(eq(chatTurns.sessionId, sessionId), eq(chatTurns.agent, current.agent), isNotNull(chatTurns.model))).orderBy(desc(chatTurns.id)).limit(1).get()?.model ?? optionsOf(sessionId, current.options).model;
      const handoff = handoffOf(sessionId);
      const issued = issueMcp(sessionId);
      let conversation: ChatConversation | undefined;
      try {
        conversation = await openConversation(launch, { folder, options, call: current.call, mcp: issued.args, ...(handoff !== undefined && { instructions: handoff }) });
        for (const [id, value] of Object.entries(options)) checkOption(conversation.options, id, value);
        if (mcp !== undefined && (mcp.url() === undefined || conversation.mcpProblem !== undefined)) throw new ChatRefused('session.switchAgent.noTools', `The agent "${agent}" could not get Carrier's own tools, so the session keeps "${current.agent}"`, { agent, current: current.agent });
        if (!exists(sessionId) || deleting.has(sessionId)) throw new ChatRefused('session.deleting', 'This session is being deleted');
        if (row(sessionId).archived) throw new ChatRefused('session.switchAgent.archivedMeanwhile', 'This session was archived meanwhile; restore it first, then switch its agent');
      } catch (error) {
        revoke(issued.invocationId);
        await conversation?.close().catch((closing) => log.error('closing a refused conversation failed', closing));
        throw error;
      }

      // The new conversation is the session's from here. The old one stays recorded as the session's process until it ends, so a host that dies meanwhile can still sweep it.
      const old = lives.get(sessionId);
      if (old !== undefined) {
        old.detached = true;
        old.cancelIdle?.();
      }
      updateRow(sessionId, { harness: launch.harness, agent: chosen.name, options, ownOptions: null, nativeId: conversation.nativeId ?? null, forkPending: null, lastActiveAt: clock.now() });
      attach(sessionId, conversation, issued.invocationId, 'idle', { record: old === undefined });
      const toModel = conversation.options.find((option) => option.id === 'model')?.current;
      store(sessionId, { kind: 'notice', text: `The agent changed from ${current.agent} to ${chosen.name}. ${chosen.name} goes on from a selection of the messages above and can read the rest; reasoning and tool results did not carry over.`, code: 'session.notice.agentSwitched', params: { from: current.agent, to: chosen.name }, switched: { from: current.agent, to: chosen.name, ...(fromModel != null && { fromModel }), ...(toModel !== undefined && { toModel }) } });
      if (old !== undefined) {
        revoke(old.invocationId);
        await old.conversation.close().catch((closing) => log.error('closing the conversation of the agent that was switched away from failed', closing));
        recordProcess(sessionId, conversation);
      }
      return { session: summary(row(sessionId)), options: conversation.options };
    } finally {
      switching.delete(sessionId);
      const live = lives.get(sessionId);
      if (live !== undefined) armIdle(sessionId, live);
      wakeCreatorSoon(sessionId);
    }
  }

  /** The folder the explorer reads: that of a session whose preparation is done, live or closed. */
  const exploredFolder = (sessionId: string) => {
    const found = row(sessionId);
    if (found.plan !== null) throw new ChatRefused('session.preparationUnfinished', 'This session did not finish preparing');
    return found.folder;
  };

  const api = {
    /** What keeps the host running: the sessions at work, and the answers still to come from other hosts. */
    liveCount: () => new Set([...lives.keys(), ...preparing.keys(), ...restoring.keys()]).size + (closed ? 0 : elsewhere.waiting()),

    /** The hosts this server may use changed. */
    hostsChanged: () => elsewhere.sync(),

    /** What tells the connections that subscribed that the sessions changed (`subscribe`). */
    changes,

    agents: () => listAgents(),

    offers,
    harnessModels,

    providers,

    /** The file explorer's reads (`explorer.ts`): they read the row and the disk, and touch neither the row nor the agent. */
    sessionRoot: async ({ sessionId }: { sessionId: string }) => readRoot(git, exploredFolder(sessionId), row(sessionId).startState),
    sessionChanges: async ({ sessionId }: { sessionId: string }) => readChanges(git, exploredFolder(sessionId), sessionId, row(sessionId).startState),
    sessionFolder: async ({ sessionId, path, generated }: { sessionId: string; path: string; generated?: boolean }) => readFolder(git, exploredFolder(sessionId), path, generated),
    sessionFile: async ({ sessionId, path, secret, attachment }: { sessionId: string; path: string; secret?: boolean; attachment?: string }) =>
      readFileContent(attachment === undefined ? exploredFolder(sessionId) : sentAttachment(row(sessionId).id, attachment), path, secret),
    sessionDiff: async ({ sessionId, path, secret }: { sessionId: string; path: string; secret?: boolean }) => readDiff(git, exploredFolder(sessionId), sessionId, row(sessionId).startState, path, secret),
    sessionLinks: async ({ sessionId, names }: { sessionId: string; names: string[] }) => readLinks(exploredFolder(sessionId), names),
    sessionSearch: async ({ sessionId, query }: { sessionId: string; query: string }) => readSearch(git, exploredFolder(sessionId), query),

    /** A page the agent showed in the session, from the copy kept with it. */
    sessionPage: async ({ sessionId, page }: { sessionId: string; page: string }) => readKeptPage(row(sessionId).id, page),

    /** The `createSession` request: a session a session of another host creates here. */
    createSession: createFromHost,

    /** The `firstTasks` request: how the sessions that sessions of other hosts created here stand, which their server reads (ADR 0126). One that is not here is left out. */
    firstTasks: ({ sessionIds }: { sessionIds: string[] }): FirstTasks => ({
      sessions: db.select().from(sessions).where(and(inArray(sessions.id, sessionIds), isNotNull(sessions.originServerId))).all().map(({ id, title, state, plan, originEnd }) => {
        const live = lives.get(id);
        return {
          sessionId: id,
          title: title ?? '',
          working: (live?.state ?? state) !== 'idle' || plan !== null,
          ...(originEnd !== null && { ended: originEnd }),
          ...(live?.state === 'waiting_approval' && { asks: live.asks }),
        };
      }),
    }),

    /** What the sessions MCP asks of the host. */
    mcpView: {
      exists,
      showPage: async (sessionId: string, title: string, source: { html: string } | { path: string }) => {
        const page = await keepPage(sessionId, row(sessionId).folder, source);
        store(sessionId, { kind: 'page', page, title });
      },
      host: otherHosts.name,
      hosts: otherHosts,
      live: (sessionId: string) => lives.has(sessionId),
      snapshot: (sessionId: string) => {
        const { id, agent, harness, folder, options: stored } = row(sessionId);
        const options = optionsOf(sessionId, stored);
        return { id, agent, harness, folder, model: options.model ?? null, options };
      },
      agents: () => listAgents(),
      delegationRefusal: delegationRefusalOf,
      startChild,
      waitChildren,
      listChildren,
      cancelChild,
      related: (sessionId: string, otherId: string) => {
        elsewhere.refuse(sessionId, otherId);
        return row(sessionId).parentSessionId === otherId || db.select({ id: sessions.id }).from(sessions).where(and(eq(sessions.id, otherId), eq(sessions.parentSessionId, sessionId))).get() !== undefined || (reachesOf(sessionId).includes(otherId) && exists(otherId));
      },
      listSessions,
      createSession,
      createSessionOn,
      sendToSession,
      stopSession,
      waitSessions,
      agentOptions: (name: string) => {
        const chosen = listed().find((candidate) => candidate.name === name);
        if (chosen === undefined) throw new ChatRefused('agent.unknown', `There is no chat agent named "${name}"`, { agent: name });
        return { ...chosen.options };
      },
      offer: async (name: string) => (await offerOf({ agent: name })).options,
      storedEvents: (sessionId: string, { after, before, since, until, kinds, limit }: { after: number; before?: number | 'end'; since?: number; until?: number; kinds: string[]; limit: number }) => {
        const wanted = and(eq(chatEvents.sessionId, sessionId), ...stored(since, until), ofKinds(kinds));
        const read = db.select().from(chatEvents);
        // before an id (or the end) it reads the newest ones first and answers them oldest first
        if (before === undefined) return read.where(and(wanted, gt(chatEvents.id, after))).orderBy(asc(chatEvents.id)).limit(limit).all().map(asMessage);
        return read.where(and(wanted, lt(chatEvents.id, before === 'end' ? Number.MAX_SAFE_INTEGER : before))).orderBy(desc(chatEvents.id)).limit(limit).all().reverse().map(asMessage);
      },
      storedEvent: (sessionId: string, position: number, kinds: string[]) => {
        const found = db.select().from(chatEvents).where(and(eq(chatEvents.sessionId, sessionId), eq(chatEvents.id, position), ofKinds(kinds))).get();
        return found === undefined ? undefined : asMessage(found);
      },
      toolStatuses: (sessionId: string, callIds: string[]) => {
        const ends = callIds.length === 0 ? [] : db.select().from(chatEvents).where(and(eq(chatEvents.sessionId, sessionId), eq(chatEvents.kind, 'tool_end'), inArray(sql`json_extract(${chatEvents.data}, '$.callId')`, callIds))).all();
        return Object.fromEntries(ends.map(({ data }) => [String(data.callId), data.status === 'ok' ? 'ok' : 'err'])) as Record<string, 'ok' | 'err'>;
      },
    },

    /** The rows, each with `lastMessage`, `turns`, `model` and `lastOutcome` (see `activity`), `diff` (lines added and removed, null when none or not yet read) and `background` (what the agent waits for after its turn ended: `{ id, kind, description, startedAt }` each; empty when nothing) and `pr` (its pull request: `repo`, `number`, `url`, `state` and `checks`; null while none is known; see `session-data.ts`), `kept` (spared by the clock for unsaved work, only while it is due under the current ages) and `deleteAt` (when the clock deletes it, in ms; null unless archived, with both ages set and not kept). */
    list: ({ archived = false }: { archived?: boolean }) => {
      const settings = ages();
      const found = db.select().from(sessions).where(and(eq(sessions.archived, archived), isNull(sessions.parentSessionId))).orderBy(desc(sessions.lastActiveAt)).all();
      if (archived) data.kickArchived(found);
      else data.kick(found);
      // Who each session has run a turn on, in the order it first used them: a session that changed agent has more than one.
      // ponytail: one grouped read of every turn per list (a few hundred rows); a column kept on the session if the table grows.
      const used = new Map<string, { agent: string | null; harness: string }[]>();
      for (const { sessionId, agent, harness } of db.select({ sessionId: chatTurns.sessionId, agent: chatTurns.agent, harness: chatTurns.harness }).from(chatTurns).where(isNotNull(chatTurns.harness)).groupBy(chatTurns.sessionId, chatTurns.agent, chatTurns.harness).orderBy(asc(min(chatTurns.id))).all()) {
        used.set(sessionId, [...(used.get(sessionId) ?? []), { agent, harness: harness! }]);
      }
      // An agent still listed is named, so its account's mark can be drawn; one that is gone (or a turn that recorded none) is its harness.
      let accounts = new Map<string, string>();
      try {
        accounts = new Map(listed().map((agent) => [agent.name, agent.account]));
      } catch (error) {
        // without `sessions.json` agents the list is read from `providers.json`: a wrong one is said by its own requests, and must not take the sessions away
        if (error instanceof ChatRefused === false) log.error('reading the chat agents for the list failed', error);
      }
      return {
        sessions: found.map((found) => {
          // one name per account; the one it works on now goes last when it has not run a turn yet (a session that was just switched)
          const marks = new Map<string, string>();
          for (const { agent, harness } of [...(used.get(found.id) ?? []), found]) {
            const account = agent === null ? undefined : accounts.get(agent);
            const key = account ?? harness;
            if (marks.has(key) === false) marks.set(key, account === undefined ? harness : agent!);
          }
          const providers = [...marks.values()];
          const { archive, delete: deleteAfter } = agesOf(found, settings);
          const dueAt = found.archived && archive !== 'never' && deleteAfter !== 'never' ? familyClock(found).lastActiveAt + deleteAfter * DAY : null;
          const kept = found.keptAt !== null && dueAt !== null && clock.now() >= dueAt; // a session the clock no longer considers (ages raised or never) is not kept
          const { branch, ...view } = data.view(found);
          const row = summary(found);
          // a worktree shows the branch checked out in it now: the agent may have moved it off the one it was cut with
          const workspace = row.workspace.kind === 'worktree' && branch !== null ? { ...row.workspace, branch } : row.workspace;
          return { ...row, workspace, providers, live: lives.has(found.id), turn: lives.get(found.id)?.turn !== undefined, kept, deleteAt: kept ? null : dueAt, ...activity(found.id), ...view, background: lives.get(found.id)?.background ?? [] };
        }),
        newDrafts: archived
          ? []
          : db
              .select()
              .from(newSessionDrafts)
              .orderBy(desc(newSessionDrafts.updatedAt))
              .all()
              .map((d) => ({ id: d.id, text: d.text, files: d.files ?? [], references: d.references ?? [], plan: d.plan, updatedAt: d.updatedAt })),
      };
    },

    async open({ agent: named, folder, options: given, worktree }: { agent?: string; folder: string; options?: Record<string, string>; worktree?: { from: string; name?: string } }) {
      const { agent, options } = await startingWith(named, given);
      const chosen = listed().find((candidate) => candidate.name === agent);
      if (chosen === undefined) throw new ChatRefused('agent.unknown', `There is no chat agent named "${agent}"`, { agent });
      const real = checkNewSessionFolder(folder, carrierHome());
      const launch = launchOf(chosen);
      const chosenOptions = { [ACCESS]: FREE, ...(chosen.model && { model: chosen.model }), ...chosen.options, ...currentOptions(options ?? {}) };
      const made = worktree === undefined ? undefined : await exclusive(() => createWorktree(git, real, worktree));
      let conversation: ChatConversation | undefined;
      let created: typeof sessions.$inferSelect;
      const sessionId = randomUUID(); // before the runner opens: its MCP token belongs to this session
      const issued = issueMcp(sessionId);
      // One step: a worktree whose session could not be created is taken away again.
      try {
        conversation = await openConversation(launch, { folder: made?.path ?? real, options: chosenOptions, mcp: issued.args });
        for (const [id, value] of Object.entries(chosenOptions)) checkOption(conversation.options, id, value);
        const now = clock.now();
        created = db
          .insert(sessions)
          .values({
            id: sessionId,
            agent: chosen.name,
            harness: launch.harness,
            folder: made?.path ?? real,
            ...(made !== undefined && { workspaceKind: 'worktree', worktreeBranch: made.branch, worktreeFrom: made.from, worktreeBase: made.base, worktreePath: made.path }),
            options: chosenOptions,
            nativeId: conversation.nativeId ?? null,
            createdAt: now,
            lastActiveAt: now,
          })
          .returning()
          .get();
      } catch (error) {
        revoke(issued.invocationId);
        await conversation?.close().catch((closing) => log.error('closing a refused conversation failed', closing));
        if (made !== undefined) await removeWorktree(git, made);
        throw error;
      }
      attach(created.id, conversation, issued.invocationId);
      return { session: summary(created), options: conversation.options };
    },

    /**
     * Opens a session from a plan: it exists at once as `preparing`, and the steps run in the background and record their events.
     */
    async openPlan({ plan: requested, device }: { plan: PlanRequest; device?: ConnectedDevice }, creator?: Partial<Pick<typeof sessions.$inferInsert, 'createdBySessionId' | 'creatorRequestId' | 'creatorTold' | 'originServerId' | 'originSessionId' | 'originRequestId'>>) {
      if (requested.text.length > chatCaps.message) throw new ChatRefused('session.message.tooLong', `That message has ${requested.text.length} characters; the most a message can have is ${chatCaps.message}`, { length: requested.text.length, max: chatCaps.message });
      const { agent, options } = await startingWith(requested.agent, requested.options);
      const asked: Plan = { ...requested, agent, ...(options !== undefined && { options }), ...(device !== undefined && { device }) };
      const id = randomUUID();
      const target = targetOf(asked, id);
      const now = clock.now();
      checkReferences(id, asked.references ?? []);
      const plan = { ...asked, text: claimAttachments(asked.text, id) };
      const created = db
        .insert(sessions)
        .values({ id, agent: target.launch.chosen.name, harness: target.launch.harness, folder: target.folder, scratch: plan.workspace.kind === scratchKind && plan.call === undefined, call: plan.call !== undefined, plan, title: titleOf(plan.text) || null, titleSource: 'first_line', state: 'preparing', createdAt: now, lastActiveAt: now, reaches: sessionIdsIn(plan.references ?? []), ...creator })
        .returning()
        .get();
      rowChanged(created.id);
      begin(created.id, target, plan); // before the answer, so the host is never idle between the reply and the first step
      return { session: summary(created) };
    },

    /**
     * Forks an idle session at the end of one of its turns that `events` marks `forkable` (ADR 0082): a session of its own, `preparing`, with the agent and conversation
     * that ran the turn and, in a repository, a worktree with the files of that turn. The source is only read. It copies what was said up to the turn, so the fork
     * can hand it to another agent whatever becomes of the source. Nothing awaits before the session exists, so no check can go stale.
     */
    async fork({ sessionId, eventId }: { sessionId: string; eventId: number }) {
      const source = row(sessionId);
      refuseChild(sessionId, 'fork');
      notSwitching(sessionId);
      if (deleting.has(sessionId)) throw new ChatRefused('session.deleting', 'This session is being deleted');
      if (source.plan !== null || source.state === 'preparing' || restoring.has(sessionId)) throw new ChatRefused('session.fork.preparing', 'This session is being prepared; wait for it to finish, then fork it');
      if ((lives.get(sessionId)?.state ?? source.state) !== 'idle') throw new ChatRefused('session.fork.busy', 'This session is working or waiting for an approval; interrupt it or wait, then fork it');
      if (db.select({ id: chatEvents.id }).from(chatEvents).where(and(eq(chatEvents.id, eventId), eq(chatEvents.sessionId, sessionId), eq(chatEvents.kind, 'turn_end'))).get() === undefined) throw new ChatRefused('session.fork.unknownTurn', 'This session has no such turn');
      if (forkableEnds(source, [eventId]).has(eventId) === false) throw new ChatRefused('session.fork.notForkable', 'This session cannot be forked at that turn');
      const turn = db.select().from(chatTurns).where(and(eq(chatTurns.sessionId, sessionId), eq(chatTurns.endEventId, eventId))).get()!;
      const chosen = listed().find((candidate) => candidate.name === turn.agent);
      if (chosen === undefined) throw new ChatRefused('session.agentRemoved', `The agent "${turn.agent}" of this session is not configured any more`, { agent: turn.agent! });
      const launch = launchOf(chosen);
      const base = checkFolder(turn.snapshot === null ? source.folder : (source.worktreeBase ?? source.folder), carrierHome());
      const plan: ForkPlan = { fork: { snapshot: turn.snapshot, base, ...(source.worktreeFrom !== null && { from: source.worktreeFrom }), leftOut: turn.leftOut ?? [] } };
      const title = source.title || 'Untitled'; // a source whose title is not made yet or failed: a fork of "" would read as broken
      const number = db.select({ n: count() }).from(chatTurns).where(and(eq(chatTurns.sessionId, sessionId), lte(chatTurns.id, turn.id))).get()!.n;
      const words = `Forked from "${title}" at the end of its turn ${number}.`;
      const now = clock.now();
      const id = randomUUID();
      const created = db.transaction(() => {
        const inserted = db
          .insert(sessions)
          .values({
            id,
            agent: chosen.name,
            harness: launch.harness,
            folder: base,
            title: titleOf(`Fork: ${title}`),
            titleSource: 'renamed', // so no title is generated over it
            // the source's own choices, while they are of the agent that ran the turn
            options: { ...(chosen.model && { model: chosen.model }), ...chosen.options, ...(source.agent === chosen.name ? currentOptions(source.options ?? {}) : keptAccess(source.options ?? {})) },
            plan,
            forkedFromSessionId: sessionId,
            isPersonAway: true, // the turn it starts from may be of when they were away: its first message says where they are
            forkedAtEventId: eventId,
            forkPending: { nativeId: turn.nativeId, turnId: turn.providerTurnId! },
            state: 'preparing',
            createdAt: now,
            lastActiveAt: now,
          })
          .returning()
          .get();
        const said = db.select().from(chatEvents).where(and(eq(chatEvents.sessionId, sessionId), lte(chatEvents.id, eventId), ofKinds(['user', 'assistant', 'wake']))).orderBy(asc(chatEvents.id)).all();
        for (const event of said) db.insert(chatEvents).values({ sessionId: id, at: event.at, kind: 'inherited', data: event.kind === 'wake' ? { role: 'assistant', text: wakeText(event.data) } : { role: asMessage(event).kind, text: event.data.text } }).run();
        store(id, turn.snapshot === null
          ? { kind: 'notice', text: `${words} The files are not rewound: this fork works in the same folder, with the conversation alone.`, code: 'session.notice.forkedWithoutFiles', params: { title, turn: number } }
          : { kind: 'notice', text: words, code: 'session.notice.forked', params: { title, turn: number } });
        return inserted;
      });
      rowChanged(id);
      beginFork(id, launch, plan); // before the answer, so the host is never idle between the reply and the first step
      return { session: summary(created) };
    },

    /** Repeats the steps of a failed preparation that did not finish; what was made (the worktree, the checkout) is reused. */
    async retryPreparation({ sessionId, device }: { sessionId: string; device?: ConnectedDevice }) {
      const current = row(sessionId);
      if (current.state === 'preparing') throw new ChatRefused('session.retry.preparing', 'This session is still being prepared, so there is nothing to try again');
      if (current.plan === null || preparing.has(sessionId)) throw new ChatRefused('session.retry.notFailed', 'This session is not in a failed preparation, so there is nothing to try again');
      if (deleting.has(sessionId)) throw new ChatRefused('session.deleting', 'This session is being deleted');
      const { plan } = current;
      let kept: Plan | ForkPlan = plan;
      let start: () => void;
      if ('fork' in plan) {
        const chosen = listed().find((candidate) => candidate.name === current.agent);
        if (chosen === undefined) throw new ChatRefused('session.agentRemoved', `The agent "${current.agent}" of this session is not configured any more`, { agent: current.agent });
        const launch = launchOf(chosen);
        start = () => beginFork(sessionId, launch, plan);
      } else {
        const { device: _before, ...asked } = plan;
        const again: Plan = { ...asked, ...(device !== undefined && { device }) }; // the person may retry it from another place
        kept = again;
        const target = targetOf(again, sessionId);
        start = () => begin(sessionId, target, again);
      }
      const updated = db.update(sessions).set({ plan: kept, state: 'preparing', lastActiveAt: clock.now() }).where(eq(sessions.id, sessionId)).returning().get();
      rowChanged(sessionId);
      start();
      return { session: summary(updated) };
    },

    /** Stops the step that is running and deletes the session as a delete does, its worktree with it; answers the plan, for the app to put back in the draft. */
    async cancelPreparation({ sessionId }: { sessionId: string }) {
      const restoration = restoring.get(sessionId);
      if (restoration !== undefined) {
        restoration.abort.abort(); // a worktree coming back: the session stays, only the action that runs stops
        await restoration.done.catch(() => undefined); // the open that asked for it answers with the refusal
        return { plan: null };
      }
      const { state, plan } = row(sessionId);
      if (state !== 'preparing') throw new ChatRefused('session.cancel.notPreparing', 'This session is not being prepared, so there is nothing to cancel');
      deleting.add(sessionId); // a retry or a resume that comes in meanwhile is refused
      let released = plan === null || 'fork' in plan ? null : plan; // a fork has no draft to go back to
      try {
        const running = preparing.get(sessionId);
        running?.abort.abort();
        await running?.done;
        await close({ sessionId }); // the agent that waits to answer the first message
        updateRow(sessionId, { state: 'idle' });
        if (released !== null) released = { ...released, text: releaseAttachments(released.text, sessionId) }; // the draft keeps its files
        await deleteSession({ sessionId });
      } finally {
        deleting.delete(sessionId);
      }
      if (released === null) return { plan: null };
      const { device: _, ...draft } = released; // the client sent no device
      return { plan: draft };
    },

    agentOptions: offerOf,

    /** Opens a closed session again from its stored native id, folder and options; a live one is just attached to. */
    async resume({ sessionId }: { sessionId: string }) {
      refuseChild(sessionId, 'resume');
      notSwitching(sessionId);
      const inFlight = closing.get(sessionId);
      if (inFlight !== undefined) await inFlight; // an agent of this session that is still ending; with none, nothing awaits and the checks below run in the same turn
      // read after that wait: a reopen writes the options it opens with while the old agent ends
      const current = row(sessionId);
      if (current.plan !== null) throw new ChatRefused('session.preparationUnfinished', 'This session did not finish preparing');
      const present = lives.get(sessionId);
      if (present !== undefined) return { session: summary(current), options: present.conversation.options };
      if (deleting.has(sessionId)) throw new ChatRefused('session.deleting', 'This session is being deleted');
      const chosen = listed().find((candidate) => candidate.name === current.agent);
      if (chosen === undefined) throw new ChatRefused('session.agentRemoved', `The agent "${current.agent}" of this session is not configured any more`, { agent: current.agent });
      const launch = launchOf(chosen);
      const folder = await folderOf(current);
      // a session that never got a native id (nothing was said) has nothing to resume: it starts again, as it was opened
      const issued = issueMcp(sessionId);
      let conversation: ChatConversation;
      try {
        // the agent's own defaults under what the session kept: a row from before options were stored (a plan's) wakes on them, not on the provider's
        conversation = await reopen(current, launch, { folder, options: { ...(chosen.model && { model: chosen.model }), ...chosen.options, ...currentOptions(current.options ?? {}) }, mcp: issued.args });
      } catch (error) {
        revoke(issued.invocationId);
        throw error;
      }
      if (lives.has(sessionId)) {
        // another client resumed it while this one waited for the provider: only this one's token goes
        revoke(issued.invocationId);
        await conversation.close();
        return { session: summary(row(sessionId)), options: lives.get(sessionId)!.conversation.options };
      }
      if (deleting.has(sessionId) || !exists(sessionId)) {
        // the session was deleted (or is being) while this one waited for the provider: nothing may stay attached to its folder
        revoke(issued.invocationId);
        await conversation.close();
        throw new ChatRefused('session.deleting', 'This session is being deleted');
      }
      if (current.workspaceKind === 'worktree' && (clearing.has(sessionId) || existsSync(folder) === false)) {
        // the clock's cleanup took the worktree folder while the provider opened: the agent may not stay in a folder that is going
        revoke(issued.invocationId);
        await conversation.close();
        throw new ChatRefused('worktree.cleanedUp', 'This session\'s worktree folder was being cleaned up; open it again to bring it back');
      }
      attach(sessionId, conversation, issued.invocationId);
      if (conversation.startedOver) {
        // The dead id goes: with it kept, every wake that closes before a first message would try it again and say this again. The notice keeps it.
        store(sessionId, { kind: 'notice', text: 'The agent could not find this conversation, so this is a new one in the same folder: it does not remember what is above.', code: 'session.notice.conversationLost', params: {}, ...(current.nativeId !== null && { lostNativeId: current.nativeId }) });
        updateRow(sessionId, { nativeId: null });
        return { session: summary(row(sessionId)), options: conversation.options };
      }
      return { session: summary(current), options: conversation.options };
    },

    send({ sessionId, text: written, command, references = [], steer, unheard, device }: { sessionId: string; text: string; command?: string; references?: Reference[]; steer?: boolean; unheard?: string; device?: ConnectedDevice }): Record<string, never> | Promise<Record<string, never>> {
      let text = written;
      // a command goes as it is: its provider reads what follows the name
      const worded = () => (command === undefined ? withContext(wordsFor(text, references, titleNow), whereIs(sessionId, device), unheard === undefined ? undefined : { kind: 'interrupted', unheard }) : wordsFor(text, references, titleNow));
      refuseChild(sessionId, 'send');
      if (text.length > chatCaps.message) throw new ChatRefused('session.message.tooLong', `That message has ${text.length} characters; the most a message can have is ${chatCaps.message}`, { length: text.length, max: chatCaps.message });
      notSwitching(sessionId);
      const current = row(sessionId);
      const live = lives.get(sessionId);
      // a session being prepared has no agent yet, or one whose first answer decides whether the preparation worked: the message waits in the client's queue
      if (steer === true && (current.state === 'preparing' || live?.awaitingAnswer === true)) throw new ChatRefused('session.notSteerable', 'This turn cannot be steered right now');
      if (live === undefined) throw new ChatRefused('session.closed', 'This session is closed');
      if (steer === true) {
        if (live.state === 'waiting_approval' || live.approvals.size > 0 || command !== undefined) throw new ChatRefused('session.notSteerable', 'This turn cannot be steered right now');
        const steered = live.turn;
        if (steered !== undefined) {
          const steerTurn = live.conversation.steer;
          if (steerTurn === undefined) throw new ChatRefused('session.notSteerable', 'This turn cannot be steered right now');
          checkReferences(sessionId, references);
          text = claimAttachments(text, sessionId);
          if (text.length > chatCaps.message) throw new ChatRefused('session.message.tooLong', `That message has ${text.length} characters; the most a message can have is ${chatCaps.message}`, { length: text.length, max: chatCaps.message });
          const message = worded();
          return (async () => {
            try {
              await steerTurn.call(live.conversation, message);
            } catch (error) {
              if (error instanceof ChatRefused) throw error;
              log.error('steering a turn failed', error);
              throw new ChatRefused('session.deliveryFailed', 'The message could not be delivered to the agent');
            }
            toldWhere(sessionId, device);
            if (lives.get(sessionId) !== live) throw new ChatRefused('session.closed', 'This session is closed');
            const currentRow = row(sessionId);
            const patch: Partial<typeof sessions.$inferInsert> = { lastActiveAt: clock.now() };
            if (currentRow.title === null) {
              patch.title = titleOf(text);
              patch.titleSource = 'first_line';
            }
            if (currentRow.draft !== null) patch.draft = null;
            updateRow(sessionId, patch);
            reach(sessionId, sessionIdsIn(references));
            // a turn that ended before the steer reached it is followed by one the message opens, which is no steer
            store(sessionId, { kind: 'user', text, ...(references.length > 0 && { references }), ...(live.turn === steered && { steered: true as const }) });
            if (live.turn !== undefined) live.turn.byPerson = true;
            return {};
          })();
        }
      }
      // open while only subagents run (the turn is closed): the SDK takes the message as a turn of its own and the background work goes on
      if (starting.has(sessionId) || (live.state !== 'idle' && (live.state !== 'working' || live.turn !== undefined))) throw new ChatRefused('session.answering', 'The agent is still answering');
      // a command is named by the id the session listed; what the person sees of it is a slash and its name, whatever the provider does with it
      const invoked = command === undefined ? undefined : live.conversation.commands.find((candidate) => candidate.id === command);
      if (command !== undefined && invoked === undefined) throw new ChatRefused('session.command.unknown', 'This session does not list that command');
      checkReferences(sessionId, references);
      // a message from another session had its permission lowered, and the person writing gives it its own back (ADR 0090). Not under work that is
      // still running in the background, which closing would end: that message runs lowered too.
      if (current.ownOptions !== null && live.tasks.size === 0 && live.background.length === 0) {
        return reopenWith(sessionId, current.ownOptions, null).then(() => api.send({ sessionId, text: written, command, references, steer, unheard, device }));
      }
      const dispatch = () => {
        text = claimAttachments(text, sessionId);
        const shown = invoked === undefined ? text : `/${invoked.name}${text === '' ? '' : ` ${text}`}`;
        if (shown.length > chatCaps.message) throw new ChatRefused('session.message.tooLong', `That message has ${shown.length} characters; the most a message can have is ${chatCaps.message}`, { length: shown.length, max: chatCaps.message });
        const currentRow = row(sessionId);
        const patch: Partial<typeof sessions.$inferInsert> = {};
        if (currentRow.title === null) {
          patch.title = titleOf(shown);
          patch.titleSource = 'first_line';
        }
        if (currentRow.draft !== null) patch.draft = null;
        if (Object.keys(patch).length > 0) updateRow(sessionId, patch); // read now: a rename may have come in while the state was taken
        reach(sessionId, sessionIdsIn(references));
        deliver(sessionId, live, shown, worded(), invoked, { byPerson: true, ...(references.length > 0 && { references }) });
        if (command === undefined) toldWhere(sessionId, device);
        return {};
      };
      if (needsStart(sessionId, current.folder) === false) return dispatch();
      // busy from here, so a second message, an archive and a delete are refused while the state is taken
      starting.add(sessionId);
      touch(sessionId, live, 'working');
      return takeStart(sessionId, current.folder).then(() => {
        starting.delete(sessionId);
        // closed while the state was taken: nothing was sent
        if (lives.get(sessionId) !== live) throw new ChatRefused('session.closed', 'This session is closed');
        touch(sessionId, live, 'idle');
        return dispatch();
      });
    },

    /** Passes the person's choice for a pending approval to the agent; the adapter says it was answered and the host records that. */
    answer({ sessionId, approvalId, choiceId, answers }: { sessionId: string; approvalId: string; choiceId: string; answers?: Record<string, string> }) {
      notSwitching(sessionId);
      row(sessionId);
      const live = lives.get(sessionId);
      if (live === undefined) throw new ChatRefused('session.closed', 'This session is closed');
      const approval = live.approvals.get(approvalId);
      if (approval === undefined) throw new ChatRefused('session.approval.notPending', 'That approval is not pending: it is unknown or was already answered');
      if (approval.choices.some((choice) => choice.id === choiceId) === false) {
      const offers = approval.choices.map((choice) => choice.id).join(', ');
      throw new ChatRefused('session.approval.choiceUnknown', `"${choiceId}" is not one of the choices: ${offers}`, { choice: choiceId, offers });
    }
      if (approval.questions === undefined && answers !== undefined) throw new ChatRefused('session.approval.noQuestions', 'That approval asks no questions, so it takes no answers');
      if (approval.questions !== undefined && choiceId === 'allow') {
        if (answers === undefined) throw new ChatRefused('session.approval.needsAnswers', 'Answer the questions first');
        const stray = Object.keys(answers).find((key) => approval.questions!.some((q) => q.question === key) === false);
        if (stray !== undefined) throw new ChatRefused('session.approval.questionUnknown', `"${stray}" is not one of the questions`, { question: stray });
      }
      live.approvals.delete(approvalId); // before the agent hears it, so a second answer finds nothing
      try {
        live.conversation.answer(approvalId, choiceId, answers);
      } catch (error) {
        live.approvals.set(approvalId, approval);
        if (error instanceof ChatRefused) throw error;
        log.error('an answer could not be delivered to the agent', error);
        throw new ChatRefused('session.approval.deliveryFailed', 'The answer could not be delivered to the agent');
      }
      return {};
    },

    async interrupt({ sessionId, keepBackground }: { sessionId: string; keepBackground?: boolean }) {
      notSwitching(sessionId);
      row(sessionId);
      const live = lives.get(sessionId);
      if (live?.turn === undefined) {
        // no turn to end, but what the agent waits for in the background can be stopped: that is what the person sees as the session working
        if (live !== undefined && keepBackground !== true) await Promise.all(live.background.map((task) => live.conversation.stopTask?.(task.id).catch((error) => log.error('stopping a background task failed', error))));
        return {};
      }
      try {
        await live.conversation.interrupt();
      } catch (error) {
        log.error('interrupting a conversation failed', error);
      }
      // The adapter says the turn ended; if it did not, the interrupt still did, so the host records it.
      if (live.turn !== undefined) onEvent(sessionId, live, { kind: 'turn_end', outcome: 'interrupted' });
      return {};
    },

    /** Stops one subagent or one background task of the live session; its turn goes on. The row ends when the agent says the task stopped, not here. */
    async stopTask({ sessionId, taskId }: { sessionId: string; taskId: string }) {
      row(sessionId);
      const live = lives.get(sessionId);
      if (live === undefined) throw new ChatRefused('session.closed', 'This session is closed');
      if (live.conversation.stopTask === undefined) throw new ChatRefused('session.task.stopUnsupported', 'This session cannot stop a task');
      if (live.tasks.has(taskId) === false && live.background.some((task) => task.id === taskId) === false) throw new ChatRefused('session.task.notRunning', 'That task is not running');
      try {
        await live.conversation.stopTask(taskId);
      } catch (error) {
        log.error('stopping a task failed', error);
        throw new ChatRefused('session.task.stopFailed', 'The task could not be stopped');
      }
      return {};
    },

    async setOption({ sessionId, option, value }: { sessionId: string; option: string; value: string }) {
      refuseChild(sessionId, 'setOption');
      notSwitching(sessionId);
      const live = lives.get(sessionId);
      if (live === undefined) throw new ChatRefused('session.closed', 'This session is closed');
      checkOption(live.conversation.options, option, value);
      renew(sessionId);
      try {
        await live.conversation.setOption(option, value);
      } catch (error) {
        if (error instanceof ChatRefused) throw error;
        log.error('an option could not be changed', error);
        throw new ChatRefused('session.option.changeFailed', `The option "${option}" could not be changed`, { option });
      }
      const { ownOptions } = row(sessionId);
      if (ownOptions !== null) db.update(sessions).set({ ownOptions: { ...ownOptions, [option]: value } }).where(eq(sessions.id, sessionId)).run();
      return { options: live.conversation.options };
    },

    /**
     * `reasoning` is the client asking for the `reasoning` events: one that does not keeps getting the events it knew.
     * `lists` is the `listsRev` the client already has: the options and the commands, which are most of the reply and almost never change, are left
     * out while it is the current one (`listsUnchanged`), and a client that sends none gets them every time.
     * `summary` is the `summaryRev` the client has: the session's summary is left out while it is the current one.
     * `streamed` is what the client holds of the message being written: `streaming` answers only the characters after `length` when `id` is that message and it has not got shorter, else the whole of it.
     * With `before` (an id, or `end` for the newest) the reply is the `limit` events immediately before it, oldest first, and none from the first held-back event on;
     * `more` says whether the session has events (of the kinds a read answers) older than the first one answered; `dbId` says which database answered.
     * `cursor` is the id of the last event answered, or `after` when there is none newer, or, in a read with no `kinds`, `since` or `until`, the newest event this read could answer when that is below `after`.
     * `since` and `until` keep the events stored in that interval, `kinds` those kinds, all with `after`, `before` and `limit`; a page is also cut when its events pass `PAGE_BYTES` (`fitting`).
     */
    events({ sessionId, after, before, since, until, kinds, limit, reasoning = false, lists, summary: summaryHeld, streamed }: { sessionId: string; after?: number; before?: number | 'end'; since?: number; until?: number; kinds?: string[]; limit: number; reasoning?: boolean; lists?: string; summary?: string; streamed?: { id: number; length: number } }) {
      if (after !== undefined && before !== undefined) throw new ChatRefused('events.rangeConflict', 'Ask for the events after an id or before one, not both');
      const unknown = kinds?.find((kind) => STORED_KINDS.includes(kind) === false);
      if (unknown !== undefined) throw new ChatRefused('events.unknownKind', `The service does not store events of kind ${unknown}`, { kind: unknown });
      const current = row(sessionId);
      renew(sessionId);
      // a held-back event and what follows it are in no page
      const heldFrom = unmarked.size === 0 ? undefined : db.select({ id: min(chatEvents.id) }).from(chatEvents).where(and(eq(chatEvents.sessionId, sessionId), inArray(chatEvents.id, [...unmarked]))).get()?.id ?? undefined;
      const wanted = and(eq(chatEvents.sessionId, sessionId), notInArray(chatEvents.kind, reasoning ? ['inherited'] : ['inherited', 'reasoning']), kinds === undefined ? undefined : inArray(chatEvents.kind, kinds), ...stored(since, until), heldFrom === undefined ? undefined : lt(chatEvents.id, heldFrom));
      let rows: (typeof chatEvents.$inferSelect)[];
      if (before === undefined) rows = fitting(db.select().from(chatEvents).where(and(wanted, gt(chatEvents.id, after ?? 0))).orderBy(asc(chatEvents.id)).limit(limit).all());
      else rows = fitting(db.select().from(chatEvents).where(and(wanted, lt(chatEvents.id, before === 'end' ? Number.MAX_SAFE_INTEGER : before))).orderBy(desc(chatEvents.id)).limit(limit).all()).reverse();
      const older = rows[0]?.id ?? (before === undefined ? (after ?? 0) + 1 : 0);
      // with nothing after `after` the cursor is the newest event this read could answer when that is below `after`, so a client that holds more than the database has (one restored from a backup) can tell
      const unfiltered = before === undefined && kinds === undefined && since === undefined && until === undefined;
      const cursor = rows.at(-1)?.id ?? (unfiltered ? Math.min(after ?? 0, db.select({ id: max(chatEvents.id) }).from(chatEvents).where(wanted).get()?.id ?? 0) : after ?? 0);
      const more = db.select({ id: chatEvents.id }).from(chatEvents).where(and(wanted, lt(chatEvents.id, older))).limit(1).get() !== undefined;
      const forkable = forkableEnds(current, rows.filter(({ kind }) => kind === 'turn_end').map(({ id }) => id));
      const live = lives.get(sessionId);
      const options = live?.conversation.options ?? [];
      const commands = live?.conversation.commands ?? [];
      const listsRev = createHash('sha1').update(JSON.stringify([options, commands])).digest('hex').slice(0, 16);
      const facts = { ...summary(current), live: live !== undefined, turn: live?.turn !== undefined, background: live?.background ?? [], clearedWork: current.clearedWork?.length ?? 0 };
      const summaryRev = createHash('sha1').update(JSON.stringify(facts)).digest('hex').slice(0, 16);
      const text = live?.streaming ?? '';
      const from = streamed !== undefined && streamed.id === live?.streamId && streamed.length <= text.length ? streamed.length : 0;
      return {
        // an option event's data has the option's own `id`, which must not take the place of the row's: a client reads `id` as the cursor
        events: rows.map(({ id, at, kind, data }) => (kind === 'option' ? { id, at, kind, option: data.id, value: data.value } : { id, at, kind, ...data, ...(forkable.has(id) && { forkable: true }) })),
        cursor,
        more,
        dbId,
        // what a row of `list` says of whether the session runs, so a client that reads `events` asks for no list
        summaryRev,
        session: summaryHeld === summaryRev ? undefined : facts,
        streaming: { id: live?.streamId ?? 0, from, text: text.slice(from) },
        progress: progress.get(sessionId) ?? null,
        approvals: [...(live?.approvals.values() ?? [])],
        listsRev,
        // the keys are named in both replies so they have one type; JSON drops the undefined ones
        ...(lists === listsRev ? { listsUnchanged: true as const, options: undefined, commands: undefined } : { listsUnchanged: undefined, options, commands }),
      };
    },

    /** The finished subagents and processes of the whole session, which `events` gives only as far as a client has read. `clearedWork` of the summary changes when this has to be read again. */
    endedWork({ sessionId }: { sessionId: string }) {
      const { clearedWork } = row(sessionId);
      renew(sessionId);
      return { events: endedWorkEvents(db, sessionId), cleared: clearedWork ?? [] };
    },

    clearWork({ sessionId, ids }: { sessionId: string; ids: string[] }) {
      updateRow(sessionId, { clearedWork: withCleared(row(sessionId).clearedWork, ids) });
      return {};
    },

    close: async ({ sessionId }: { sessionId: string }) => {
      notSwitching(sessionId);
      return close({ sessionId });
    },

    switchAgent,

    /** Sets or clears the archived mark. A live idle session is closed first; a working or waiting one is refused. */
    async archive({ sessionId, archived }: { sessionId: string; archived: boolean }) {
      refuseChild(sessionId, archived ? 'archive' : 'restore');
      const previousDraft = archived ? row(sessionId).draft : null;
      if (archived) await settle(sessionId, 'archive');
      else row(sessionId);
      updateRow(sessionId, { archived, ...(archived ? { draft: null } : { lastActiveAt: clock.now(), keptAt: null }) });
      if (previousDraft?.files?.length) cleanupUnreferencedDraftFiles(previousDraft.files);
      if (archived) wakeCreatorSoon(sessionId); // the wakes it was owed become notices
      return {};
    },

    /** Sets or clears the unsent composer draft of an existing session (ADR 0110). */
    setDraft({ sessionId, draft }: { sessionId: string; draft: { text: string; files?: DraftAttachment[]; references?: DraftReference[]; updatedAt?: number } | null }) {
      const existing = row(sessionId).draft;
      const files = draft?.files ?? [];
      const references = draft?.references ?? [];
      const hasContent = draft !== null && (draft.text.trim().length > 0 || files.length > 0);
      const next: SessionDraftData | null = hasContent
        ? {
            text: draft.text,
            ...(files.length > 0 && { files }),
            ...(references.length > 0 && { references }),
            updatedAt: draft.updatedAt ?? clock.now(),
          }
        : null;
      // last-write-wins: ignore an older write arriving out of order when setting a draft
      if (next !== null && existing !== null && next.updatedAt < existing.updatedAt) return { draft: existing };
      updateRow(sessionId, { draft: next });
      return { draft: next };
    },

    /** Creates or updates an unsent New session draft on this host (ADR 0110). */
    saveNewDraft({ draftId, text, files = [], references = [], plan, updatedAt }: { draftId?: string; text: string; files?: DraftAttachment[]; references?: DraftReference[]; plan: NewSessionDraftPlan; updatedAt?: number }) {
      const id = draftId ?? randomUUID();
      const existing = db.select().from(newSessionDrafts).where(eq(newSessionDrafts.id, id)).get();
      const hasContent = text.trim().length > 0 || files.length > 0;
      if (hasContent === false) {
        if (existing !== undefined) {
          db.delete(newSessionDrafts).where(eq(newSessionDrafts.id, id)).run();
          changes.sessionsChanged();
        }
        return { draft: null };
      }
      const nextUpdatedAt = updatedAt ?? clock.now();
      if (existing !== undefined && nextUpdatedAt < existing.updatedAt) {
        return { draft: { id: existing.id, text: existing.text, files: existing.files ?? [], references: existing.references ?? [], plan: existing.plan, updatedAt: existing.updatedAt } };
      }
      const record = { id, text, files: files.length > 0 ? files : null, references: references.length > 0 ? references : null, plan, updatedAt: nextUpdatedAt };
      db.insert(newSessionDrafts)
        .values(record)
        .onConflictDoUpdate({ target: newSessionDrafts.id, set: { text: record.text, files: record.files, references: record.references, plan: record.plan, updatedAt: record.updatedAt } })
        .run();
      changes.sessionsChanged();
      return { draft: { id, text, files, references, plan, updatedAt: nextUpdatedAt } };
    },

    /** Deletes a New session draft from this host (ADR 0110). Pending files are left for `sweepPending` so Undo can restore them safely. */
    deleteNewDraft({ draftId }: { draftId: string }) {
      const existing = db.select().from(newSessionDrafts).where(eq(newSessionDrafts.id, draftId)).get();
      if (existing === undefined) return {};
      db.delete(newSessionDrafts).where(eq(newSessionDrafts.id, draftId)).run();
      changes.sessionsChanged();
      return {};
    },

    /** Attachment ids currently referenced by any session draft or New session draft, so `sweepPending` spares them. */
    draftAttachmentIds(): Set<string> {
      return activeDraftAttachmentIds();
    },

    /** Sets or clears the pinned mark (ADR 0103): the person's, so it is fine while the session works. */
    pin({ sessionId, pinned }: { sessionId: string; pinned: boolean }) {
      row(sessionId);
      updateRow(sessionId, { pinned });
      return {};
    },

    /** Snoozes the session until a time in ms, or clears the snooze with `null`; the clock that wakes it is the client's reading of this time. */
    snooze({ sessionId, until }: { sessionId: string; until: number | null }) {
      row(sessionId);
      updateRow(sessionId, { snoozedUntil: until });
      return {};
    },

    /** Marks the session seen at a time in ms; 0 marks it unread. What was seen never goes back otherwise: a client that read an older list does not undo what another one saw. */
    seen({ sessionId, at }: { sessionId: string; at: number }) {
      const { seenAt } = row(sessionId);
      updateRow(sessionId, { seenAt: at === 0 ? 0 : Math.max(seenAt ?? 0, at) });
      return {};
    },

    /** Keeps how long a voice call lasted, which only the app that held it knows. */
    endCall({ sessionId, seconds }: { sessionId: string; seconds: number }) {
      if (!row(sessionId).call) throw new ChatRefused('session.unknown', 'There is no such session');
      updateRow(sessionId, { callSeconds: seconds });
      return {};
    },

    /**
     * Gives the session of a voice call the end of other sessions' turns, or what they wait for, as one turn for its agent to tell aloud. The app asks for it when nobody is talking.
     * It is not the person's turn: until they answer, its agent can read those sessions but not write to them, stop them or create others.
     */
    async tellCall({ sessionId, about }: { sessionId: string; about: string[] }) {
      if (!row(sessionId).call) throw new ChatRefused('session.unknown', 'There is no such session');
      const news = [...new Set(about)].flatMap((id) => {
        const { title: named, parentSessionId } = row(id);
        if (parentSessionId !== null || id === sessionId) return [];
        const title = named || 'Untitled';
        const waits = lives.get(id)?.approvals.values().next().value;
        const { state, message = '' } = lastTurn(id);
        // it went on meanwhile, or the person stopped it: nothing to tell
        if (waits === undefined && ((lives.get(id)?.state ?? row(id).state) !== 'idle' || state === 'interrupted')) return [];
        const outcome = waits !== undefined ? ('needs_you' as const) : state === 'done' ? ('ok' as const) : ('failed' as const);
        const said = clean(waits !== undefined ? (waits.questions?.map(({ question }) => question).join('\n') ?? [waits.tool, waits.arg].filter(Boolean).join(' ')) : outcome === 'ok' ? message : stopReason(id), CHILD_MESSAGE);
        return [{ id, title, outcome, said }];
      });
      if (news.length === 0) return { told: false };
      if (!lives.has(sessionId)) await api.resume({ sessionId });
      const live = lives.get(sessionId);
      if (live === undefined || live.state !== 'idle' || live.turn !== undefined) throw new ChatRefused('session.send.busy', 'That session is working or waiting for an approval; wait for it, or stop it if the person asks');
      reach(sessionId, news.map(({ id }) => id));
      const text = withContext('', ...news.map(({ id, title, outcome, said }): Context => ({ kind: 'news', session: { id, title }, outcome, said })));
      const wakes = news.map(({ id, title, outcome, said }): Extract<ChatEvent, { kind: 'wake' }> => {
        const rest = { outcome, session: id, title, answer: said };
        return outcome === 'needs_you' ? { kind: 'wake', code: 'session.notice.needsYou', params: { title }, text: `The session "${title}" waits for you.`, ...rest }
          : outcome === 'ok' ? { kind: 'wake', code: 'session.notice.turnFinished', params: { title }, text: `The session "${title}" finished its turn.`, ...rest }
          : { kind: 'wake', code: 'session.notice.turnFailed', params: { title }, text: `The session "${title}" stopped with an error.`, ...rest };
      });
      // the rows the conversation shows, before the turn that tells them
      for (const { id, title, outcome, said } of news) store(sessionId, { kind: 'handback', session: id, title, run: false, outcome, answer: said });
      deliver(sessionId, live, text, text, undefined, { wake: wakes });
      return { told: true };
    },

    /** Sets the title (first line, cut like an automatic one); fine while the session works. The first message only names an untitled session, so it never replaces this. */
    rename({ sessionId, title }: { sessionId: string; title: string }) {
      refuseChild(sessionId, 'rename');
      const named = titleOf(title);
      if (named === '') throw new ChatRefused('title.empty', 'A title cannot be empty');
      updateRow(sessionId, { title: named, titleSource: 'renamed' });
      return {};
    },

    /** Writes the session's title again from its first message and first reply with the chosen text generator, over any title (the person asked); answers it. Refused in words, with the title as it was, when the generator gives none. */
    async regenerateTitle({ sessionId }: { sessionId: string }) {
      refuseChild(sessionId, 'retitle');
      const first = firstMessage(sessionId);
      if (first === undefined || first.text.trim() === '') throw new ChatRefused('title.noMessage', 'This session has no message to write a title from yet');
      let title: string;
      try {
        title = await generateTitle(sessionId, first.text, firstReply(sessionId, first.id));
      } catch (error) {
        throw new ChatRefused('title.writeFailed', `Could not write a title: ${error instanceof TextGeneratorFailed ? error.message : 'the text generator failed'}`);
      }
      updateRow(sessionId, { title, titleSource: 'generated' });
      return { title };
    },

    /** Starts writing a title with the chosen text generator for every session of the list and the archive whose title is still its first line, one at a time in the background, and answers how many it started. */
    regenerateTitles() {
      try {
        textGenerator.chosen?.();
      } catch (error) {
        throw new ChatRefused(error instanceof TextGeneratorFailed ? 'title.writeAllFailed' : 'title.noGenerator', `Could not write titles: ${error instanceof TextGeneratorFailed ? error.message : 'no text generator is chosen; choose one in Providers'}`);
      }
      const candidates: { id: string; first: { id: number; text: string } }[] = [];
      for (const found of db.select().from(sessions).where(isNull(sessions.parentSessionId)).orderBy(desc(sessions.lastActiveAt)).all()) {
        if (deleting.has(found.id) || titleSourceOf(found) !== 'first_line') continue;
        const first = firstMessage(found.id);
        if (first !== undefined && first.text.trim() !== '') candidates.push({ id: found.id, first });
      }
      if (candidates.length > 0) {
        void (async () => {
          for (const { id, first } of candidates) {
            if (closed) return;
            const current = db.select().from(sessions).where(eq(sessions.id, id)).get();
            if (current === undefined || deleting.has(id) || titleSourceOf(current) !== 'first_line') continue;
            try {
              const title = await generateTitle(id, first.text, firstReply(id, first.id));
              if (closed) return;
              const latest = db.select().from(sessions).where(eq(sessions.id, id)).get();
              if (latest === undefined || deleting.has(id) || titleSourceOf(latest) !== 'first_line') continue;
              updateRow(id, { title, titleSource: 'generated' });
            } catch {
              if (closed) return;
              // already logged in generateTitle; skip and go on with the rest
            }
          }
        })();
      }
      return { started: candidates.length };
    },

    /** Where the session's title came from, for the automatic title and the bulk one: `first_line`, `generated` or `renamed`, null when it has no title. */
    titleSource: (sessionId: string) => titleSourceOf(row(sessionId)),

    /**
     * The clock's pass: archives each session left alone for `archiveAfterDays`, then deletes each archived one left alone for `deleteAfterDays`, sparing
     * (marking `keptAt`) one whose worktree holds unsaved work. A working, waiting or live one is looked at again on the next pass.
     */
    async applyClock(settings: LiveSettings) {
      const { worktreeCleanup } = settings;
      sweepOwnFolders(sessionsPlacesOf(carrierHome()).scratch);
      sweepOwnFolders(sessionsPlacesOf(carrierHome()).calls);
      const now = clock.now();
      for (const found of db.select().from(sessions).where(and(eq(sessions.archived, false), isNull(sessions.parentSessionId))).all()) {
        if (switching.has(found.id)) continue; // a switch is opening its new conversation; the next pass looks again
        const { lastActiveAt, live } = familyClock(found);
        if (idleFor({ state: found.state, lastActiveAt }, live, now, agesOf(found, settings).archive)) updateRow(found.id, { archived: true });
      }
      if (worktreeCleanup !== undefined) await cleanWorktrees(worktreeCleanup, now);
      for (const { id } of db.select().from(sessions).where(and(eq(sessions.archived, true), isNull(sessions.parentSessionId))).all()) {
        if (closed) return;
        try {
          // read again after each wait: the person may have restored or resumed it meanwhile, or the host may be shutting down
          const due = () => {
            if (closed) return undefined;
            const found = db.select().from(sessions).where(eq(sessions.id, id)).get();
            if (found?.archived !== true) return undefined;
            const { archive, delete: deleteAfter } = agesOf(found, settings);
            if (archive === 'never') return undefined; // with no archiving of its kind, nothing of it is deleted by the clock whatever the delete age says
            const { lastActiveAt, live } = familyClock(found);
            return idleFor({ state: found.state, lastActiveAt }, live, now, deleteAfter) ? found : undefined;
          };
          const found = due();
          if (found === undefined) continue;
          if (found.workspaceKind === 'worktree') {
            // one session at a time and just before deleting it, so a commit shared with one deleted a moment ago counts as lost
            const { dirty, unpushed } = await previewWorktree(git, { path: found.worktreePath!, branch: found.worktreeBranch!, from: found.worktreeFrom!, base: found.worktreeBase! }, [found.worktreeBranch!]);
            if (due() === undefined) continue;
            if (dirty > 0 || unpushed > 0) {
              if (found.keptAt === null) updateRow(id, { keptAt: now });
              continue;
            }
          }
          await deleteSession({ sessionId: id });
        } catch (error) {
          log.error('the clock could not delete a session; the next pass tries again', error); // git cannot read it, or it cannot be removed: left alone
        }
      }
    },

    /** Removes the session with all its events and turns. A live idle session is closed first; a working or waiting one is refused. */
    async delete(args: { sessionId: string }) {
      refuseChild(args.sessionId, 'delete');
      return deleteSession(args);
    },

    /** What deleting these sessions would discard: for each one in a worktree, its uncommitted files and the commits that exist nowhere else. An unknown id refuses the whole request. */
    async deletePreview({ sessionIds }: { sessionIds: string[] }) {
      const found = sessionIds.map(row);
      // A commit shared by two of them is lost with both, so each one's preview excludes every branch of the batch.
      const batch = found.flatMap(({ workspaceKind, worktreeBranch }) => (workspaceKind === 'worktree' ? [worktreeBranch!] : []));
      // One session after another: a worktree reads two git processes, and the preview is a one-off, not a hot path.
      const previews = [];
      for (const { id, workspaceKind, worktreeBranch, worktreeFrom, worktreeBase, worktreePath } of found) {
        previews.push({
          sessionId: id,
          worktree: workspaceKind === 'worktree' ? { path: worktreePath!, branch: worktreeBranch!, ...(await previewWorktree(git, { path: worktreePath!, branch: worktreeBranch!, from: worktreeFrom!, base: worktreeBase! }, batch)) } : null,
        });
      }
      return { sessions: previews };
    },

    /**
     * The worktrees of each project asked (up to a hundred folders, four read at a time, answered in the order asked): `{ folder, main, worktrees }`, or `{ folder, error }` for a folder that was refused, which does not fail the others.
     * A project's worktrees for its page: the main clone and each worktree git lists for the project's folder that is still on disk, wherever it lives, with its `kind`
     * (a session's, an epic's or a reviewer's under the engine's folders, or the person's own), joined to the session whose worktree it is (none for an orphan). Its age is the session's last activity, or the folder's modification time with no session.
     * Each worktree says its activity (its session is open, else it has uncommitted changes, else none) and its integration, the first that applies: its session's saved pull request
     * is merged (so a squash merge is not "not pushed"), its HEAD is in the remote default branch (`origin/HEAD`, never guessed), it has commits no other branch holds
     * (a detached HEAD's commits that no branch holds), its pull request is open or draft, closed, else pushed. The main clone says only whether it has uncommitted changes, commits on its branch that no remote holds, or neither,
     * which is what the app reads before it moves a project to the Trash.
     * It first refreshes, in one request, the saved state of the open or draft pull requests of these worktrees' sessions (archived ones too); with no answer from GitHub the saved state is used and the failure is logged.
     */
    async listProjectWorktrees({ folders }: { folders: string[] }): Promise<{ projects: ProjectWorktreesOf[] }> {
      const projects: ProjectWorktreesOf[] = [];
      for (let from = 0; from < folders.length; from += WORKTREES_PARALLEL) {
        projects.push(
          ...(await Promise.all(
            folders.slice(from, from + WORKTREES_PARALLEL).map(async (folder): Promise<ProjectWorktreesOf> => {
              try {
                return { folder, ...(await worktreesOf(folder)) };
              } catch (error) {
                // one folder refused (or failing) does not fail the others
                if (error instanceof ChatRefused) return { folder, error: { code: error.code, text: error.message, params: error.params } };
                log.error('could not read the worktrees of a project', error, { folder });
                return { folder, error: { code: 'request.internal', text: 'internal error', params: {} } };
              }
            }),
          )),
        );
      }
      return { projects };
    },

    /** The project page's worktrees and branches, see `project-refs.ts`. */
    listProjectRefs: projectRefs.list,
    checkProjectRefs: projectRefs.check,
    findFinishedRefs: projectRefs.finished,
    removeProjectRefs: projectRefs.remove,

    /** `carrier config`'s clean-up: the merged session worktrees' folders go, see `cleanup`. */
    cleanProjectWorktrees: ({ folder }: { folder: string }) => cleanup(folder),

    /**
     * Deletes the folder of a project from the disk and its entry from `projects.json`, for a project Carrier cloned or created and no other (`checkDeletableProject` says what the path must be, each refusal with its own code).
     * Nothing is deleted while the project's own folder has uncommitted changes or commits no remote holds (a project made with `git init` and committed to has no remote: its work is never "saved"), or any worktree git lists for it
     * has uncommitted changes, commits no other branch holds or an open session: the reply is `{ deleted: false, blockers }` and nothing was touched. There is no `force`.
     * Then the folders of its session worktrees that lie outside it are removed as `cleanProjectWorktrees` does (branch and session stay), the folder goes, and the entry and its icon image with it.
     * Worktrees outside the folder that are an epic's, a reviewer's or the person's own are left as they are and listed. A worktree or a session made between the check and the removal is not seen: that window is accepted, as in the clock's cleanup.
     */
    async deleteProjectFolder({ path }: { path: string }): Promise<DeleteProjectFolderReply> {
      const folder = checkDeletableProject(path);
      const { base, main, entries } = await readProjectWorktrees(folder, { refresh: true });
      const blockers: DeleteBlocker[] = [];
      const unsaved = await previewMain(git, main.path, main.branch);
      if (unsaved.dirty > 0) blockers.push({ path: base, kind: 'main', reason: 'uncommitted' });
      if (unsaved.unpushed > 0) blockers.push({ path: base, kind: 'main', reason: 'notPushed' });
      for (const entry of entries) {
        const { path: where, integration } = entry.worktree;
        if (blockOf(entry)?.code === sessionOpen.code) blockers.push({ path: where, kind: 'worktree', reason: 'sessionOpen' });
        if (entry.dirty > 0) blockers.push({ path: where, kind: 'worktree', reason: 'uncommitted' });
        if (integration === 'notPushed') blockers.push({ path: where, kind: 'worktree', reason: 'notPushed' });
      }
      if (blockers.length > 0) return { deleted: false, blockers };
      const root = base + sep;
      const removedWorktrees: string[] = [];
      const leftWorktrees: { path: string; kind: ProjectWorktreeKind }[] = [];
      for (const entry of entries) {
        const { path: where, kind } = entry.worktree;
        if (real(where).startsWith(root)) continue; // inside the folder: it goes with it
        if (kind === 'session') {
          await removeProjectEntry(base, entry);
          removedWorktrees.push(where);
        } else leftWorktrees.push({ path: where, kind });
      }
      try {
        await rm(base, { recursive: true, force: true });
      } catch (error) {
        log.error('could not delete the folder of a project', error, { folder: base });
        throw new ChatRefused('project.deleteFailed', `The folder of ${path} could not be deleted completely; the project was kept`, { path });
      }
      projectEdits.removeProject({ path });
      changes.projectsChanged();
      log.info('deleted the folder of a project by request', { folder: base, removedWorktrees: removedWorktrees.length, leftWorktrees: leftWorktrees.length });
      return { deleted: true, path, removedWorktrees, leftWorktrees };
    },

    /** What a folder is as a git repository, for the person to choose how to work in it. */
    workspace: async ({ folder }: { folder: string }) => inspectFolder(git, checkFolder(folder, carrierHome())),

    /** Fetches `origin` of a folder and answers what it is after it. */
    fetch: async ({ folder, ifStale }: { folder: string; ifStale?: boolean }) => fetchFolder(git, checkFolder(folder, carrierHome()), ifStale === true ? { now: clock.now() } : {}),

    /** A free name for a worktree of a folder, from the StarCraft word lists. */
    suggestName: async ({ folder }: { folder: string }) => suggestName(git, checkFolder(folder, carrierHome())),

    /** Whether a typed worktree name is valid and free. */
    checkName: async ({ folder, name }: { folder: string; name: string }) => checkName(git, checkFolder(folder, carrierHome()), name),

    /** Delivers the wakes that were pending when the host stopped (ADR 0099), closed creators reopened: the host calls it once its MCP is up, or a reopened creator would get none. */
    wakePending() {
      for (const { creator, parent } of db.selectDistinct({ creator: sessions.createdBySessionId, parent: sessions.parentSessionId }).from(sessions).where(isNotNull(sessions.creatorWake)).all()) wakeCreatorSoon((creator ?? parent)!);
      for (const creatorId of elsewhere.start()) wakeCreatorSoon(creatorId);
    },

    /** Closes every live session: the host's stop. */
    async closeAll() {
      closed = true;
      elsewhere.stop();
      // At once: each agent's group has its own grace before the SIGKILL, and a host that ends in a hurry (a crash) must signal them all first.
      await Promise.all([...lives.keys()].map((sessionId) => close({ sessionId })));
      await Promise.all(ending);
      await Promise.all(snapshotting.values()); // their rows are written before the database closes
    },
  };
  return api;
}

export type LiveSessions = ReturnType<typeof createSessions>;
