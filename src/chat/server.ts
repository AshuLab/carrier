import { rmSync } from 'node:fs';
import { createServer, type Socket } from 'node:net';
import { createScopedLogger } from '@ashulab/universal-logger';
import { z } from 'zod';
import { chatSocketIn } from '../config/places.ts';
import { repoNamePattern } from '../config/schema.ts';
import { harnessNames } from '../harnesses/names.ts';
import { ConfigRefused } from '../config/engine-edit.ts';
import { refused, socketPathFits, version, type Hello, type Reply } from '../control/server.ts';
import { addExtraReviewerRequest, createSkillRequest, editBehaviorRequest, editFailoverRequest, editPersonaRequest, editRepoRoleRequest, editRoleRequest, editSkillsRequest, listSkillsRequest, removeExtraReviewerRequest, setLeadReviewerRequest, setOrchestratorProfileRequest, setRepoExtraReviewersRequest, setWatchedReposRequest } from './engine-config-schemas.ts';
import { plan } from './plan.ts';
import { references } from './references.ts';
import { projectNamePattern } from './projects.ts';
import { ChatRefused } from './runner.ts';

const log = createScopedLogger('chat');

// 1 MiB, not the engine's 16 KiB: a pasted spec is a request.
const MAX_LINE_BYTES = 1024 * 1024;

/** The requests a chat host answers; each slice that adds one adds its name here. */
export type ChatCapability = 'agents' | 'list' | 'open' | 'resume' | 'send' | 'answer' | 'interrupt' | 'setOption' | 'agentOptions' | 'events' | 'close' | 'archive' | 'delete' | 'workspace' | 'fetch' | 'suggestName' | 'checkName' | 'deletePreview' | 'cloneRepo' | 'createProject' | 'githubRepos' | 'repoBranches' | 'health' | 'providers' | 'plan' | 'stop' | 'reasoning' | 'rename' | 'usage' | 'usageOverride' | 'accountIdentity' | 'accountPalette' | 'switchAgent' | 'stopTask' | 'worktreeStart' | 'fetchIfStale' | 'listsRev' | 'projects' | 'worktreeIntegration' | 'textGenerators' | 'regenerateTitle' | 'regenerateTitles' | 'config' | 'engineConfig' | 'extraReviewers' | 'skills' | 'skillList' | 'skillCreate' | 'fork' | 'accountDefaults' | 'references';
export const capabilities: ChatCapability[] = ['agents', 'list', 'open', 'resume', 'send', 'answer', 'interrupt', 'setOption', 'agentOptions', 'events', 'close', 'archive', 'delete', 'workspace', 'fetch', 'suggestName', 'checkName', 'deletePreview', 'cloneRepo', 'createProject', 'githubRepos', 'repoBranches', 'health', 'providers', 'plan', 'stop', 'reasoning', 'rename', 'usage', 'usageOverride', 'accountIdentity', 'accountPalette', 'switchAgent', 'stopTask', 'worktreeStart', 'fetchIfStale', 'listsRev', 'projects', 'worktreeIntegration', 'textGenerators', 'regenerateTitle', 'regenerateTitles', 'config', 'engineConfig', 'extraReviewers', 'skills', 'skillList', 'skillCreate', 'fork', 'accountDefaults', 'references'];

const id = z.number().int().positive();
const sessionId = z.uuid();
const model = z.string().trim().min(1).max(200);
const rate = z.number().finite().nonnegative().max(10_000);
// The price of a model a person sets: `local` is `$0.00`, `alias` borrows a catalog model's rates, `custom` gives its own, `clear` goes back to the table.
export const usageOverrideRequest = z
  .strictObject({ id, cmd: z.literal('usageOverride'), model, action: z.enum(['local', 'alias', 'custom', 'clear']), aliasTo: model.optional(), inputPerMillionUsd: rate.optional(), cachedInputPerMillionUsd: rate.optional(), cacheWritePerMillionUsd: rate.optional(), outputPerMillionUsd: rate.optional() })
  .refine((r) => (r.action === 'alias' ? r.aliasTo !== undefined : r.action === 'custom' ? r.inputPerMillionUsd !== undefined && r.outputPerMillionUsd !== undefined : true));
// The `config` capability: the requests that change a file of the Carrier folder through the chat host (ADR 0053). A value the file's schema refuses is refused there, with its key path and kind.
const settingValue = z.union([z.string().max(100), z.number().finite(), z.boolean(), z.null()]);
export const editChatSettingsRequest = z.strictObject({
  id,
  cmd: z.literal('editChatSettings'),
  changes: z.strictObject({ archiveAfterDays: settingValue.optional(), deleteAfterDays: settingValue.optional(), worktreeStart: settingValue.optional(), idleCloseMinutes: settingValue.optional() }),
});
const accountName = z.string().min(1).max(100);
const accountText = z.string().max(4096).nullable().optional();
export const setAccountsRequest = z.strictObject({ id, cmd: z.literal('setAccounts'), accounts: z.array(z.strictObject({ name: accountName, harness: z.enum(harnessNames) })).min(1).max(20) });
export const addAccountRequest = z.strictObject({ id, cmd: z.literal('addAccount'), account: z.strictObject({ name: accountName, harness: z.enum(harnessNames), configDir: z.string().max(4096).optional() }) });
export const editAccountRequest = z.strictObject({
  id,
  cmd: z.literal('editAccount'),
  name: accountName,
  changes: z.strictObject({
    displayName: accountText,
    label: accountText,
    icon: accountText,
    color: accountText,
    command: accountText,
    configDir: accountText,
    autoCompact: z.union([z.string().max(20), z.int()]).nullable().optional(),
    launchArgs: z.array(z.string().max(4096)).max(100).nullable().optional(),
    idleCompaction: z.boolean().nullable().optional(),
    model: accountText,
    effort: accountText,
  }),
});
export const removeAccountRequest = z.strictObject({ id, cmd: z.literal('removeAccount'), name: accountName });
export const setTextGeneratorRequest = z.strictObject({ id, cmd: z.literal('setTextGenerator'), choice: z.strictObject({ server: z.string().max(40), model: z.string().max(200) }).nullable() });
// `projects.json` and `projectsFolder` of `chat.json` (the same capability). The file's schema refuses a wrong value with its key path and kind; these only bound what a client may send.
const folderPath = z.string().min(1).max(4096);
const projectText = z.string().max(4096).nullable();
const projectAction = z.strictObject({ name: z.string().max(4096), command: z.string().max(65_536), when: z.string().max(100), on: z.boolean().optional(), onFail: z.string().max(100).optional() });
const tagList = z.array(z.string().max(200)).max(200);
export const projectRequests = [
  z.strictObject({ id, cmd: z.literal('addProject'), folder: folderPath }),
  z.strictObject({ id, cmd: z.literal('removeProject'), path: folderPath }),
  z.strictObject({ id, cmd: z.literal('editProject'), path: folderPath, key: z.enum(['name', 'pinned', 'hidden']), value: z.union([z.string().max(4096), z.boolean(), z.null()]) }),
  z.strictObject({ id, cmd: z.literal('moveProject'), path: folderPath, folder: folderPath }),
  z.strictObject({ id, cmd: z.literal('editProjectIcon'), path: folderPath, changes: z.strictObject({ color: projectText.optional(), mark: projectText.optional(), image: projectText.optional() }) }),
  z.strictObject({
    id,
    cmd: z.literal('editProjectDefaults'),
    path: folderPath,
    changes: z.strictObject({ agent: projectText.optional(), model: projectText.optional(), effort: projectText.optional(), access: z.record(z.string().max(200), z.string().max(200)).nullable().optional(), workIn: projectText.optional(), baseBranch: projectText.optional() }),
  }),
  z.strictObject({ id, cmd: z.literal('editProjectTags'), path: folderPath, add: tagList, remove: tagList }),
  z.strictObject({ id, cmd: z.literal('setProjectActions'), path: folderPath, actions: z.array(projectAction).max(100) }),
  z.strictObject({ id, cmd: z.literal('setProjectsFolder'), folder: folderPath }),
] as const;
export const usageRequest = z.strictObject({
  id,
  cmd: z.literal('usage'),
  refresh: z.boolean().optional(),
  days: z.union([z.literal(1), z.literal(7), z.literal(14), z.literal(30), z.literal(90)]).optional(),
  provider: z.enum(['all', 'claude', 'codex', 'agy', 'local']).optional(),
  source: z.enum(['all', 'epic', 'chat', 'external']).optional(),
  search: z.string().trim().min(1).max(200).optional(),
  account: z.string().trim().min(1).max(200).optional(),
});
// An allowlist, strict like the engine's: any other command, field or type is rejected before anything acts on it.
export const chatRequest = z.union([
  z.strictObject({ id, cmd: z.literal('agents') }),
  z.strictObject({ id, cmd: z.literal('list'), archived: z.boolean().optional() }),
  z.strictObject({ id, cmd: z.literal('open'), agent: z.string().min(1), folder: z.string().min(1), options: z.record(z.string(), z.string()).optional(), worktree: z.strictObject({ from: z.string().min(1).max(1000), name: z.string().max(1000).optional() }).optional() }),
  z.strictObject({ id, cmd: z.literal('open'), plan }),
  z.strictObject({ id, cmd: z.literal('retryPreparation'), sessionId }),
  z.strictObject({ id, cmd: z.literal('cancelPreparation'), sessionId }),
  z.strictObject({ id, cmd: z.literal('resume'), sessionId }),
  // a message has text, unless it invokes a command, which may take nothing after its name
  z.strictObject({ id, cmd: z.literal('send'), sessionId, text: z.string(), command: z.string().min(1).max(1000).optional(), references: references.optional() }).refine((r) => r.text.length > 0 || r.command !== undefined),
  z.strictObject({ id, cmd: z.literal('answer'), sessionId, approvalId: z.string().min(1), choiceId: z.string().min(1), answers: z.record(z.string().max(1000), z.string().max(4000)).refine((a) => Object.keys(a).length <= 4).optional() }),
  z.strictObject({ id, cmd: z.literal('interrupt'), sessionId }),
  z.strictObject({ id, cmd: z.literal('switchAgent'), sessionId, agent: z.string().min(1).max(200) }),
  z.strictObject({ id, cmd: z.literal('fork'), sessionId, eventId: id }),
  z.strictObject({ id, cmd: z.literal('stopTask'), sessionId, taskId: z.string().min(1) }),
  z.strictObject({ id, cmd: z.literal('agentOptions'), agent: z.string().min(1) }),
  z.strictObject({ id, cmd: z.literal('setOption'), sessionId, option: z.string().min(1), value: z.string().min(1) }),
  z.strictObject({ id, cmd: z.literal('events'), sessionId, after: z.number().int().min(0).optional(), limit: z.number().int().min(1).max(200), reasoning: z.boolean().optional(), lists: z.string().min(1).max(64).optional() }),
  z.strictObject({ id, cmd: z.literal('close'), sessionId }),
  z.strictObject({ id, cmd: z.literal('archive'), sessionId, archived: z.boolean() }),
  z.strictObject({ id, cmd: z.literal('delete'), sessionId }),
  z.strictObject({ id, cmd: z.literal('rename'), sessionId, title: z.string().max(1000) }),
  z.strictObject({ id, cmd: z.literal('regenerateTitle'), sessionId }),
  z.strictObject({ id, cmd: z.literal('regenerateTitles') }),
  z.strictObject({ id, cmd: z.literal('workspace'), folder: z.string().min(1) }),
  z.strictObject({ id, cmd: z.literal('fetch'), folder: z.string().min(1), ifStale: z.boolean().optional() }),
  z.strictObject({ id, cmd: z.literal('suggestName'), folder: z.string().min(1) }),
  z.strictObject({ id, cmd: z.literal('checkName'), folder: z.string().min(1), name: z.string().max(1000) }),
  z.strictObject({ id, cmd: z.literal('deletePreview'), sessionIds: z.array(sessionId).min(1).max(500) }),
  z.strictObject({ id, cmd: z.literal('cloneRepo'), repo: z.string().regex(repoNamePattern) }),
  // the `projects` capability: what the Projects page asks of the host
  z.strictObject({ id, cmd: z.literal('cloneProject'), repo: z.string().regex(repoNamePattern), parent: z.string().min(1).max(4096).optional() }),
  z.strictObject({ id, cmd: z.literal('projectClones') }),
  z.strictObject({ id, cmd: z.literal('projectWorktrees'), folder: z.string().min(1).max(4096) }),
  z.strictObject({ id, cmd: z.literal('projectDisk'), folders: z.array(z.string().min(1).max(4096)).min(1).max(500), refresh: z.enum(['stale', 'now']).optional() }),
  z.strictObject({ id, cmd: z.literal('removeProjectWorktree'), folder: z.string().min(1).max(4096), path: z.string().min(1).max(4096) }),
  z.strictObject({ id, cmd: z.literal('cleanProjectWorktrees'), folder: z.string().min(1).max(4096), run: z.boolean().optional() }),
  z.strictObject({ id, cmd: z.literal('dismissClone'), repo: z.string().regex(repoNamePattern) }),
  z.strictObject({ id, cmd: z.literal('newProject'), name: z.string().regex(projectNamePattern), parent: z.string().min(1).max(4096).optional() }),
  z.strictObject({ id, cmd: z.literal('createProject'), name: z.string().regex(projectNamePattern) }),
  z.strictObject({ id, cmd: z.literal('githubRepos'), page: z.int().min(1).max(100) }),
  z.strictObject({ id, cmd: z.literal('repoBranches'), repo: z.string().regex(repoNamePattern) }),
  z.strictObject({ id, cmd: z.literal('health'), refresh: z.boolean().optional() }),
  z.strictObject({ id, cmd: z.literal('providers') }),
  usageRequest,
  usageOverrideRequest,
  editChatSettingsRequest,
  setAccountsRequest,
  addAccountRequest,
  editAccountRequest,
  removeAccountRequest,
  setTextGeneratorRequest,
  ...projectRequests,
  // the `engineConfig` capability: the requests that write `engine.json`, with the engine's schemas
  setWatchedReposRequest,
  editBehaviorRequest,
  editRoleRequest,
  editRepoRoleRequest,
  editPersonaRequest,
  editFailoverRequest,
  setLeadReviewerRequest,
  setOrchestratorProfileRequest,
  // the `extraReviewers` capability: the requests that add, remove and set the extra reviewers of `engine.json`
  addExtraReviewerRequest,
  removeExtraReviewerRequest,
  setRepoExtraReviewersRequest,
  // the `skills`, `skillList` and `skillCreate` capabilities: a role's own skills, the list its harness gives and a skill made in the skill home
  editSkillsRequest,
  listSkillsRequest,
  createSkillRequest,
  z.strictObject({ id, cmd: z.literal('stop') }),
]);
type Request = z.infer<typeof chatRequest>;
type Args<C extends Request['cmd']> = Omit<Extract<Request, { cmd: C }>, 'id' | 'cmd'>;
type OpenPlan = Extract<Request, { cmd: 'open'; plan: unknown }>;

/** What the socket does for the client. A `ChatRefused` thrown here reaches the client with its message; any other error is "internal error". */
export type ChatControls = {
  agents(): unknown;
  list(args: Args<'list'>): unknown;
  open(args: Omit<Extract<Request, { cmd: 'open'; folder: string }>, 'id' | 'cmd'>): Promise<unknown>;
  /** Answers at once with the session, `preparing`; the steps run in the background. */
  openPlan(args: Omit<OpenPlan, 'id' | 'cmd'>): Promise<unknown>;
  /** Repeats the steps of a failed preparation that did not finish; answers the session, `preparing` again. */
  retryPreparation(args: Args<'retryPreparation'>): Promise<unknown>;
  /** Stops the running step and deletes the session; answers the plan, for the draft to take back. */
  cancelPreparation(args: Args<'cancelPreparation'>): Promise<unknown>;
  resume(args: Args<'resume'>): Promise<unknown>;
  send(args: Args<'send'>): unknown;
  answer(args: Args<'answer'>): unknown;
  interrupt(args: Args<'interrupt'>): Promise<unknown>;
  /** Switches an idle session to another configured agent; answers what `resume` answers, and refuses in words with the session as it was. */
  switchAgent(args: Args<'switchAgent'>): Promise<unknown>;
  /** Forks an idle session at a forkable turn; answers the new session, `preparing`, and refuses in words with a code. */
  fork(args: Args<'fork'>): Promise<unknown>;
  /** Stops one running subagent of the session and not its turn; refused in words for a session or a task that is not there. */
  stopTask(args: Args<'stopTask'>): Promise<unknown>;
  setOption(args: Args<'setOption'>): Promise<unknown>;
  agentOptions(args: Args<'agentOptions'>): Promise<unknown>;
  events(args: Args<'events'>): unknown;
  close(args: Args<'close'>): Promise<unknown>;
  archive(args: Args<'archive'>): Promise<unknown>;
  delete(args: Args<'delete'>): Promise<unknown>;
  /** Sets the session's title, whatever its state; refused in words for an empty one. */
  rename(args: Args<'rename'>): unknown;
  /** Writes the session's title again with the chosen text generator and answers `{ title }`; refused in words when no generator is chosen or it fails, the title as it was. */
  regenerateTitle(args: Args<'regenerateTitle'>): Promise<unknown>;
  /** Starts writing a title with the chosen text generator for every session of the list and the archive whose title is still its first line, one at a time in the background, and answers `{ started }`; refused in words when no generator is chosen. */
  regenerateTitles(): unknown;
  workspace(args: Args<'workspace'>): Promise<unknown>;
  fetch(args: Args<'fetch'>): Promise<unknown>;
  suggestName(args: Args<'suggestName'>): Promise<unknown>;
  checkName(args: Args<'checkName'>): Promise<unknown>;
  deletePreview(args: Args<'deletePreview'>): Promise<unknown>;
  /** `gone` aborts when the client closes its connection. */
  cloneRepo(args: Args<'cloneRepo'>, gone: AbortSignal): Promise<unknown>;
  /** Starts the clone of a repository into `parent/<owner>/<name>` and answers at once with it, cloning; the host registers the project when it ends. Shared with one that runs. */
  cloneProject(args: Args<'cloneProject'>): unknown;
  /** The clones started from Settings that are running or failed, with git's latest progress line or the reason. */
  projectClones(): unknown;
  /** A project's main clone and the worktrees git lists for its folder that lie under the worktrees folder, each with its branch, session, age and state. */
  projectWorktrees(args: Args<'projectWorktrees'>): Promise<unknown>;
  /** What each project takes on disk as last measured (none yet: nulls), and which are queued or running; `stale` queues those never measured or a day old, `now` all of them. */
  projectDisk(args: Args<'projectDisk'>): unknown;
  /** Removes the folder of one worktree of a project, keeping its branch and session; refused while its session is open or it has uncommitted changes. */
  removeProjectWorktree(args: Args<'removeProjectWorktree'>): Promise<unknown>;
  /** The merged worktrees of a project that Clean up would remove (with their bytes) and the ones it skips (with the reason); `run` removes them. */
  cleanProjectWorktrees(args: { folder: string; run: boolean }): Promise<unknown>;
  /** Forgets a failed clone; answers the clones that are left. */
  dismissClone(args: Args<'dismissClone'>): unknown;
  /** Makes `<parent>/local/<name>` with `git init` and registers it as a project with origin `created`; answers its folder. */
  newProject(args: Args<'newProject'>): Promise<unknown>;
  createProject(args: Args<'createProject'>): Promise<unknown>;
  githubRepos(args: Args<'githubRepos'>): Promise<unknown>;
  /** The default branch and the branches of a repository that need not be on disk; read-only. */
  repoBranches(args: Args<'repoBranches'>): Promise<unknown>;
  health(args: Args<'health'>): Promise<unknown>;
  /** The accounts of `providers.json` with their state, the harnesses found with no account and the local servers; a file that does not match answers `problem`. */
  providers(): Promise<unknown>;
  /** Live quotas per account and the history of what was used; a `providers.json` that does not match is refused in words. */
  usage(args: Args<'usage'>): Promise<unknown>;
  /** Sets or clears the price of a model; refused in words for a price that cannot be saved. */
  usageOverride(args: Args<'usageOverride'>): unknown;
  /** Changes keys of `chat.json` and answers `{ saved }`; refused with `config.problem` for a file or a result the file's schema refuses. */
  editChatSettings(args: Args<'editChatSettings'>): unknown;
  /** Each changes `providers.json` and answers `{ saved, engine }`: the part of the file it changed, and what the running engine did with the file; refused with a code for a file or a result the file's schema refuses. */
  setAccounts(args: Args<'setAccounts'>): Promise<unknown>;
  addAccount(args: Args<'addAccount'>): Promise<unknown>;
  editAccount(args: Args<'editAccount'>): Promise<unknown>;
  removeAccount(args: Args<'removeAccount'>): Promise<unknown>;
  setTextGenerator(args: Args<'setTextGenerator'>): Promise<unknown>;
  /** The changes to `projects.json` and `projectsFolder` (`projectEdits`, `project-edits.ts`): each answers the saved part of the file and is refused with `config.problem` or `project.missing`, the file left as it was. */
  addProject(args: Args<'addProject'>): unknown;
  removeProject(args: Args<'removeProject'>): unknown;
  editProject(args: Args<'editProject'>): unknown;
  moveProject(args: Args<'moveProject'>): unknown;
  editProjectIcon(args: Args<'editProjectIcon'>): unknown;
  editProjectDefaults(args: Args<'editProjectDefaults'>): unknown;
  editProjectTags(args: Args<'editProjectTags'>): unknown;
  setProjectActions(args: Args<'setProjectActions'>): unknown;
  setProjectsFolder(args: Args<'setProjectsFolder'>): unknown;
  /** Each writes `engine.json` and answers `{ saved, engine, reason? }`: the part it changed, and whether the running engine applied it, kept its settings (`reason`) or is not running; refused with `config.problem` for a file or a result the engine's schema refuses. */
  setWatchedRepos(args: Args<'setWatchedRepos'>): Promise<unknown>;
  editBehavior(args: Args<'editBehavior'>): Promise<unknown>;
  editRole(args: Args<'editRole'>): Promise<unknown>;
  editRepoRole(args: Args<'editRepoRole'>): Promise<unknown>;
  editPersona(args: Args<'editPersona'>): Promise<unknown>;
  editFailover(args: Args<'editFailover'>): Promise<unknown>;
  setLeadReviewer(args: Args<'setLeadReviewer'>): Promise<unknown>;
  setOrchestratorProfile(args: Args<'setOrchestratorProfile'>): Promise<unknown>;
  addExtraReviewer(args: Args<'addExtraReviewer'>): Promise<unknown>;
  removeExtraReviewer(args: Args<'removeExtraReviewer'>): Promise<unknown>;
  setRepoExtraReviewers(args: Args<'setRepoExtraReviewers'>): Promise<unknown>;
  /** `editSkills` writes `engine.json` and answers as the requests above do; `listSkills` answers the list of the account the role runs on (kept for a minute unless `fresh`); `createSkill` writes the skill home and links it into each harness. Refused with a `ConfigRefused` for what the files or the name refuse. */
  editSkills(args: Args<'editSkills'>): Promise<unknown>;
  listSkills(args: Args<'listSkills'>): Promise<unknown>;
  createSkill(args: Args<'createSkill'>): Promise<unknown>;
};

async function run(request: Exclude<Request, { cmd: 'stop' }>, controls: ChatControls, gone: AbortSignal): Promise<unknown> {
  switch (request.cmd) {
    case 'agents':
      return controls.agents();
    case 'list':
      return controls.list({ archived: request.archived });
    case 'open':
      return 'plan' in request ? controls.openPlan({ plan: request.plan }) : controls.open({ agent: request.agent, folder: request.folder, options: request.options, worktree: request.worktree });
    case 'retryPreparation':
      return controls.retryPreparation({ sessionId: request.sessionId });
    case 'cancelPreparation':
      return controls.cancelPreparation({ sessionId: request.sessionId });
    case 'resume':
      return controls.resume({ sessionId: request.sessionId });
    case 'send':
      return controls.send({ sessionId: request.sessionId, text: request.text, command: request.command, references: request.references });
    case 'answer':
      return controls.answer({ sessionId: request.sessionId, approvalId: request.approvalId, choiceId: request.choiceId, answers: request.answers });
    case 'interrupt':
      return controls.interrupt({ sessionId: request.sessionId });
    case 'switchAgent':
      return controls.switchAgent({ sessionId: request.sessionId, agent: request.agent });
    case 'fork':
      return controls.fork({ sessionId: request.sessionId, eventId: request.eventId });
    case 'stopTask':
      return controls.stopTask({ sessionId: request.sessionId, taskId: request.taskId });
    case 'agentOptions':
      return controls.agentOptions({ agent: request.agent });
    case 'setOption':
      return controls.setOption({ sessionId: request.sessionId, option: request.option, value: request.value });
    case 'events':
      return controls.events({ sessionId: request.sessionId, after: request.after, limit: request.limit, reasoning: request.reasoning, lists: request.lists });
    case 'close':
      return controls.close({ sessionId: request.sessionId });
    case 'archive':
      return controls.archive({ sessionId: request.sessionId, archived: request.archived });
    case 'delete':
      return controls.delete({ sessionId: request.sessionId });
    case 'rename':
      return controls.rename({ sessionId: request.sessionId, title: request.title });
    case 'regenerateTitle':
      return controls.regenerateTitle({ sessionId: request.sessionId });
    case 'regenerateTitles':
      return controls.regenerateTitles();
    case 'workspace':
      return controls.workspace({ folder: request.folder });
    case 'fetch':
      return controls.fetch({ folder: request.folder, ifStale: request.ifStale });
    case 'suggestName':
      return controls.suggestName({ folder: request.folder });
    case 'checkName':
      return controls.checkName({ folder: request.folder, name: request.name });
    case 'deletePreview':
      return controls.deletePreview({ sessionIds: request.sessionIds });
    case 'cloneRepo':
      return controls.cloneRepo({ repo: request.repo }, gone);
    case 'cloneProject':
      return controls.cloneProject({ repo: request.repo, parent: request.parent });
    case 'projectClones':
      return controls.projectClones();
    case 'projectWorktrees':
      return controls.projectWorktrees({ folder: request.folder });
    case 'projectDisk':
      return controls.projectDisk({ folders: request.folders, refresh: request.refresh });
    case 'removeProjectWorktree':
      return controls.removeProjectWorktree({ folder: request.folder, path: request.path });
    case 'cleanProjectWorktrees':
      return controls.cleanProjectWorktrees({ folder: request.folder, run: request.run === true });
    case 'dismissClone':
      return controls.dismissClone({ repo: request.repo });
    case 'newProject':
      return controls.newProject({ name: request.name, parent: request.parent });
    case 'createProject':
      return controls.createProject({ name: request.name });
    case 'githubRepos':
      return controls.githubRepos({ page: request.page });
    case 'repoBranches':
      return controls.repoBranches({ repo: request.repo });
    case 'health':
      return controls.health({ refresh: request.refresh });
    case 'providers':
      return controls.providers();
    case 'usage':
      return controls.usage({ refresh: request.refresh, days: request.days, provider: request.provider, source: request.source, search: request.search, account: request.account });
    case 'usageOverride':
      return controls.usageOverride({ model: request.model, action: request.action, aliasTo: request.aliasTo, inputPerMillionUsd: request.inputPerMillionUsd, cachedInputPerMillionUsd: request.cachedInputPerMillionUsd, cacheWritePerMillionUsd: request.cacheWritePerMillionUsd, outputPerMillionUsd: request.outputPerMillionUsd });
    case 'editChatSettings':
      return controls.editChatSettings({ changes: request.changes });
    case 'setAccounts':
      return controls.setAccounts({ accounts: request.accounts });
    case 'addAccount':
      return controls.addAccount({ account: request.account });
    case 'editAccount':
      return controls.editAccount({ name: request.name, changes: request.changes });
    case 'removeAccount':
      return controls.removeAccount({ name: request.name });
    case 'setTextGenerator':
      return controls.setTextGenerator({ choice: request.choice });
    case 'addProject':
      return controls.addProject({ folder: request.folder });
    case 'removeProject':
      return controls.removeProject({ path: request.path });
    case 'editProject':
      return controls.editProject({ path: request.path, key: request.key, value: request.value });
    case 'moveProject':
      return controls.moveProject({ path: request.path, folder: request.folder });
    case 'editProjectIcon':
      return controls.editProjectIcon({ path: request.path, changes: request.changes });
    case 'editProjectDefaults':
      return controls.editProjectDefaults({ path: request.path, changes: request.changes });
    case 'editProjectTags':
      return controls.editProjectTags({ path: request.path, add: request.add, remove: request.remove });
    case 'setProjectActions':
      return controls.setProjectActions({ path: request.path, actions: request.actions });
    case 'setProjectsFolder':
      return controls.setProjectsFolder({ folder: request.folder });
    case 'setWatchedRepos':
      return controls.setWatchedRepos({ repos: request.repos });
    case 'editBehavior':
      return controls.editBehavior({ changes: request.changes });
    case 'editRole':
      return controls.editRole({ role: request.role, changes: request.changes });
    case 'editRepoRole':
      return controls.editRepoRole({ repo: request.repo, role: request.role, fields: request.fields });
    case 'editPersona':
      return controls.editPersona({ role: request.role, name: request.name, prompt: request.prompt });
    case 'editFailover':
      return controls.editFailover({ role: request.role, first: request.first, second: request.second });
    case 'setLeadReviewer':
      return controls.setLeadReviewer({ draft: request.draft });
    case 'setOrchestratorProfile':
      return controls.setOrchestratorProfile({ name: request.name });
    case 'addExtraReviewer':
      return controls.addExtraReviewer({ draft: request.draft });
    case 'removeExtraReviewer':
      return controls.removeExtraReviewer({ key: request.key });
    case 'setRepoExtraReviewers':
      return controls.setRepoExtraReviewers({ repo: request.repo, reviewers: request.reviewers });
    case 'editSkills':
      return controls.editSkills({ role: request.role, skills: request.skills });
    case 'listSkills':
      return controls.listSkills({ role: request.role, fresh: request.fresh });
    case 'createSkill':
      return controls.createSkill({ name: request.name, description: request.description, instructions: request.instructions });
  }
}

async function answer(line: string, controls: ChatControls, gone: AbortSignal, stopAfterReply: () => void): Promise<Reply> {
  let value: unknown;
  try {
    value = JSON.parse(line);
  } catch {
    return refused(null, 'request.invalidJson', 'invalid JSON');
  }
  const parsed = chatRequest.safeParse(value);
  if (parsed.success === false) {
    // the id is echoed only when it is a valid one, so the client can match the error
    const given = typeof value === 'object' && value !== null ? id.safeParse((value as { id?: unknown }).id) : null;
    return refused(given?.success ? given.data : null, 'request.invalid', 'invalid request');
  }
  if (parsed.data.cmd === 'stop') {
    stopAfterReply();
    return { id: parsed.data.id, ok: true };
  }
  try {
    return { id: parsed.data.id, ok: true, data: await run(parsed.data, controls, gone) };
  } catch (error) {
    if (error instanceof ChatRefused || error instanceof ConfigRefused) return refused(parsed.data.id, error.code, error.message, error.params);
    log.error(`${parsed.data.cmd} failed`, error);
    return refused(parsed.data.id, 'request.internal', 'internal error');
  }
}

/**
 * Opens `chat.sock` in `stateDir`: newline-delimited JSON, a hello on connect and one reply per request, like the engine's.
 * The caller holds the chat lock, so a socket file already there is a leftover of a crash. Unlike the engine, a socket
 * that cannot open rejects: a host without it is of no use. `clients` is told when a client connects or leaves.
 * `close()` is synchronous and removes the file.
 */
export async function startChatServer({ stateDir, startedAt, controls, stop, clients }: { stateDir: string; startedAt: number; controls: ChatControls; stop: () => Promise<void>; clients: { joined(): void; left(): void } }): Promise<{ close: () => void }> {
  const path = chatSocketIn(stateDir);
  const { fits, bytes } = socketPathFits(path);
  if (fits === false) throw new Error(`${path} is ${bytes} bytes, too long for a socket; use a shorter CARRIER_HOME`);
  const sockets = new Set<Socket>();
  const hello: Hello = { event: 'hello', protocol: 1, pid: process.pid, startedAt, version, capabilities };
  const send = (socket: Socket, message: Hello | Reply, written?: () => void) => void socket.write(`${JSON.stringify(message)}\n`, written);

  const server = createServer((socket) => {
    sockets.add(socket);
    clients.joined();
    const gone = new AbortController();
    socket.setEncoding('utf8');
    // a client that goes away mid-write is routine, not a failure
    socket.on('error', (error) => log.debug('chat connection error', error));
    socket.on('close', () => {
      gone.abort();
      sockets.delete(socket);
      clients.left();
    });
    send(socket, hello);
    let pending = '';
    let replies = Promise.resolve(); // one reply per request, in the order asked: a slow `open` does not let a later reply overtake it
    socket.on('data', (chunk: string) => {
      pending += chunk;
      for (let end = pending.indexOf('\n'); end >= 0; end = pending.indexOf('\n')) {
        const line = pending.slice(0, end);
        pending = pending.slice(end + 1);
        if (Buffer.byteLength(line) > MAX_LINE_BYTES) return tooLong(socket);
        // `stop`: the reply is flushed first, then the shutdown runs
        replies = replies.then(async () => {
          let afterReply: (() => void) | undefined;
          const reply = await answer(line, controls, gone.signal, () => void (afterReply = () => void stop().catch((error) => log.error('stop failed', error))));
          send(socket, reply, afterReply);
        });
      }
      if (Buffer.byteLength(pending) > MAX_LINE_BYTES) tooLong(socket);
    });
  });
  const tooLong = (socket: Socket) => {
    socket.removeAllListeners('data'); // nothing more is read from this client
    socket.end(`${JSON.stringify(refused(null, 'request.tooLong', 'line too long'))}\n`);
  };
  server.on('error', (error) => log.error('chat socket error', error));

  rmSync(path, { force: true });
  await new Promise<void>((resolve, reject) => {
    server.once('error', reject);
    // bind is synchronous: with this umask the file is born 0600, and the umask is back before anything else runs
    const umask = process.umask(0o177);
    try {
      server.listen(path, resolve);
    } finally {
      process.umask(umask);
    }
  });
  return {
    close: () => {
      server.close();
      for (const socket of sockets) socket.destroy();
      rmSync(path, { force: true });
    },
  };
}
