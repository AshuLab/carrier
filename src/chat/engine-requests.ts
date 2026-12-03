import { editBehavior, setWatchedRepos } from '../config/engine-edit.ts';
import { editFailover, editPersona, editRepoRole, editRole, setLeadReviewer, setOrchestratorProfile } from '../config/role-edit.ts';
import { carrierHome, engineConfigPathOf } from '../config/places.ts';
import { withEngineOutcome } from './engine-reload.ts';
import type { ChatControls } from './server.ts';

/** The requests that write `engine.json` (ADR 0067), each answering the part it saved and what the engine did with the file. The chat host answers them on its socket and `carrier config` runs them when no host does. */
export const engineRequests = (folder = carrierHome()): Pick<ChatControls, 'setWatchedRepos' | 'editBehavior' | 'editRole' | 'editRepoRole' | 'editPersona' | 'editFailover' | 'setLeadReviewer' | 'setOrchestratorProfile'> => {
  const file = engineConfigPathOf(folder);
  return {
    setWatchedRepos: ({ repos }) => withEngineOutcome(setWatchedRepos(repos, file, folder), folder),
    editBehavior: ({ changes }) => withEngineOutcome(editBehavior(changes, file, folder), folder),
    editRole: ({ role, changes }) => withEngineOutcome(editRole(role, changes, file, folder), folder),
    editRepoRole: ({ repo, role, fields }) => withEngineOutcome(editRepoRole(repo, role, fields, file, folder), folder),
    editPersona: ({ role, name, prompt }) => withEngineOutcome(editPersona(role, name, prompt, file, folder), folder),
    editFailover: ({ role, first, second }) => withEngineOutcome(editFailover(role, first, second, file, folder), folder),
    setLeadReviewer: ({ draft }) => withEngineOutcome(setLeadReviewer(draft, file, folder), folder),
    setOrchestratorProfile: ({ name }) => withEngineOutcome(setOrchestratorProfile(name, file, folder), folder),
  };
};
