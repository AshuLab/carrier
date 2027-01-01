import { createScopedLogger } from '@ashulab/universal-logger';
import { z } from 'zod';
import { sessionsSocketIn } from '../config/places.ts';
import { repoNamePattern } from '../config/schema.ts';
import { instructionsLimit } from './config.ts';
import { accountHarnessNames } from '../harnesses/names.ts';
import { ConfigRefused } from '../config/engine-edit.ts';
import { openLocalListener } from '../connection/local/listener.ts';
import { socketPathFits } from '../connection/local/socket-path.ts';
import { protocolVersion, refused, type ConnectedDevice, type Hello, type Reply } from '../protocol/messages.ts';
import { version } from '../protocol/version.ts';
import { addExtraReviewerRequest, createEngineConfigRequest, createSkillRequest, editBehaviorRequest, editFailoverRequest, editPersonaRequest, editRepoRoleRequest, editRoleRequest, editSkillsRequest, getEngineConfigRequest, getEngineSetupRequest, listForgeAgentsRequest, listSkillsRequest, listWatchedReposRequest, removeExtraReviewerRequest, setLeadReviewerRequest, setOrchestratorProfileRequest, setRepoExtraReviewersRequest, setWatchedReposRequest, unwatchProjectRequest, watchProjectRequest } from './engine-config-schemas.ts';
import { MAX_SUBSCRIBED_SESSIONS, type ChangeHub, type Subscription } from './changes.ts';
import { MAX_FIRST_TASKS } from './elsewhere.ts';
import { harnessModelsHarnesses } from './harness-models.ts';
import { MAX_LINK_NAMES } from './links.ts';
import { MAX_QUERY } from './search.ts';
import { plan } from './plan.ts';
import { MAX_CHUNK_BASE64, type AttachmentConnection, type AttachmentUploads } from './attachment-uploads.ts';
import { MAX_ICON_BASE64 } from './project-icons.ts';
import { references } from './references.ts';
import { projectNamePattern } from './projects.ts';
import { ChatRefused } from './runner.ts';
import { refCategories } from './project-refs.ts';

const log = createScopedLogger('sessions');

// 1 MiB, not the engine's 16 KiB: a pasted spec is a request.
const MAX_LINE_BYTES = 1024 * 1024;

const id = z.number().int().positive();
const sessionId = z.uuid();
const draftId = z.string().min(1).max(128).regex(/^[A-Za-z0-9][A-Za-z0-9_-]*$/);
const draftAttachment = z.strictObject({
  id: z.string().min(1).max(128).regex(/^[A-Za-z0-9][A-Za-z0-9_-]*$/),
  name: z.string().min(1).max(1000),
  path: z.string().min(1).max(4096),
  size: z.number().int().min(0),
});
const draftReference = z.strictObject({
  kind: z.enum(['session', 'agent', 'host']),
  sessionId: z.string().min(1).max(128).optional(),
  agent: z.string().min(1).max(200).optional(),
  serverId: z.guid().optional(),
  name: z.string().min(1).max(200).optional(),
  label: z.string().min(1).max(1000),
});
const sessionDraftInput = z.strictObject({
  text: z.string().max(100_000),
  files: z.array(draftAttachment).max(50).optional(),
  references: z.array(draftReference).max(50).optional(),
  updatedAt: z.number().int().min(0).optional(),
});
const newSessionDraftPlan = z.strictObject({
  workspaceKind: z.enum(['folder', 'repo', 'newProject', 'scratch', 'none']),
  folder: z.string().max(4096).optional(),
  repo: z.string().max(500).optional(),
  newProject: z.string().max(500).optional(),
  worktree: z.boolean().optional(),
  worktreeName: z.string().max(1000).optional(),
  branch: z.string().max(1000).optional(),
  startFrom: z.enum(['local', 'remote']).optional(),
  agent: z.string().max(200).optional(),
  options: z.record(z.string().max(200), z.string().max(200)).optional(),
});
const model = z.string().trim().min(1).max(200);
const rate = z.number().finite().nonnegative().max(10_000);
// The price of a model a person sets: `local` is `$0.00`, `alias` borrows a catalog model's rates, `custom` gives its own, `clear` goes back to the table.
export const usageOverrideRequest = z
  .strictObject({ id, cmd: z.literal('usageOverride'), model, action: z.enum(['local', 'alias', 'custom', 'clear']), aliasTo: model.optional(), inputPerMillionUsd: rate.optional(), cachedInputPerMillionUsd: rate.optional(), cacheWritePerMillionUsd: rate.optional(), outputPerMillionUsd: rate.optional() })
  .refine((r) => (r.action === 'alias' ? r.aliasTo !== undefined : r.action === 'custom' ? r.inputPerMillionUsd !== undefined && r.outputPerMillionUsd !== undefined : true));
// The `config` requests: the requests that change a file of the Carrier folder through the sessions service (ADR 0053). A value the file's schema refuses is refused there, with its key path and kind.
const settingValue = z.union([z.string().max(100), z.number().finite(), z.boolean(), z.null()]);
// `newSession` is the whole object of what a new session opens with, or null to take it out; the file's schema refuses a wrong field with its key path and kind
const newSessionChange = z.union([z.record(z.string().max(100), z.union([z.string().max(200), z.record(z.string().max(200), z.string().max(200))])), z.null()]);
export const editSessionsSettingsRequest = z.strictObject({
  id,
  cmd: z.literal('editSessionsSettings'),
  changes: z.strictObject({ archiveAfterDays: settingValue.optional(), deleteAfterDays: settingValue.optional(), scratchArchiveAfterDays: settingValue.optional(), scratchDeleteAfterDays: settingValue.optional(), callDeleteAfterDays: settingValue.optional(), worktreeStart: settingValue.optional(), idleCloseMinutes: settingValue.optional(), newSession: newSessionChange.optional(), instructions: z.union([z.string().max(instructionsLimit), z.null()]).optional() }),
});
// the `getSessionsSettings` request: the settings of `sessions.json` as the host reads them now, defaults in (what the Sessions page shows and a new session's draft starts from)
export const getSessionsSettingsRequest = z.strictObject({ id, cmd: z.literal('getSessionsSettings') });
const accountName = z.string().min(1).max(100);
const accountText = z.string().max(4096).nullable().optional();
export const setAccountsRequest = z.strictObject({ id, cmd: z.literal('setAccounts'), accounts: z.array(z.strictObject({ name: accountName, harness: z.enum(accountHarnessNames) })).min(1).max(20) });
export const addAccountRequest = z.strictObject({ id, cmd: z.literal('addAccount'), account: z.strictObject({ name: accountName, harness: z.enum(accountHarnessNames), configDir: z.string().max(4096).optional() }) });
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
// `projects.json` and `projectsFolder` of `sessions.json` (the same requests). The file's schema refuses a wrong value with its key path and kind; these only bound what a client may send.
const folderPath = z.string().min(1).max(4096);
// relative to a session's folder ('' is the folder); what it may not say is refused with its own code (`explorer.ts`)
const relativePath = z.string().max(4096).refine((path) => path.includes('\0') === false);
const projectText = z.string().max(4096).nullable();
const projectAction = z.strictObject({ name: z.string().max(4096), command: z.string().max(65_536), when: z.string().max(100), on: z.boolean().optional(), onFail: z.string().max(100).optional() });
const tagList = z.array(z.string().max(200)).max(200);
// The icon image travels as base64 in the request itself: `MAX_ICON_BASE64` is the longest text of an image the service keeps (`project-icons.ts`).
export const projectRequests = [
  z.strictObject({ id, cmd: z.literal('addProject'), folder: folderPath }),
  z.strictObject({ id, cmd: z.literal('removeProject'), path: folderPath }),
  z
    .strictObject({ id, cmd: z.literal('updateProject'), path: folderPath, name: z.string().max(4096).nullable().optional(), pinned: z.boolean().optional(), hidden: z.boolean().optional() })
    .refine((r) => r.name !== undefined || r.pinned !== undefined || r.hidden !== undefined),
  z.strictObject({ id, cmd: z.literal('moveProject'), path: folderPath, folder: folderPath }),
  // `image` can only be taken out here (null): the image is put by `setProjectIconImage`, under a name the service makes
  z.strictObject({ id, cmd: z.literal('updateProjectIcon'), path: folderPath, changes: z.strictObject({ color: projectText.optional(), mark: projectText.optional(), image: z.null().optional() }) }),
  z.strictObject({ id, cmd: z.literal('setProjectIconImage'), path: folderPath, mime: z.enum(['image/png', 'image/jpeg']), data: z.string().min(1).max(MAX_ICON_BASE64) }),
  z.strictObject({
    id,
    cmd: z.literal('updateProjectDefaults'),
    path: folderPath,
    changes: z.strictObject({ agent: projectText.optional(), model: projectText.optional(), effort: projectText.optional(), access: z.record(z.string().max(200), z.string().max(200)).nullable().optional(), workIn: projectText.optional(), baseBranch: projectText.optional() }),
  }),
  z.strictObject({ id, cmd: z.literal('updateProjectTags'), path: folderPath, add: tagList, remove: tagList }),
  z.strictObject({ id, cmd: z.literal('updateProjectActions'), path: folderPath, actions: z.array(projectAction).max(100) }),
  z.strictObject({ id, cmd: z.literal('setProjectsFolder'), folder: folderPath }),
] as const;
// The project page's worktrees and branches (`project-refs.ts`). A ref is named by an id the host resolves against what git lists, never by what the client says it is.
const refScope = z.enum(refCategories);
const refId = z.string().min(1).max(4200);
const commit = z.string().regex(/^[0-9a-f]{40,64}$/);
const refRemoval = z.strictObject({ id: refId, sha: commit, dirty: z.number().int().min(0).optional(), hidden: z.boolean().optional(), branch: z.boolean().optional(), origin: commit.optional(), stop: z.boolean().optional(), safeOnly: z.boolean().optional() });
// What deletes things on the host's disk: the worktrees of a project that are merged, and a project's folder. Neither has a `force`.
export const cleanProjectWorktreesRequest = z.strictObject({ id, cmd: z.literal('cleanProjectWorktrees'), folder: folderPath });
export const deleteProjectFolderRequest = z.strictObject({ id, cmd: z.literal('deleteProjectFolder'), path: folderPath });
// The upload of a file to the host's `sessions/pending` (`attachment-uploads.ts`): `beginAttachment` answers the upload's id, the chunks follow in order, `finishAttachment` answers the host's path.
// They are answered by the connection itself (its open uploads end with it), not by `ChatControls`.
const attachment = z.uuid();
const base64 = /^[A-Za-z0-9+/]+={0,2}$/;
export const attachmentRequests = [
  z.strictObject({ id, cmd: z.literal('beginAttachment'), name: z.string().min(1).max(255), size: z.int().min(0) }),
  z.strictObject({ id, cmd: z.literal('putAttachmentChunk'), attachment, offset: z.int().min(0), data: z.string().min(1).max(MAX_CHUNK_BASE64).regex(base64) }),
  z.strictObject({ id, cmd: z.literal('finishAttachment'), attachment }),
  z.strictObject({ id, cmd: z.literal('discardAttachment'), attachment }),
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
export const sessionsRequest = z.union([
  z.strictObject({ id, cmd: z.literal('agents') }),
  // the `offers` request: the agents and the accounts of the host with the revision of both, which launches no agent (ADR 0079)
  z.strictObject({ id, cmd: z.literal('offers') }),
  // the other hosts this server may use (ADR 0126, `allowed-hosts.ts`); a token comes in with `allowHost` and no reply carries it
  z.strictObject({ id, cmd: z.literal('allowedHosts') }),
  z.strictObject({ id, cmd: z.literal('allowHost'), name: z.string().min(1).max(200), address: z.string().min(1).max(2000), serverId: z.guid(), token: z.string().min(1).max(500).optional() }),
  z.strictObject({ id, cmd: z.literal('removeAllowedHost'), serverId: z.guid() }),
  // a session that a session of another host creates on this one (ADR 0126); the same `requestId` from the same origin answers the same session
  z.strictObject({ id, cmd: z.literal('createSession'), task: z.string().min(1), account: accountName, model: z.string().min(1).max(100).optional(), effort: z.string().min(1).max(100).optional(), project: z.string().min(1).max(4096).optional(), repository: z.string().max(200).regex(/^[\w-]+\/[\w.-]+$/).optional(), origin: z.strictObject({ serverId: z.guid(), sessionId }), requestId: z.string().min(1).max(64) }),
  // how the sessions another host's sessions created here stand, which that host asks while their answers are to come (ADR 0126)
  z.strictObject({ id, cmd: z.literal('firstTasks'), sessionIds: z.array(z.string().min(1).max(100)).min(1).max(MAX_FIRST_TASKS) }),
  // the `harnessModels` request: the models of a harness as a role names them, listed by its own CLI on the host (ADR 0079, ADR 0084)
  z.strictObject({ id, cmd: z.literal('harnessModels'), harness: z.enum(harnessModelsHarnesses) }),
  z.strictObject({ id, cmd: z.literal('list'), archived: z.boolean().optional() }),
  z.strictObject({ id, cmd: z.literal('open'), agent: z.string().min(1).optional(), folder: z.string().min(1), options: z.record(z.string(), z.string()).optional(), worktree: z.strictObject({ from: z.string().min(1).max(1000), name: z.string().max(1000).optional() }).optional() }),
  z.strictObject({ id, cmd: z.literal('open'), plan }),
  z.strictObject({ id, cmd: z.literal('retryPreparation'), sessionId }),
  z.strictObject({ id, cmd: z.literal('cancelPreparation'), sessionId }),
  z.strictObject({ id, cmd: z.literal('resume'), sessionId }),
  // a message has text, unless it invokes a command, which may take nothing after its name; `unheard` is, in a voice call, the sentence the person talked over
  z.strictObject({ id, cmd: z.literal('send'), sessionId, text: z.string(), command: z.string().min(1).max(1000).optional(), references: references.optional(), steer: z.boolean().optional(), unheard: z.string().optional() }).refine((r) => r.text.length > 0 || r.command !== undefined),
  z.strictObject({ id, cmd: z.literal('answer'), sessionId, approvalId: z.string().min(1), choiceId: z.string().min(1), answers: z.record(z.string().max(1000), z.string().max(4000)).refine((a) => Object.keys(a).length <= 4).optional() }),
  z.strictObject({ id, cmd: z.literal('interrupt'), sessionId, keepBackground: z.boolean().optional() }),
  z.strictObject({ id, cmd: z.literal('switchAgent'), sessionId, agent: z.string().min(1).max(200) }),
  z.strictObject({ id, cmd: z.literal('fork'), sessionId, eventId: id }),
  z.strictObject({ id, cmd: z.literal('stopTask'), sessionId, taskId: z.string().min(1) }),
  z.strictObject({ id, cmd: z.literal('agentOptions'), agent: z.string().min(1) }),
  z.strictObject({ id, cmd: z.literal('setOption'), sessionId, option: z.string().min(1), value: z.string().min(1) }),
  z.strictObject({ id, cmd: z.literal('events'), sessionId, after: z.number().int().min(0).optional(), before: z.union([z.literal('end'), z.number().int().min(1)]).optional(), since: z.number().int().min(0).optional(), until: z.number().int().min(0).optional(), kinds: z.array(z.string().min(1)).min(1).max(32).optional(), limit: z.number().int().min(1).max(200), reasoning: z.boolean().optional(), lists: z.string().min(1).max(64).optional(), summary: z.string().min(1).max(64).optional(), streamed: z.strictObject({ id: z.number().int().min(0), length: z.number().int().min(0) }).optional() }),
  z.strictObject({ id, cmd: z.literal('endedWork'), sessionId }),
  z.strictObject({ id, cmd: z.literal('clearWork'), sessionId, ids: z.array(z.string().min(1).max(200)).min(1).max(2000) }),
  z.strictObject({ id, cmd: z.literal('close'), sessionId }),
  z.strictObject({ id, cmd: z.literal('archive'), sessionId, archived: z.boolean() }),
  z.strictObject({ id, cmd: z.literal('pin'), sessionId, pinned: z.boolean() }),
  z.strictObject({ id, cmd: z.literal('snooze'), sessionId, until: z.number().int().min(0).nullable() }),
  z.strictObject({ id, cmd: z.literal('seen'), sessionId, at: z.number().int().min(0) }),
  z.strictObject({ id, cmd: z.literal('tellCall'), sessionId, about: z.array(sessionId).min(1).max(4) }),
  z.strictObject({ id, cmd: z.literal('endCall'), sessionId, seconds: z.number().int().min(0) }),
  z.strictObject({ id, cmd: z.literal('setDraft'), sessionId, draft: sessionDraftInput.nullable() }),
  z.strictObject({ id, cmd: z.literal('saveNewDraft'), draftId: draftId.optional(), text: z.string().max(100_000), files: z.array(draftAttachment).max(50).optional(), references: z.array(draftReference).max(50).optional(), plan: newSessionDraftPlan, updatedAt: z.number().int().min(0).optional() }),
  z.strictObject({ id, cmd: z.literal('deleteNewDraft'), draftId }),
  z.strictObject({ id, cmd: z.literal('delete'), sessionId }),
  z.strictObject({ id, cmd: z.literal('rename'), sessionId, title: z.string().max(2000) }),
  z.strictObject({ id, cmd: z.literal('regenerateTitle'), sessionId }),
  z.strictObject({ id, cmd: z.literal('regenerateTitles') }),
  z.strictObject({ id, cmd: z.literal('workspace'), folder: z.string().min(1) }),
  z.strictObject({ id, cmd: z.literal('fetch'), folder: z.string().min(1), ifStale: z.boolean().optional() }),
  z.strictObject({ id, cmd: z.literal('suggestName'), folder: z.string().min(1) }),
  z.strictObject({ id, cmd: z.literal('checkName'), folder: z.string().min(1), name: z.string().max(2000) }),
  z.strictObject({ id, cmd: z.literal('deletePreview'), sessionIds: z.array(sessionId).min(1).max(500) }),
  // the `projects` requests: what the Projects page asks of the host
  z.strictObject({ id, cmd: z.literal('cloneProject'), repo: z.string().regex(repoNamePattern), parent: z.string().min(1).max(4096).optional() }),
  z.strictObject({ id, cmd: z.literal('listProjectClones') }),
  z.strictObject({ id, cmd: z.literal('listProjectWorktrees'), folders: z.array(z.string().min(1).max(4096)).min(1).max(100) }),
  z.strictObject({ id, cmd: z.literal('listProjectDisk'), folders: z.array(z.string().min(1).max(4096)).min(1).max(500), refresh: z.enum(['stale', 'now']).optional() }),
  z.strictObject({ id, cmd: z.literal('listProjectRefs'), folder: folderPath, scope: refScope.optional(), query: z.string().max(200).optional(), limit: z.number().int().min(1).max(5000).optional() }),
  z.strictObject({ id, cmd: z.literal('checkProjectRefs'), folder: folderPath, ids: z.array(refId).min(1).max(100), refetch: z.boolean().optional() }),
  z.strictObject({ id, cmd: z.literal('findFinishedRefs'), folder: folderPath, scope: refScope.optional() }),
  z.strictObject({ id, cmd: z.literal('removeProjectRefs'), folder: folderPath, items: z.array(refRemoval).min(1).max(100) }),
  cleanProjectWorktreesRequest,
  deleteProjectFolderRequest,
  z.strictObject({ id, cmd: z.literal('dismissClone'), repo: z.string().regex(repoNamePattern) }),
  z.strictObject({ id, cmd: z.literal('newProject'), name: z.string().regex(projectNamePattern), parent: z.string().min(1).max(4096).optional() }),
  z.strictObject({ id, cmd: z.literal('githubRepos'), page: z.int().min(1).max(100) }),
  z.strictObject({ id, cmd: z.literal('repoBranches'), repo: z.string().regex(repoNamePattern) }),
  z.strictObject({ id, cmd: z.literal('providers') }),
  // the `hostInfo`, `listProjects` and `listDirectory` requests: what the app's folder chooser reads from the host's disk
  z.strictObject({ id, cmd: z.literal('hostInfo') }),
  z.strictObject({ id, cmd: z.literal('listProjects') }),
  z.strictObject({ id, cmd: z.literal('listDirectory'), path: folderPath }),
  // the file explorer's requests (docs/specs/file-explorer.md): read-only, each names a session and a path relative to its folder, '' being the folder
  z.strictObject({ id, cmd: z.literal('sessionRoot'), sessionId }),
  z.strictObject({ id, cmd: z.literal('sessionFolder'), sessionId, path: relativePath, generated: z.boolean().optional() }),
  z.strictObject({ id, cmd: z.literal('sessionChanges'), sessionId }),
  z.strictObject({ id, cmd: z.literal('sessionFile'), sessionId, path: relativePath, secret: z.boolean().optional(), attachment: z.uuid().optional() }),
  z.strictObject({ id, cmd: z.literal('sessionDiff'), sessionId, path: relativePath, secret: z.boolean().optional() }),
  // an HTML page the agent showed, by the id its `page` event says (`pages.ts`)
  z.strictObject({ id, cmd: z.literal('sessionPage'), sessionId, page: z.uuid() }),
  // what is typed to find a file by name: words, never a path
  z.strictObject({ id, cmd: z.literal('sessionSearch'), sessionId, query: z.string().min(1).max(MAX_QUERY).refine((query) => query.includes('\0') === false) }),
  // the one that takes names a path of the host may be: absolute, or under `~`, as the agent wrote them
  z.strictObject({ id, cmd: z.literal('sessionLinks'), sessionId, names: z.array(relativePath).min(1).max(MAX_LINK_NAMES) }),
  // the project icon request: the image of a project's icon, which the service keeps (written by `setProjectIconImage` above)
  z.strictObject({ id, cmd: z.literal('getProjectIconImage'), path: folderPath }),
  usageRequest,
  usageOverrideRequest,
  ...attachmentRequests,
  editSessionsSettingsRequest,
  getSessionsSettingsRequest,
  setAccountsRequest,
  addAccountRequest,
  editAccountRequest,
  removeAccountRequest,
  setTextGeneratorRequest,
  ...projectRequests,
  // the `engineConfig` requests: the requests that write `engine.json`, with the engine's schemas
  setWatchedReposRequest,
  watchProjectRequest,
  unwatchProjectRequest,
  listWatchedReposRequest,
  getEngineConfigRequest,
  getEngineSetupRequest,
  createEngineConfigRequest,
  listForgeAgentsRequest,
  editBehaviorRequest,
  editRoleRequest,
  editRepoRoleRequest,
  editPersonaRequest,
  editFailoverRequest,
  setLeadReviewerRequest,
  setOrchestratorProfileRequest,
  // the extra reviewers: the requests that add, remove and set the extra reviewers of `engine.json`
  addExtraReviewerRequest,
  removeExtraReviewerRequest,
  setRepoExtraReviewersRequest,
  // the skills requests: a role's own skills, the list its harness gives and a skill made in the skill home
  editSkillsRequest,
  listSkillsRequest,
  createSkillRequest,
  // `subscribe`: what this connection is told changed (ADR 0076). It replaces every subscription the connection had; a field left out is off.
  // `offers` subscribes to the notices of a change of the host's agents and accounts, with the same rules: left out, it is off.
  // `projects` (ADR 0081) subscribes to the notices of a change of the projects list and puts the revision `listProjects` answers now (`projectsRev`) in the reply; left out, it is off.
  // `engineConfig` (ADR 0097) is the same for `engine.json`: the notices of a change and, in the reply, the revision `getEngineConfig` answers now (`engineConfigRev`).
  // `fileSessionIds` subscribes to the `files` notices of those sessions' folders (the file explorer); it keeps no session awake, unlike `sessionIds`, and left out, it is off.
  z
    .strictObject({ id, cmd: z.literal('subscribe'), sessions: z.boolean().optional(), sessionIds: z.array(sessionId).max(MAX_SUBSCRIBED_SESSIONS).optional(), offers: z.boolean().optional(), projects: z.boolean().optional(), engineConfig: z.boolean().optional(), fileSessionIds: z.array(sessionId).max(MAX_SUBSCRIBED_SESSIONS).optional() })
    .refine((r) => r.sessions !== undefined || r.sessionIds !== undefined || r.offers !== undefined || r.projects !== undefined || r.engineConfig !== undefined || r.fileSessionIds !== undefined),
  z.strictObject({ id, cmd: z.literal('stop') }),
]);
type Request = z.infer<typeof sessionsRequest>;
export type SessionsRequest = Request;
type Args<C extends Request['cmd']> = Omit<Extract<Request, { cmd: C }>, 'id' | 'cmd'>;
type OpenPlan = Extract<Request, { cmd: 'open'; plan: unknown }>;

/** What the socket does for the client. A `ChatRefused` thrown here reaches the client with its message; any other error is "internal error". */
export type ChatControls = {
  agents(): unknown;
  /** The agents as `agents` answers them, the accounts with the name and look each has, and the revision of both (`OffersReply`); launches no agent, and is refused as `agents` is for a `providers.json` that does not match. */
  offers(): unknown;
  /** Each answers `{ hosts: [{ serverId, name, address, hasToken }] }`, the list as it is after the request; refused with `host.listUnreadable` when the file cannot be read. */
  allowedHosts(): unknown;
  /** Keeps a host once it answers as `serverId` (a second time replaces it); refused with `host.itself`, `host.otherServer` or the `host.*` code of why it cannot be reached, and nothing is kept. */
  allowHost(args: Args<'allowHost'>): Promise<unknown>;
  removeAllowedHost(args: Args<'removeAllowedHost'>): unknown;
  /** Answers `{ sessionId, title }`; refused with a `session.fromHost.*` code, or one of the agent's, that says what this host has instead, and nothing is created. */
  createSession(args: Args<'createSession'>): Promise<unknown>;
  /** Answers `{ sessions }`: each of those that another host's session created here, with whether it works, how its first task ended and what it waits for; one that is not here is left out. */
  firstTasks(args: Args<'firstTasks'>): unknown;
  /** The models of a harness as a role names them, from its own CLI run on the host (`HarnessModelsReply`), kept for the revision of the offers; refused with a code when it cannot (`models.noAccount`, `models.failed`, `models.timedOut`). */
  harnessModels(args: Args<'harnessModels'>): Promise<unknown>;
  list(args: Args<'list'>): unknown;
  open(args: Omit<Extract<Request, { cmd: 'open'; folder: string }>, 'id' | 'cmd'>): Promise<unknown>;
  /** Answers at once with the session, `preparing`; the steps run in the background. */
  openPlan(args: Omit<OpenPlan, 'id' | 'cmd'> & { device?: ConnectedDevice }): Promise<unknown>;
  /** Repeats the steps of a failed preparation that did not finish; answers the session, `preparing` again. */
  retryPreparation(args: Args<'retryPreparation'> & { device?: ConnectedDevice }): Promise<unknown>;
  /** Stops the running step and deletes the session; answers the plan, for the draft to take back. */
  cancelPreparation(args: Args<'cancelPreparation'>): Promise<unknown>;
  resume(args: Args<'resume'>): Promise<unknown>;
  send(args: Args<'send'> & { /** The device it came from; none for this machine. */ device?: ConnectedDevice }): unknown;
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
  /** Pins or unpins the session; refused in words for one that is not there. */
  /** `{ events, cleared }`: the processes that ended and the start and end of each subagent, of the whole session; `cleared` is what Clear hid, by the call of a subagent and the task of a process. */
  endedWork(args: Args<'endedWork'>): unknown;
  clearWork(args: Args<'clearWork'>): unknown;
  pin(args: Args<'pin'>): unknown;
  /** Snoozes the session until a time (ms), or clears the snooze with `null`; refused in words for one that is not there. */
  snooze(args: Args<'snooze'>): unknown;
  /** Marks the session seen at a time (ms); refused in words for one that is not there. */
  seen(args: Args<'seen'>): unknown;
  /** Has the agent of a voice call tell the person how the turns of other sessions ended, or what those wait for; `told` is false when there was nothing left to tell. */
  tellCall(args: Args<'tellCall'>): Promise<unknown>;
  /** Keeps how long a voice call lasted; refused in words for a session that is not one. */
  endCall(args: Args<'endCall'>): unknown;
  /** Sets or clears the unsent composer draft of an existing session (ADR 0110). */
  setDraft(args: Args<'setDraft'>): unknown;
  /** Creates or updates an unsent New session draft on this host (ADR 0110). */
  saveNewDraft(args: Args<'saveNewDraft'>): unknown;
  /** Removes a New session draft from this host (ADR 0110). */
  deleteNewDraft(args: Args<'deleteNewDraft'>): unknown;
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
  /** Starts the clone of a repository into `parent/<owner>/<name>` and answers at once with it, cloning; the host registers the project when it ends. Shared with one that runs. */
  cloneProject(args: Args<'cloneProject'>): unknown;
  /** The clones started from Settings that are running or failed, with git's latest progress line or the reason. */
  listProjectClones(): unknown;
  /** For each folder asked, in the order asked, a project's main clone and the worktrees git lists for its folder, each with its branch, session, age and state; a folder that is refused (not a folder, unreadable, not a repository...) answers `{ folder, error: { code, text, params } }` and does not fail the others. */
  listProjectWorktrees(args: Args<'listProjectWorktrees'>): Promise<unknown>;
  /** What each project takes on disk as last measured (none yet: nulls), and which are queued or running; `stale` queues those never measured or a day old, `now` all of them. */
  listProjectDisk(args: Args<'listProjectDisk'>): unknown;
  /** A project's worktrees and branches by category: a few git commands whatever the repository holds, see `project-refs.ts`. */
  listProjectRefs(args: Args<'listProjectRefs'>): Promise<unknown>;
  /** What removing each one would lose, and whether it is safe to. */
  checkProjectRefs(args: Args<'checkProjectRefs'>): Promise<unknown>;
  /** The ones that are safe to remove together. */
  findFinishedRefs(args: Args<'findFinishedRefs'>): Promise<unknown>;
  /** Removes each one asked, checked again just before, and says why for each one it did not. */
  removeProjectRefs(args: Args<'removeProjectRefs'>): Promise<unknown>;
  /** Removes the folders of the merged session worktrees of a project, keeping their branches (`carrier config`). */
  cleanProjectWorktrees(args: Args<'cleanProjectWorktrees'>): Promise<unknown>;
  /** Deletes a project's folder from the host's disk and its entry from `projects.json`: only one Carrier cloned or created, really inside the projects folder, whose clone and worktrees hold no unsaved work and no open session. Refused with a code for what the path is; `{ deleted: false, blockers }` for work that would be lost. */
  deleteProjectFolder(args: Args<'deleteProjectFolder'>): Promise<unknown>;
  /** Forgets a failed clone; answers the clones that are left. */
  dismissClone(args: Args<'dismissClone'>): unknown;
  /** Makes `<parent>/local/<name>` with `git init` and registers it as a project with origin `created`; answers its folder. */
  newProject(args: Args<'newProject'>): Promise<unknown>;
  githubRepos(args: Args<'githubRepos'>): Promise<unknown>;
  /** The default branch and the branches of a repository that need not be on disk; read-only. */
  repoBranches(args: Args<'repoBranches'>): Promise<unknown>;
  /** The accounts of `providers.json` with their state, the harnesses found with no account and the local servers; a file that does not match answers `problem`. */
  providers(): Promise<unknown>;
  /** `{ home, projectsFolder, carrierFolder, hostname }`: the host's user home, where clones and new projects go by default, its Carrier folder and its name. */
  hostInfo(): unknown;
  /** `{ projects }`: each entry of `projects.json` as the file has it, plus `status` (`ok` or `notFound`), `isGit` and `repo` (`owner/name` of a GitHub `origin`, else null); hidden ones too. */
  listProjects(): Promise<unknown>;
  /** `{ path, parent, entries, truncated }`: the folders in an absolute path (`~` is the host's home), sorted by name, at most 2000; refused with `folder.notAbsolute`, `folder.missing`, `folder.notDirectory` or `folder.unreadable`. */
  listDirectory(args: Args<'listDirectory'>): Promise<unknown>;
  /** `{ image: { mime, data } | null }`: the image of a project's icon (`data` is base64) from the service's own icons folder; null for a project with none or whose file is gone. Refused with `project.missing` for a path that is not a project. */
  getProjectIconImage(args: Args<'getProjectIconImage'>): unknown;
  /** `{ name, path, branch, git, tracked }`: the folder a session works in. Refused with `session.unknown`, `session.preparationUnfinished`, `folder.missing` or `folder.unreadable`. */
  sessionRoot(args: Args<'sessionRoot'>): Promise<unknown>;
  /** `{ entries, truncated, hidden }`: a folder of the session's, at most 2000 entries (`explorer.ts`); refused as `sessionRoot`, with `folder.notDirectory`, `files.absolute`, `files.climbs`, `files.git` or `files.outside`. Neither wakes an agent nor renews a session's idle time. */
  sessionFolder(args: Args<'sessionFolder'>): Promise<unknown>;
  /** `{ files, total, truncated }`: what differs from the folder before the first message, at most 2000 files (`snapshot.ts`); refused as `sessionRoot`, with `files.notTracked` or `files.changesFailed`. */
  sessionChanges(args: Args<'sessionChanges'>): Promise<unknown>;
  /** A `FileContent`: a file's text, an image's bytes or why it is not drawn (`explorer.ts`), in the session's folder or, with `attachment`, in that upload of a message that was sent; refused with `files.absolute`, `files.climbs`, `files.git` or `files.unreadable`. */
  sessionFile(args: Args<'sessionFile'>): Promise<unknown>;
  /** `{ data }`: the page in base64, at most 5 MiB (`pages.ts`); refused with `session.unknown` or `page.missing`. */
  sessionPage(args: Args<'sessionPage'>): Promise<unknown>;
  /** `{ rows, truncated, note }`: how one file differs from the folder before the first message, the rows of the engine's `fileDiff` (`diff.ts`), at most 1000 and 4 MiB; `note` says why there are none (`binary`, `too-big`, `no-changes`, or `secret` for a probable secret until `secret` is true). Refused as `sessionFile` for its path, and with `files.notTracked` or `files.diffFailed`. Neither wakes an agent nor renews a session's idle time. */
  sessionDiff(args: Args<'sessionDiff'>): Promise<unknown>;
  /** `{ links }`: which of the names a conversation holds are a file or a folder of the host, at most 200 asked, each as the agent wrote it (`links.ts`); refused as `sessionRoot`. It is the one explorer request that takes a name that may be absolute or under `~`, and it answers only whether it is there, what it is and where. */
  sessionLinks(args: Args<'sessionLinks'>): Promise<unknown>;
  /** `{ matches, truncated }`: the files of the session's folder whose name or path the words of `query` match, at most 50, best first, over what the tree shows (`search.ts`); refused as `sessionRoot`. */
  sessionSearch(args: Args<'sessionSearch'>): Promise<unknown>;
  /** Live quotas per account and the history of what was used; a `providers.json` that does not match is refused in words. */
  usage(args: Args<'usage'>): Promise<unknown>;
  /** Sets or clears the price of a model; refused in words for a price that cannot be saved. */
  usageOverride(args: Args<'usageOverride'>): unknown;
  /** `{ settings }`: the ages, `worktreeStart`, `idleCloseMinutes` and `newSession` of `sessions.json` as the host reads them now, the defaults in; refused with `config.problem` for a file that does not match its schema. */
  getSessionsSettings(): unknown;
  /** Changes keys of `sessions.json` and answers `{ saved }`; refused with `config.problem` for a file or a result the file's schema refuses. */
  editSessionsSettings(args: Args<'editSessionsSettings'>): unknown;
  /** Each changes `providers.json` and answers `{ saved, engine }`: the part of the file it changed, and what the running engine did with the file; refused with a code for a file or a result the file's schema refuses. */
  setAccounts(args: Args<'setAccounts'>): Promise<unknown>;
  addAccount(args: Args<'addAccount'>): Promise<unknown>;
  editAccount(args: Args<'editAccount'>): Promise<unknown>;
  removeAccount(args: Args<'removeAccount'>): Promise<unknown>;
  setTextGenerator(args: Args<'setTextGenerator'>): Promise<unknown>;
  /** The changes to `projects.json` and `projectsFolder` (`projectEdits`, `project-edits.ts`): each answers the saved part of the file and is refused with `config.problem` or `project.missing`, the file left as it was. */
  addProject(args: Args<'addProject'>): unknown;
  removeProject(args: Args<'removeProject'>): unknown;
  updateProject(args: Args<'updateProject'>): unknown;
  moveProject(args: Args<'moveProject'>): unknown;
  updateProjectIcon(args: Args<'updateProjectIcon'>): unknown;
  /** Keeps a PNG or JPEG of at most 32 KiB in the service's own folder and sets `icon.image` to the name it made; answers `{ saved }` like the others, refused with `project.imageNotEncoded`, `project.imageEmpty`, `project.imageTooLarge` or `project.imageNotAllowed` (checked by the first bytes, not by `mime`). */
  setProjectIconImage(args: Args<'setProjectIconImage'>): unknown;
  updateProjectDefaults(args: Args<'updateProjectDefaults'>): unknown;
  updateProjectTags(args: Args<'updateProjectTags'>): unknown;
  updateProjectActions(args: Args<'updateProjectActions'>): unknown;
  setProjectsFolder(args: Args<'setProjectsFolder'>): unknown;
  /** `{ rev, exists, config }`: `engine.json` as the engine loads it (the defaults in, no `providers`); `exists: false` with the built-in defaults for a host with no file; refused with `config.problem` for a file the engine would not run on. */
  getEngineConfig(): unknown;
  /** `{ login?, forge: { installed, registry, agents } }`: what the host offers Fleet's setup, the `gh` login (left out when `gh` has none) and the Agent Forge bots; the accounts and the projects are `providers` and `listProjects`. */
  getEngineSetup(): Promise<unknown>;
  /** Makes `engine.json` from a choice of identity and account per role, with the harness's starting model and effort, and answers `{ saved, engine, reason? }` like the writes; refused with `config.problem` and `(file)`/`alreadySetUp` when the file is there, which is never replaced. */
  createEngineConfig(args: Args<'createEngineConfig'>): Promise<unknown>;
  /** `{ agents, registry }`: the bots of the Agent Forge registry on the host (`name`, `label`, `appId` only) and whether it is `found`, `none` or `unreadable`. */
  listForgeAgents(): unknown;
  /** `{ repos, engineRunning }`: the repos `engine.json` watches, in its order, and whether an engine answers on its socket; refused with `config.problem` for a file that is not there or cannot be read. */
  listWatchedRepos(): Promise<unknown>;
  /** Each writes `engine.json` and answers `{ saved, engine, reason? }`: the part it changed, and whether the running engine applied it, kept its settings (`reason`) or is not running; refused with `config.problem` for a file or a result the engine's schema refuses. */
  setWatchedRepos(args: Args<'setWatchedRepos'>): Promise<unknown>;
  /** Adds or takes out one watched repo, read and written in the service with the rules of `setWatchedRepos`; answers the same. */
  watchProject(args: Args<'watchProject'>): Promise<unknown>;
  unwatchProject(args: Args<'unwatchProject'>): Promise<unknown>;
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

async function run(request: Exclude<Request, { cmd: 'stop' | 'subscribe' }>, controls: ChatControls, uploads: AttachmentConnection, device: ConnectedDevice | undefined): Promise<unknown> {
  switch (request.cmd) {
    case 'agents':
      return controls.agents();
    case 'offers':
      return controls.offers();
    case 'allowedHosts':
      return controls.allowedHosts();
    case 'allowHost':
      return controls.allowHost({ name: request.name, address: request.address, serverId: request.serverId, token: request.token });
    case 'removeAllowedHost':
      return controls.removeAllowedHost({ serverId: request.serverId });
    case 'createSession': {
      const { id: _, cmd: __, ...args } = request;
      return controls.createSession(args);
    }
    case 'firstTasks':
      return controls.firstTasks({ sessionIds: request.sessionIds });
    case 'harnessModels':
      return controls.harnessModels({ harness: request.harness });
    case 'list':
      return controls.list({ archived: request.archived });
    case 'open':
      return 'plan' in request ? controls.openPlan({ plan: request.plan, device }) : controls.open({ agent: request.agent, folder: request.folder, options: request.options, worktree: request.worktree });
    case 'retryPreparation':
      return controls.retryPreparation({ sessionId: request.sessionId, device });
    case 'cancelPreparation':
      return controls.cancelPreparation({ sessionId: request.sessionId });
    case 'resume':
      return controls.resume({ sessionId: request.sessionId });
    case 'send':
      return controls.send({ sessionId: request.sessionId, text: request.text, command: request.command, references: request.references, steer: request.steer, unheard: request.unheard, device });
    case 'answer':
      return controls.answer({ sessionId: request.sessionId, approvalId: request.approvalId, choiceId: request.choiceId, answers: request.answers });
    case 'interrupt':
      return controls.interrupt({ sessionId: request.sessionId, keepBackground: request.keepBackground });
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
      return controls.events({ sessionId: request.sessionId, after: request.after, before: request.before, since: request.since, until: request.until, kinds: request.kinds, limit: request.limit, reasoning: request.reasoning, lists: request.lists, summary: request.summary, streamed: request.streamed });
    case 'endedWork':
      return controls.endedWork({ sessionId: request.sessionId });
    case 'clearWork':
      return controls.clearWork({ sessionId: request.sessionId, ids: request.ids });
    case 'close':
      return controls.close({ sessionId: request.sessionId });
    case 'archive':
      return controls.archive({ sessionId: request.sessionId, archived: request.archived });
    case 'pin':
      return controls.pin({ sessionId: request.sessionId, pinned: request.pinned });
    case 'snooze':
      return controls.snooze({ sessionId: request.sessionId, until: request.until });
    case 'tellCall':
      return controls.tellCall({ sessionId: request.sessionId, about: request.about });
    case 'endCall':
      return controls.endCall({ sessionId: request.sessionId, seconds: request.seconds });
    case 'seen':
      return controls.seen({ sessionId: request.sessionId, at: request.at });
    case 'setDraft':
      return controls.setDraft({ sessionId: request.sessionId, draft: request.draft });
    case 'saveNewDraft':
      return controls.saveNewDraft({ draftId: request.draftId, text: request.text, files: request.files, references: request.references, plan: request.plan, updatedAt: request.updatedAt });
    case 'deleteNewDraft':
      return controls.deleteNewDraft({ draftId: request.draftId });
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
    case 'cloneProject':
      return controls.cloneProject({ repo: request.repo, parent: request.parent });
    case 'listProjectClones':
      return controls.listProjectClones();
    case 'listProjectWorktrees':
      return controls.listProjectWorktrees({ folders: request.folders });
    case 'listProjectDisk':
      return controls.listProjectDisk({ folders: request.folders, refresh: request.refresh });
    case 'listProjectRefs':
      return controls.listProjectRefs({ folder: request.folder, scope: request.scope, query: request.query, limit: request.limit });
    case 'checkProjectRefs':
      return controls.checkProjectRefs({ folder: request.folder, ids: request.ids, refetch: request.refetch });
    case 'findFinishedRefs':
      return controls.findFinishedRefs({ folder: request.folder, scope: request.scope });
    case 'removeProjectRefs':
      return controls.removeProjectRefs({ folder: request.folder, items: request.items });
    case 'cleanProjectWorktrees':
      return controls.cleanProjectWorktrees({ folder: request.folder });
    case 'deleteProjectFolder':
      return controls.deleteProjectFolder({ path: request.path });
    case 'dismissClone':
      return controls.dismissClone({ repo: request.repo });
    case 'newProject':
      return controls.newProject({ name: request.name, parent: request.parent });
    case 'githubRepos':
      return controls.githubRepos({ page: request.page });
    case 'repoBranches':
      return controls.repoBranches({ repo: request.repo });
    case 'providers':
      return controls.providers();
    case 'hostInfo':
      return controls.hostInfo();
    case 'listProjects':
      return controls.listProjects();
    case 'listDirectory':
      return controls.listDirectory({ path: request.path });
    case 'getProjectIconImage':
      return controls.getProjectIconImage({ path: request.path });
    case 'sessionRoot':
      return controls.sessionRoot({ sessionId: request.sessionId });
    case 'sessionFolder':
      return controls.sessionFolder({ sessionId: request.sessionId, path: request.path, generated: request.generated });
    case 'sessionChanges':
      return controls.sessionChanges({ sessionId: request.sessionId });
    case 'sessionFile':
      return controls.sessionFile({ sessionId: request.sessionId, path: request.path, secret: request.secret, attachment: request.attachment });
    case 'sessionPage':
      return controls.sessionPage({ sessionId: request.sessionId, page: request.page });
    case 'sessionDiff':
      return controls.sessionDiff({ sessionId: request.sessionId, path: request.path, secret: request.secret });
    case 'sessionLinks':
      return controls.sessionLinks({ sessionId: request.sessionId, names: request.names });
    case 'sessionSearch':
      return controls.sessionSearch({ sessionId: request.sessionId, query: request.query });
    case 'beginAttachment':
      return uploads.begin({ name: request.name, size: request.size });
    case 'putAttachmentChunk':
      return uploads.put({ attachment: request.attachment, offset: request.offset, data: request.data });
    case 'finishAttachment':
      return uploads.finish({ attachment: request.attachment });
    case 'discardAttachment':
      return uploads.discard({ attachment: request.attachment });
    case 'usage':
      return controls.usage({ refresh: request.refresh, days: request.days, provider: request.provider, source: request.source, search: request.search, account: request.account });
    case 'usageOverride':
      return controls.usageOverride({ model: request.model, action: request.action, aliasTo: request.aliasTo, inputPerMillionUsd: request.inputPerMillionUsd, cachedInputPerMillionUsd: request.cachedInputPerMillionUsd, cacheWritePerMillionUsd: request.cacheWritePerMillionUsd, outputPerMillionUsd: request.outputPerMillionUsd });
    case 'getSessionsSettings':
      return controls.getSessionsSettings();
    case 'editSessionsSettings':
      return controls.editSessionsSettings({ changes: request.changes });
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
    case 'updateProject':
      return controls.updateProject({ path: request.path, name: request.name, pinned: request.pinned, hidden: request.hidden });
    case 'moveProject':
      return controls.moveProject({ path: request.path, folder: request.folder });
    case 'updateProjectIcon':
      return controls.updateProjectIcon({ path: request.path, changes: request.changes });
    case 'setProjectIconImage':
      return controls.setProjectIconImage({ path: request.path, mime: request.mime, data: request.data });
    case 'updateProjectDefaults':
      return controls.updateProjectDefaults({ path: request.path, changes: request.changes });
    case 'updateProjectTags':
      return controls.updateProjectTags({ path: request.path, add: request.add, remove: request.remove });
    case 'updateProjectActions':
      return controls.updateProjectActions({ path: request.path, actions: request.actions });
    case 'setProjectsFolder':
      return controls.setProjectsFolder({ folder: request.folder });
    case 'getEngineConfig':
      return controls.getEngineConfig();
    case 'getEngineSetup':
      return controls.getEngineSetup();
    case 'createEngineConfig':
      return controls.createEngineConfig({ author: request.author, reviewer: request.reviewer, leadReviewer: request.leadReviewer, repos: request.repos });
    case 'listForgeAgents':
      return controls.listForgeAgents();
    case 'listWatchedRepos':
      return controls.listWatchedRepos();
    case 'setWatchedRepos':
      return controls.setWatchedRepos({ repos: request.repos });
    case 'watchProject':
      return controls.watchProject({ repo: request.repo });
    case 'unwatchProject':
      return controls.unwatchProject({ repo: request.repo });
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

const connectedDevice: z.ZodType<ConnectedDevice> = z.strictObject({ event: z.literal('device'), name: z.string().max(200).nullable(), os: z.string().max(200).nullable() });
/** The device the gateway says a connection comes from, in its first line. */
function deviceIn(line: string): ConnectedDevice | undefined {
  try {
    return connectedDevice.safeParse(JSON.parse(line)).data;
  } catch {
    return undefined; // not JSON: `answer` refuses it
  }
}

async function answer(line: string, controls: ChatControls, stopAfterReply: () => void, subscription: Subscription, uploads: AttachmentConnection, device: ConnectedDevice | undefined): Promise<Reply> {
  let value: unknown;
  try {
    value = JSON.parse(line);
  } catch {
    return refused(null, 'request.invalidJson', 'invalid JSON');
  }
  const parsed = sessionsRequest.safeParse(value);
  if (parsed.success === false) {
    // the id is echoed only when it is a valid one, so the client can match the error
    const given = typeof value === 'object' && value !== null ? id.safeParse((value as { id?: unknown }).id) : null;
    return refused(given?.success ? given.data : null, 'request.invalid', 'invalid request');
  }
  if (parsed.data.cmd === 'stop') {
    stopAfterReply();
    return { id: parsed.data.id, ok: true };
  }
  if (parsed.data.cmd === 'subscribe') return { id: parsed.data.id, ok: true, data: subscription.replace({ sessions: parsed.data.sessions ?? false, sessionIds: parsed.data.sessionIds ?? [], offers: parsed.data.offers ?? false, projects: parsed.data.projects ?? false, engineConfig: parsed.data.engineConfig ?? false, fileSessionIds: parsed.data.fileSessionIds ?? [] }) };
  try {
    return { id: parsed.data.id, ok: true, data: await run(parsed.data, controls, uploads, device) };
  } catch (error) {
    if (error instanceof ChatRefused || error instanceof ConfigRefused) return refused(parsed.data.id, error.code, error.message, error.params);
    log.error(`${parsed.data.cmd} failed`, error);
    return refused(parsed.data.id, 'request.internal', 'internal error');
  }
}

/**
 * Opens `sessions.sock` in `stateDir`: newline-delimited JSON, a hello on connect and one reply per request, like the engine's.
 * The caller holds the sessions lock, so a socket file already there is a leftover of a crash. Unlike the engine, a socket
 * that cannot open rejects: a host without it is of no use. `clients` is told when a client connects or leaves.
 * `uploads` keeps the files a client sends in chunks (`beginAttachment`...); each connection has its own open ones and a connection that closes drops them.
 * `changes` is what `subscribe` subscribes a connection to: its notices go out on the connection as lines of their own, with no `id`, and a connection that closes drops its subscriptions.
 * `close()` is synchronous and removes the file.
 */
export async function startSessionsServer({ stateDir, startedAt, controls, changes, uploads, stop, clients }: { stateDir: string; startedAt: number; controls: ChatControls; changes: ChangeHub; uploads: AttachmentUploads; stop: () => Promise<void>; clients: { joined(): void; left(): void } }): Promise<{ close: () => void }> {
  const path = sessionsSocketIn(stateDir);
  const { fits, bytes } = socketPathFits(path);
  if (fits === false) throw new Error(`${path} is ${bytes} bytes, too long for a socket; use a shorter CARRIER_HOME`);
  const hello: Hello = { event: 'hello', protocol: protocolVersion, pid: process.pid, startedAt, version };
  return openLocalListener({
    path,
    name: 'sessions',
    maxLineBytes: MAX_LINE_BYTES,
    hello,
    connect: (connection) => {
      clients.joined();
      const subscription = changes.connect((notice) => {
        if (connection.destroyed === false) connection.send(notice);
      });
      const files = uploads.connect();
      let device: ConnectedDevice | undefined;
      let isFirst = true;
      let replies = Promise.resolve(); // one reply per request, in the order asked: a slow `open` does not let a later reply overtake it
      return {
        line: (line) => {
          if (isFirst) {
            isFirst = false;
            device = deviceIn(line);
            if (device !== undefined) return;
          }
          // `stop`: the reply is flushed first, then the shutdown runs
          replies = replies.then(async () => {
            let afterReply: (() => void) | undefined;
            const reply = await answer(line, controls, () => void (afterReply = () => void stop().catch((error) => log.error('stop failed', error))), subscription, files, device);
            connection.send(reply, afterReply);
          });
        },
        closed: () => {
          subscription.close();
          files.close();
          clients.left();
        },
      };
    },
  });
}
