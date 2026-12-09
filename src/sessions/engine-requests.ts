import { existsSync } from 'node:fs';
import { editBehavior, setWatchedRepos, unwatchRepo, watchedRepos, watchRepo } from '../config/engine-edit.ts';
import { addExtraReviewer, editFailover, editPersona, editRepoRole, editRole, removeExtraReviewer, setLeadReviewer, setOrchestratorProfile, setRepoExtraReviewers } from '../config/role-edit.ts';
import { readEngineConfig } from '../config/engine-read.ts';
import { carrierHome, engineConfigPathOf } from '../config/places.ts';
import { forgeAgentsOf } from '../terminal/wizard/forge-registry.ts';
import { contentRevision } from './offers.ts';
import { engineRunning, withEngineOutcome } from './engine-reload.ts';
import type { ChatControls } from './server.ts';

/** The requests that read `engine.json` (`getEngineConfig`) and the Agent Forge registry (`listForgeAgents`), and the ones that write `engine.json` (ADR 0067: the watched repos, Behavior, the roles and the extra reviewers), each answering the part it saved and what the engine did with the file. The sessions service answers them on its socket and `carrier config` runs them when no host does. */
export const engineRequests = (folder = carrierHome()): Pick<ChatControls, 'getEngineConfig' | 'listForgeAgents' | 'listWatchedRepos' | 'setWatchedRepos' | 'watchProject' | 'unwatchProject' | 'editBehavior' | 'editRole' | 'editRepoRole' | 'editPersona' | 'editFailover' | 'setLeadReviewer' | 'setOrchestratorProfile' | 'addExtraReviewer' | 'removeExtraReviewer' | 'setRepoExtraReviewers'> => {
  const file = engineConfigPathOf(folder);
  return {
    // `rev` is a digest of the content, as `offers` has one: the same after a restart when nothing changed
    getEngineConfig: () => {
      const read = readEngineConfig(folder);
      return { rev: contentRevision(read), ...read };
    },
    listForgeAgents: () => forgeAgentsOf(),
    // no `engine.json` is a host Carrier is not set up on (`repos: null`, the app never makes the file); one that cannot be read is still refused
    listWatchedRepos: async () => ({ repos: existsSync(file) ? watchedRepos(file) : null, engineRunning: await engineRunning(folder) }),
    setWatchedRepos: ({ repos }) => withEngineOutcome(setWatchedRepos(repos, file, folder), folder),
    watchProject: ({ repo }) => withEngineOutcome(watchRepo(repo, file, folder), folder),
    unwatchProject: ({ repo }) => withEngineOutcome(unwatchRepo(repo, file, folder), folder),
    editBehavior: ({ changes }) => withEngineOutcome(editBehavior(changes, file, folder), folder),
    editRole: ({ role, changes }) => withEngineOutcome(editRole(role, changes, file, folder), folder),
    editRepoRole: ({ repo, role, fields }) => withEngineOutcome(editRepoRole(repo, role, fields, file, folder), folder),
    editPersona: ({ role, name, prompt }) => withEngineOutcome(editPersona(role, name, prompt, file, folder), folder),
    editFailover: ({ role, first, second }) => withEngineOutcome(editFailover(role, first, second, file, folder), folder),
    setLeadReviewer: ({ draft }) => withEngineOutcome(setLeadReviewer(draft, file, folder), folder),
    setOrchestratorProfile: ({ name }) => withEngineOutcome(setOrchestratorProfile(name, file, folder), folder),
    addExtraReviewer: ({ draft }) => withEngineOutcome(addExtraReviewer(draft, file, folder), folder),
    removeExtraReviewer: ({ key }) => withEngineOutcome(removeExtraReviewer(key, file, folder), folder),
    setRepoExtraReviewers: ({ repo, reviewers }) => withEngineOutcome(setRepoExtraReviewers(repo, reviewers, file, folder), folder),
  };
};
