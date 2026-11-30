import { editBehavior, setWatchedRepos, type BehaviorChanges } from '../config/engine-edit.ts';
import { addExtraReviewer, editFailover, editPersona, editRepoRole, editRole, editSkills, removeExtraReviewer, setLeadReviewer, setOrchestratorProfile, setRepoExtraReviewers, type EditRoleChanges, type ExtraReviewerDraft, type FailoverStep, type RepoExtraReviewer, type RepoRoleFields, type Role, type RoleChanges, type SkillChanges, type Target } from '../config/role-edit.ts';
import { ReloadRefused } from '../orchestration/reload-refused.ts';
import type { TextParams } from '../orchestration/text-params.ts';

// The `config` capability of the engine's socket (ADR 0053): the requests that change `engine.json`. The file is written by `config/engine-edit.ts`; the engine then runs on it.

/** A request that changes `engine.json`, as `carrier config` reads it from standard input (the socket's request without its `id`). */
export type EngineConfigRequest =
  | { cmd: 'setWatchedRepos'; repos: string[] }
  | { cmd: 'editBehavior'; changes: BehaviorChanges }
  | { cmd: 'editRole'; role: Target; changes: EditRoleChanges }
  | { cmd: 'editRepoRole'; repo: string; role: Role; fields: RepoRoleFields | null }
  | { cmd: 'editPersona'; role: Target; name: string | null; prompt: string | null }
  | { cmd: 'editFailover'; role: Target; first: FailoverStep | null; second: FailoverStep | null }
  | { cmd: 'editSkills'; role: Target; skills: SkillChanges }
  | { cmd: 'setLeadReviewer'; draft: RoleChanges | null }
  | { cmd: 'setOrchestratorProfile'; name: string | null }
  | { cmd: 'addExtraReviewer'; draft: ExtraReviewerDraft }
  | { cmd: 'removeExtraReviewer'; key: string }
  | { cmd: 'setRepoExtraReviewers'; repo: string; reviewers: Record<string, RepoExtraReviewer> | null };

/** What the engine did with the file that was saved: ran on it, kept its settings and says why (a text code, its params and its words), or was not there to be asked. */
export type EngineOutcome = { engine: 'applied' | 'notRunning' } | { engine: 'refused'; reason: { code: string; params: TextParams; error: string } };
export type ConfigReply = { saved: Record<string, unknown> } & EngineOutcome;

/** Writes the file `file` of the Carrier folder `folder`; throws a `ConfigRefused` and leaves it as it was when the change is refused. */
export function writeEngineConfig(request: EngineConfigRequest, file: string, folder: string): { saved: Record<string, unknown> } {
  switch (request.cmd) {
    case 'setWatchedRepos': return setWatchedRepos(request.repos, file, folder);
    case 'editBehavior': return editBehavior(request.changes, file, folder);
    case 'editRole': return editRole(request.role, request.changes, file, folder);
    case 'editRepoRole': return editRepoRole(request.repo, request.role, request.fields, file, folder);
    case 'editPersona': return editPersona(request.role, request.name, request.prompt, file, folder);
    case 'editFailover': return editFailover(request.role, request.first, request.second, file, folder);
    case 'editSkills': return editSkills(request.role, request.skills, file, folder);
    case 'setLeadReviewer': return setLeadReviewer(request.draft, file, folder);
    case 'setOrchestratorProfile': return setOrchestratorProfile(request.name, file, folder);
    case 'addExtraReviewer': return addExtraReviewer(request.draft, file, folder);
    case 'removeExtraReviewer': return removeExtraReviewer(request.key, file, folder);
    case 'setRepoExtraReviewers': return setRepoExtraReviewers(request.repo, request.reviewers, file, folder);
  }
}

/** The reply once the file is saved: `reload` makes the running engine read it (none: nobody to ask), and a refusal of it leaves the file saved. */
export function withEngine(saved: { saved: Record<string, unknown> }, reload?: () => void): ConfigReply {
  if (reload === undefined) return { ...saved, engine: 'notRunning' };
  try {
    reload();
    return { ...saved, engine: 'applied' };
  } catch (error) {
    if (error instanceof ReloadRefused) return { ...saved, engine: 'refused', reason: { code: error.code, params: error.params, error: error.problem } };
    throw error;
  }
}
