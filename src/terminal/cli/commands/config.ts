import type { Readable } from 'node:stream';
import type { z } from 'zod';
import { sessionsPlacesOf } from '../../../config/places.ts';
import { editSessionsSettings } from '../../../sessions/config.ts';
import { ChatRefused } from '../../../sessions/runner.ts';
import { projectEdits } from '../../../sessions/project-edits.ts';
import { addExtraReviewerRequest, createSkillRequest, editBehaviorRequest, editFailoverRequest, editPersonaRequest, editRepoRoleRequest, editRoleRequest, editSkillsRequest, listSkillsRequest, removeExtraReviewerRequest, setLeadReviewerRequest, setOrchestratorProfileRequest, setRepoExtraReviewersRequest, setWatchedReposRequest, unwatchProjectRequest, watchProjectRequest } from '../../../sessions/engine-config-schemas.ts';
import { engineRequests } from '../../../sessions/engine-requests.ts';
import { providersRequests } from '../../../sessions/providers-requests.ts';
import { skillRequests } from '../../../sessions/skill-requests.ts';
import { addAccountRequest, cleanProjectWorktreesRequest, deleteProjectFolderRequest, editAccountRequest, editSessionsSettingsRequest, projectRequests, removeAccountRequest, setAccountsRequest, setTextGeneratorRequest } from '../../../sessions/server.ts';
import { ConfigRefused } from '../../../config/engine-edit.ts';
import { refused } from '../../../protocol/messages.ts';
import { connectControl, ControlRefused, ControlUnreachable } from '../control-client.ts';

/** The reply the socket would give, minus its `id`. */
type Printed = { ok: true; data: unknown } | { ok: false; error: string; code?: string; params?: Record<string, string | number> };

/** The refusal of a request only a running sessions service can answer. */
const serviceOnly = (): never => {
  throw new ChatRefused('project.needsService', 'The sessions service is not running, and this change needs it: it knows which worktrees belong to which sessions and which are open');
};

/** The requests of the `config` capability this command runs: the socket's schema (with its `id`) and the code the sessions service runs for it, which this process runs when no host answers. */
const requests: Record<string, { schema: z.ZodType; run: (request: any, folder: string) => unknown; needs?: string }> = {
  editSessionsSettings: { schema: editSessionsSettingsRequest, run: (request, folder) => editSessionsSettings(request.changes, folder) },
  setAccounts: { schema: setAccountsRequest, run: (request, folder) => providersRequests(folder).setAccounts(request) },
  addAccount: { schema: addAccountRequest, run: (request, folder) => providersRequests(folder).addAccount(request) },
  editAccount: { schema: editAccountRequest, run: (request, folder) => providersRequests(folder).editAccount(request) },
  removeAccount: { schema: removeAccountRequest, run: (request, folder) => providersRequests(folder).removeAccount(request) },
  setTextGenerator: { schema: setTextGeneratorRequest, run: (request, folder) => providersRequests(folder).setTextGenerator(request) },
  setWatchedRepos: { schema: setWatchedReposRequest, needs: 'engineConfig', run: (request, folder) => engineRequests(folder).setWatchedRepos(request) },
  watchProject: { schema: watchProjectRequest, needs: 'engineConfig', run: (request, folder) => engineRequests(folder).watchProject(request) },
  unwatchProject: { schema: unwatchProjectRequest, needs: 'engineConfig', run: (request, folder) => engineRequests(folder).unwatchProject(request) },
  // what deletes folders on the host's disk reads the sessions database (which worktree is whose, which session is open): only the sessions service can, so with none running these are refused
  cleanProjectWorktrees: { schema: cleanProjectWorktreesRequest, needs: 'projects', run: serviceOnly },
  deleteProjectFolder: { schema: deleteProjectFolderRequest, needs: 'deleteProjectFolder', run: serviceOnly },
  editBehavior: { schema: editBehaviorRequest, needs: 'engineConfig', run: (request, folder) => engineRequests(folder).editBehavior(request) },
  editRole: { schema: editRoleRequest, needs: 'engineConfig', run: (request, folder) => engineRequests(folder).editRole(request) },
  editRepoRole: { schema: editRepoRoleRequest, needs: 'engineConfig', run: (request, folder) => engineRequests(folder).editRepoRole(request) },
  editPersona: { schema: editPersonaRequest, needs: 'engineConfig', run: (request, folder) => engineRequests(folder).editPersona(request) },
  editFailover: { schema: editFailoverRequest, needs: 'engineConfig', run: (request, folder) => engineRequests(folder).editFailover(request) },
  setLeadReviewer: { schema: setLeadReviewerRequest, needs: 'engineConfig', run: (request, folder) => engineRequests(folder).setLeadReviewer(request) },
  setOrchestratorProfile: { schema: setOrchestratorProfileRequest, needs: 'engineConfig', run: (request, folder) => engineRequests(folder).setOrchestratorProfile(request) },
  addExtraReviewer: { schema: addExtraReviewerRequest, needs: 'extraReviewers', run: (request, folder) => engineRequests(folder).addExtraReviewer(request) },
  removeExtraReviewer: { schema: removeExtraReviewerRequest, needs: 'extraReviewers', run: (request, folder) => engineRequests(folder).removeExtraReviewer(request) },
  setRepoExtraReviewers: { schema: setRepoExtraReviewersRequest, needs: 'extraReviewers', run: (request, folder) => engineRequests(folder).setRepoExtraReviewers(request) },
  editSkills: { schema: editSkillsRequest, needs: 'skills', run: (request, folder) => skillRequests(folder).editSkills(request) },
  // a read of the harness and a write in the skill home and the harnesses' folders, not of a config file: the host answers them and so does this process when no host does
  listSkills: { schema: listSkillsRequest, needs: 'skillList', run: (request, folder) => skillRequests(folder).listSkills(request) },
  createSkill: { schema: createSkillRequest, needs: 'skillCreate', run: (request, folder) => skillRequests(folder).createSkill(request) },
};
// the requests that write projects.json and projectsFolder (and the icon images the service keeps): the owner's code takes the fields, not the socket's `id` and `cmd`
for (const schema of projectRequests) {
  const cmd = schema.shape.cmd.value;
  requests[cmd] = { schema, ...(cmd === 'setProjectIconImage' && { needs: 'projectIcons' }), run: ({ id, cmd: _, ...fields }, folder) => (projectEdits as Record<string, (fields: never, folder: string) => unknown>)[cmd]!(fields as never, folder) };
}

/** The reply of the sessions service, which owns every config file (ADR 0067), when it answers and lists the capability `needs`; null when it does not, so the caller writes the file itself. */
async function askOwner(socket: string, cmd: string, fields: Record<string, unknown>, needs = 'config'): Promise<Printed | null> {
  try {
    const client = await connectControl(socket);
    try {
      if (client.hello.capabilities.includes(needs as never) === false) return null; // an older process: it reads the file again when it needs it, so a write by this process is as good (and a read it cannot answer is asked of the harness here)
      return { ok: true, data: await client.request(cmd, fields) };
    } finally {
      client.close();
    }
  } catch (error) {
    if (error instanceof ControlRefused) return { ok: false, error: error.message, ...(error.code !== undefined && { code: error.code }), params: error.params };
    if (error instanceof ControlUnreachable) return null;
    throw error;
  }
}

/**
 * `carrier config`: one config request on standard input as one line of JSON (the request of the socket, without its `id`), forwarded to the sessions service when it answers
 * and otherwise written here by the same code (the engine's socket answers none of them). Prints the reply the socket would give, minus its `id`, as one line of JSON ([ADR 0053](../../../../docs/adr/config/0053-a-carrier-config-file-has-one-owner-process-and-a-front-end-writes-it-through-that-process.md)).
 * Returns 0 when it saved, 1 when it refused, 2 when standard input is not a request it can run.
 */
export async function configCommand(folder: string, input: Readable = process.stdin): Promise<number> {
  const print = (reply: Printed) => void process.stdout.write(`${JSON.stringify(reply)}\n`);
  let text = '';
  for await (const chunk of input) text += chunk;
  let value: unknown;
  try {
    value = JSON.parse(text);
  } catch {
    const { id, ...reply } = refused(null, 'request.invalidJson', 'invalid JSON');
    return print(reply as Printed), 2;
  }
  // `id` belongs to the socket: a request of this command has none
  const asked = (typeof value === 'object' && value !== null ? value : {}) as Record<string, unknown>;
  const handler = 'id' in asked === false && typeof asked.cmd === 'string' && Object.hasOwn(requests, asked.cmd) ? requests[asked.cmd] : undefined;
  const request = handler?.schema.safeParse({ ...asked, id: 1 });
  if (handler === undefined || request?.success !== true) {
    const { id, ...reply } = refused(null, 'request.invalid', 'invalid request');
    return print(reply as Printed), 2;
  }
  const { id, cmd, ...fields } = request.data as { id: number; cmd: string };
  let reply = await askOwner(sessionsPlacesOf(folder).socket, cmd, fields, handler.needs);
  if (reply === null) {
    try {
      reply = { ok: true, data: await handler.run(request.data, folder) };
    } catch (error) {
      if (error instanceof ChatRefused === false && error instanceof ConfigRefused === false) throw error;
      reply = { ok: false, error: error.message, code: error.code, params: error.params };
    }
  }
  print(reply);
  return reply.ok ? 0 : 1;
}
