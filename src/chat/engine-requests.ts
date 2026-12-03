import { editBehavior, setWatchedRepos } from '../config/engine-edit.ts';
import { addExtraReviewer, removeExtraReviewer, setRepoExtraReviewers } from '../config/role-edit.ts';
import { carrierHome, engineConfigPathOf } from '../config/places.ts';
import { withEngineOutcome } from './engine-reload.ts';
import type { ChatControls } from './server.ts';

/** The requests that write `engine.json` (ADR 0067: the watched repos, Behavior and the extra reviewers), each answering the part it saved and what the engine did with the file. The chat host answers them on its socket and `carrier config` runs them when no host does. */
export const engineRequests = (folder = carrierHome()): Pick<ChatControls, 'setWatchedRepos' | 'editBehavior' | 'addExtraReviewer' | 'removeExtraReviewer' | 'setRepoExtraReviewers'> => ({
  setWatchedRepos: ({ repos }) => withEngineOutcome(setWatchedRepos(repos, engineConfigPathOf(folder), folder), folder),
  editBehavior: ({ changes }) => withEngineOutcome(editBehavior(changes, engineConfigPathOf(folder), folder), folder),
  addExtraReviewer: ({ draft }) => withEngineOutcome(addExtraReviewer(draft, engineConfigPathOf(folder), folder), folder),
  removeExtraReviewer: ({ key }) => withEngineOutcome(removeExtraReviewer(key, engineConfigPathOf(folder), folder), folder),
  setRepoExtraReviewers: ({ repo, reviewers }) => withEngineOutcome(setRepoExtraReviewers(repo, reviewers, engineConfigPathOf(folder), folder), folder),
});
