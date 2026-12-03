import { editBehavior, setWatchedRepos } from '../config/engine-edit.ts';
import { carrierHome, engineConfigPathOf } from '../config/places.ts';
import { withEngineOutcome } from './engine-reload.ts';
import type { ChatControls } from './server.ts';

/** The requests that write `engine.json` (ADR 0067), each answering the part it saved and what the engine did with the file. The chat host answers them on its socket and `carrier config` runs them when no host does. */
export const engineRequests = (folder = carrierHome()): Pick<ChatControls, 'setWatchedRepos' | 'editBehavior'> => ({
  setWatchedRepos: ({ repos }) => withEngineOutcome(setWatchedRepos(repos, engineConfigPathOf(folder), folder), folder),
  editBehavior: ({ changes }) => withEngineOutcome(editBehavior(changes, engineConfigPathOf(folder), folder), folder),
});
