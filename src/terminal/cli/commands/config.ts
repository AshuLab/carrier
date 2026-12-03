import type { Readable } from 'node:stream';
import type { z } from 'zod';
import { chatPlacesOf, engineConfigPathOf, enginePlacesOf } from '../../../config/places.ts';
import { editChatSettings } from '../../../chat/config.ts';
import { ChatRefused } from '../../../chat/runner.ts';
import { projectEdits } from '../../../chat/project-edits.ts';
import { engineRequests } from '../../../chat/engine-requests.ts';
import { providersRequests } from '../../../chat/providers-requests.ts';
import { skillRequests } from '../../../chat/skill-requests.ts';
import { addAccountRequest, editAccountRequest, editChatSettingsRequest, projectRequests, removeAccountRequest, setAccountsRequest, setTextGeneratorRequest } from '../../../chat/server.ts';
import { ConfigRefused } from '../../../config/engine-edit.ts';
import { withEngine, writeEngineConfig } from '../../../control/config.ts';
import { addExtraReviewerRequest, createSkillRequest, editBehaviorRequest, editFailoverRequest, editPersonaRequest, editRepoRoleRequest, editRoleRequest, editSkillsRequest, engineFileRequests, listSkillsRequest, refused, removeExtraReviewerRequest, setLeadReviewerRequest, setOrchestratorProfileRequest, setRepoExtraReviewersRequest, setWatchedReposRequest } from '../../../control/server.ts';
import { connectControl, ControlRefused, ControlUnreachable } from '../control-client.ts';

/** The reply the socket would give, minus its `id`. */
type Printed = { ok: true; data: unknown } | { ok: false; error: string; code?: string; params?: Record<string, string | number> };

const chatSocket = (folder: string) => chatPlacesOf(folder).socket;
const engineSocket = (folder: string) => enginePlacesOf(folder).socket;

/** The requests of the `config` capability this command runs: the socket's schema (with its `id`), the socket of the process that owns the file and the code that owner runs for it, which this process runs when no owner answers. */
const requests: Record<string, { schema: z.ZodType; socket: (folder: string) => string; run: (request: any, folder: string) => unknown; needs?: string }> = {
  editChatSettings: { schema: editChatSettingsRequest, socket: chatSocket, run: (request, folder) => editChatSettings(request.changes, folder) },
  setAccounts: { schema: setAccountsRequest, socket: chatSocket, run: (request, folder) => providersRequests(folder).setAccounts(request) },
  addAccount: { schema: addAccountRequest, socket: chatSocket, run: (request, folder) => providersRequests(folder).addAccount(request) },
  editAccount: { schema: editAccountRequest, socket: chatSocket, run: (request, folder) => providersRequests(folder).editAccount(request) },
  removeAccount: { schema: removeAccountRequest, socket: chatSocket, run: (request, folder) => providersRequests(folder).removeAccount(request) },
  setTextGenerator: { schema: setTextGeneratorRequest, socket: chatSocket, run: (request, folder) => providersRequests(folder).setTextGenerator(request) },
  setWatchedRepos: { schema: setWatchedReposRequest, socket: chatSocket, needs: 'engineConfig', run: (request, folder) => engineRequests(folder).setWatchedRepos(request) },
  editBehavior: { schema: editBehaviorRequest, socket: chatSocket, needs: 'engineConfig', run: (request, folder) => engineRequests(folder).editBehavior(request) },
  editRole: { schema: editRoleRequest, socket: chatSocket, needs: 'engineConfig', run: (request, folder) => engineRequests(folder).editRole(request) },
  editRepoRole: { schema: editRepoRoleRequest, socket: chatSocket, needs: 'engineConfig', run: (request, folder) => engineRequests(folder).editRepoRole(request) },
  editPersona: { schema: editPersonaRequest, socket: chatSocket, needs: 'engineConfig', run: (request, folder) => engineRequests(folder).editPersona(request) },
  editFailover: { schema: editFailoverRequest, socket: chatSocket, needs: 'engineConfig', run: (request, folder) => engineRequests(folder).editFailover(request) },
  setLeadReviewer: { schema: setLeadReviewerRequest, socket: chatSocket, needs: 'engineConfig', run: (request, folder) => engineRequests(folder).setLeadReviewer(request) },
  setOrchestratorProfile: { schema: setOrchestratorProfileRequest, socket: chatSocket, needs: 'engineConfig', run: (request, folder) => engineRequests(folder).setOrchestratorProfile(request) },
};
// the extra reviewers' requests are the chat host's too (ADR 0067), whether or not an engine runs
requests.addExtraReviewer = { schema: addExtraReviewerRequest, socket: chatSocket, needs: 'extraReviewers', run: (request, folder) => engineRequests(folder).addExtraReviewer(request) };
requests.removeExtraReviewer = { schema: removeExtraReviewerRequest, socket: chatSocket, needs: 'extraReviewers', run: (request, folder) => engineRequests(folder).removeExtraReviewer(request) };
requests.setRepoExtraReviewers = { schema: setRepoExtraReviewersRequest, socket: chatSocket, needs: 'extraReviewers', run: (request, folder) => engineRequests(folder).setRepoExtraReviewers(request) };
// the rest of `engineFileRequests`, still the engine's while they move: the ones the host answers are above
for (const schema of engineFileRequests) requests[schema.shape.cmd.value] ??= { schema, socket: engineSocket, run: (request, folder) => withEngine(writeEngineConfig(request, engineConfigPathOf(folder), folder)) };
// the skills (ADR 0067) go to the host, whose entry replaces the engine's for `editSkills`: the list is a read and createSkill writes the skill home and the harnesses' folders, not a config file; the process that answers does it, and so does this one when none does
requests.editSkills = { schema: editSkillsRequest, socket: chatSocket, needs: 'skills', run: (request, folder) => skillRequests(folder).editSkills(request) };
requests.listSkills = { schema: listSkillsRequest, socket: chatSocket, needs: 'skillList', run: (request, folder) => skillRequests(folder).listSkills(request) };
requests.createSkill = { schema: createSkillRequest, socket: chatSocket, needs: 'skillCreate', run: (request, folder) => skillRequests(folder).createSkill(request) };
// the nine requests that write projects.json and projectsFolder: the owner's code takes the fields, not the socket's `id` and `cmd`
for (const schema of projectRequests) {
  const cmd = schema.shape.cmd.value;
  requests[cmd] = { schema, socket: chatSocket, run: ({ id, cmd: _, ...fields }, folder) => (projectEdits as Record<string, (fields: never, folder: string) => unknown>)[cmd]!(fields as never, folder) };
}

/** The reply of the process that owns the file when it answers on `socket` and lists `config` (the chat host for `chat.json`, `providers.json`, `projects.json` and, with `engineConfig`, the watched repos, Behavior and the roles of `engine.json`; the engine for the rest of it); null when none does, so the caller writes the file itself. */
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
 * `carrier config`: one config request on standard input as one line of JSON (the request of the socket, without its `id`), forwarded to the process that owns the file when it answers
 * and otherwise written here by the same code. Prints the reply the socket would give, minus its `id`, as one line of JSON ([ADR 0053](../../../../docs/adr/config/0053-a-carrier-config-file-has-one-owner-process-and-a-front-end-writes-it-through-that-process.md)).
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
  let reply = await askOwner(handler.socket(folder), cmd, fields, handler.needs);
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
