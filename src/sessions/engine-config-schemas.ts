import { z } from 'zod';

// The requests that change `engine.json` and the skills (ADR 0053, ADR 0067): the sessions service answers them on its socket and `carrier config` runs them. The engine's control socket does not.
// A value the file's schema refuses is refused with its key path and kind.
const id = z.number().int().positive();
const repo = z
  .string()
  .max(200)
  .regex(/^[A-Za-z0-9_.-]+\/[A-Za-z0-9_.-]+$/)
  .refine((value) => value.split('/').every((part) => part !== '.' && part !== '..'));
const whole = z.number().finite();
export const setWatchedReposRequest = z.strictObject({ id, cmd: z.literal('setWatchedRepos'), repos: z.array(z.string().max(200)).max(500) });
// One repo joins or leaves the watched ones: the service reads the list, changes it and writes it with the rules of `setWatchedRepos`, so a front end sends no list that may be out of date.
export const watchProjectRequest = z.strictObject({ id, cmd: z.literal('watchProject'), repo: z.string().max(200) });
export const unwatchProjectRequest = z.strictObject({ id, cmd: z.literal('unwatchProject'), repo: z.string().max(200) });
export const listWatchedReposRequest = z.strictObject({ id, cmd: z.literal('listWatchedRepos') });
// The reads of the engine's config: `engine.json` as the engine loads it, and the bots of the Agent Forge registry on this host (names, labels and app ids only).
export const getEngineConfigRequest = z.strictObject({ id, cmd: z.literal('getEngineConfig') });
export const listForgeAgentsRequest = z.strictObject({ id, cmd: z.literal('listForgeAgents') });
// The reads and the one write of Fleet's first setup (ADR 0088): what the host has to offer the wizard (the `gh` login and the Agent Forge bots), and the creation of `engine.json` from a choice of identity and account per role.
export const getEngineSetupRequest = z.strictObject({ id, cmd: z.literal('getEngineSetup') });
export const editBehaviorRequest = z.strictObject({
  id,
  cmd: z.literal('editBehavior'),
  changes: z.strictObject({
    pollIntervalMinutes: whole.optional(),
    logLevel: z.string().max(20).optional(),
    finishedWindowDays: whole.optional(),
    limits: z.strictObject({ maxConcurrentEpics: whole.optional(), maxReviews: whole.optional(), maxLeadRounds: whole.optional(), maxExecutionRetries: whole.optional(), maxExecutionHours: z.union([z.literal('unlimited'), whole]).optional(), githubCallTimeoutSeconds: whole.optional() }).optional(),
  }),
});
// The requests that change the roles of `engine.json`: what the Roles page, a repo's role screens and the Engine page send. The words of a field the file refuses are the handler's, so a limit here is only a bound on the line.
const field = z.string().max(200);
const roleName = z.enum(['author', 'reviewer', 'leadReviewer']);
// What a change to a role may point at: a role, or an extra reviewer by its key (the handler refuses a key the file does not hold, naming it).
const roleTarget = z.union([roleName, z.strictObject({ extraReviewer: field })]);
const identity = z.union([z.strictObject({ kind: z.literal('forge'), agent: field }), z.strictObject({ kind: z.literal('gh') })]);
const roleChanges = z.strictObject({ identity: identity.optional(), provider: field.optional(), model: field.optional(), effort: field.nullable().optional() });
const personaName = field;
const personaPrompt = z.string().max(10_000);
// a skill's name as typed (the handler reads it and the file's schema refuses what is not a name), `null` clears the stage and a stage left out stays
const skillValue = field.nullable().optional();
const failoverStep = z.strictObject({ provider: field, model: field.optional(), effort: field.optional() }).nullable();
// A read that goes with the config requests: the skills the account of a role (an extra reviewer by its key) runs, `fresh` skipping the 60 seconds the host keeps an answer.
export const listSkillsRequest = z.strictObject({ id, cmd: z.literal('listSkills'), role: roleTarget, fresh: z.boolean().optional() });
// Creates a skill in the skill home and links it into each harness (ADR 0066). The handler checks the name, so the bound here is only on the line; the whole request must fit one line of the socket.
export const createSkillRequest = z.strictObject({ id, cmd: z.literal('createSkill'), name: field, description: z.string().max(1024), instructions: z.string().max(12_000) });
// The extra reviewers' requests.
export const addExtraReviewerRequest = z.strictObject({ id, cmd: z.literal('addExtraReviewer'), draft: z.strictObject({ name: field.optional(), type: field.optional(), identity: identity.optional(), provider: field.optional(), model: field.optional(), effort: field.optional() }) });
export const removeExtraReviewerRequest = z.strictObject({ id, cmd: z.literal('removeExtraReviewer'), key: field });
export const setRepoExtraReviewersRequest = z.strictObject({
  id,
  cmd: z.literal('setRepoExtraReviewers'),
  repo,
  reviewers: z.record(field, z.strictObject({ type: field.optional(), name: field.optional(), profile: field.optional(), provider: field.optional(), model: field.optional(), effort: field.optional() })).nullable(),
});
export const editRoleRequest = z.strictObject({ id, cmd: z.literal('editRole'), role: roleTarget, changes: roleChanges.extend({ name: field.optional(), type: field.optional() }) });
export const editRepoRoleRequest = z.strictObject({
  id,
  cmd: z.literal('editRepoRole'),
  repo,
  role: roleName,
  fields: z.strictObject({ profile: field.optional(), provider: field.optional(), model: field.optional(), effort: field.optional(), persona: z.strictObject({ name: personaName.optional(), prompt: personaPrompt.optional() }).optional() }).nullable(),
});
export const editPersonaRequest = z.strictObject({ id, cmd: z.literal('editPersona'), role: roleTarget, name: personaName.nullable(), prompt: personaPrompt.nullable() });
export const editFailoverRequest = z.strictObject({ id, cmd: z.literal('editFailover'), role: roleTarget, first: failoverStep, second: failoverStep });
export const setLeadReviewerRequest = z.strictObject({ id, cmd: z.literal('setLeadReviewer'), draft: roleChanges.nullable() });
export const setOrchestratorProfileRequest = z.strictObject({ id, cmd: z.literal('setOrchestratorProfile'), name: field.nullable() });
export const editSkillsRequest = z.strictObject({ id, cmd: z.literal('editSkills'), role: roleTarget, skills: z.strictObject({ ship: skillValue, fix: skillValue, review: skillValue, publish: skillValue }) });
// A role of the new file: who it signs as and which account of `providers.json` runs it; the model and the effort are the harness's starting ones, which the host chooses.
const fleetRole = z.strictObject({ identity, provider: field });
export const createEngineConfigRequest = z.strictObject({ id, cmd: z.literal('createEngineConfig'), author: fleetRole, reviewer: fleetRole, leadReviewer: fleetRole.optional(), repos: z.array(z.string().max(200)).max(500) });
export const engineFileRequests = [
  createEngineConfigRequest,
  editRoleRequest,
  editRepoRoleRequest,
  editPersonaRequest,
  editFailoverRequest,
  editSkillsRequest,
  setLeadReviewerRequest,
  setOrchestratorProfileRequest,
  addExtraReviewerRequest,
  removeExtraReviewerRequest,
  setRepoExtraReviewersRequest,
] as const;
