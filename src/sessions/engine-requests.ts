import { existsSync } from 'node:fs';
import { engineCreateRequest, type EngineCreateSource } from '../config/engine-create.ts';
import { editBehavior, setWatchedRepos, unwatchRepo, watchedRepos, watchRepo } from '../config/engine-edit.ts';
import { addExtraReviewer, editFailover, editPersona, editRepoRole, editRole, removeExtraReviewer, setLeadReviewer, setOrchestratorProfile, setRepoExtraReviewers } from '../config/role-edit.ts';
import { readEngineConfig } from '../config/engine-read.ts';
import { carrierHome, engineConfigPathOf } from '../config/places.ts';
import { resolveBinary } from '../harnesses/common.ts';
import { listLocalModels } from '../harnesses/local.ts';
import { readCodexModel, readCodexModels } from '../harnesses/starting-model.ts';
import { forgeAgentsOf } from '../terminal/wizard/forge-registry.ts';
import { defaults } from '../config/load.ts';
import { contentRevision } from './offers.ts';
import { ghLogin } from './projects.ts';
import { parseAgyModels, runModels } from './harness-models.ts';
import { engineRunning, withEngineOutcome } from './engine-reload.ts';
import type { ChatControls } from './server.ts';

/** What the setup reads from this host: the `gh` login, whether a program is installed, and what the starting model reads. Replaceable for tests. */
export type EngineSetupHost = EngineCreateSource & { ghLogin: () => Promise<string | undefined>; which: (program: string) => boolean };

export const realEngineSetupHost: EngineSetupHost = {
  // `gh` missing or signed out is no login to offer, not an error: the person types none (`ghLogin` logs why)
  ghLogin: () => ghLogin(defaults.limits.githubCallTimeoutSeconds * 1000).then((login) => login || undefined, () => undefined),
  which: (program) => {
    try {
      return resolveBinary(program).length > 0;
    } catch {
      return false;
    }
  },
  codexModel: readCodexModel,
  codexModels: readCodexModels,
  // not installed, signed out or offline: no list, and the model Carrier names for it is the start
  agyModels: async () => {
    try {
      return parseAgyModels(await runModels(resolveBinary('agy'), process.env)).map(({ id }) => ({ value: id }));
    } catch {
      return [];
    }
  },
  localModels: (kind) => listLocalModels(kind).catch(() => []),
};

/** The requests that read `engine.json` (`getEngineConfig`) and the Agent Forge registry (`listForgeAgents`), and the ones that write `engine.json` (ADR 0067: the watched repos, Behavior, the roles and the extra reviewers), each answering the part it saved and what the engine did with the file. The sessions service answers them on its socket and `carrier config` runs them when no host does. */
export const engineRequests = (folder = carrierHome(), host: EngineSetupHost = realEngineSetupHost, written: () => void = () => {}) => {
  const file = engineConfigPathOf(folder);
  // `written` is called once the file is written and before the engine is asked to read it: the sessions service tells the connections that subscribed to the engine config (ADR 0097) there
  const announced = <T extends object>(saved: T): T => {
    written();
    return saved;
  };
  return {
    // `rev` is a digest of the content, as `offers` has one: the same after a restart when nothing changed (`engine-config-rev.ts` digests the same read)
    getEngineConfig: () => {
      const read = readEngineConfig(folder);
      return { rev: contentRevision(read), ...read };
    },
    listForgeAgents: () => forgeAgentsOf(),
    // the accounts, the projects and whether the file is there are `providers`, `listProjects` and `getEngineConfig`: not said twice
    getEngineSetup: async () => {
      const { agents, registry } = forgeAgentsOf();
      const login = await host.ghLogin();
      return { ...(login !== undefined && { login }), forge: { installed: host.which('agent-forge'), registry, agents } };
    },
    createEngineConfig: async (input) => announced(await engineCreateRequest(input, folder, host)),
    // no `engine.json` is a host Carrier is not set up on (`repos: null`; only `createEngineConfig` makes the file); one that cannot be read is still refused
    listWatchedRepos: async () => ({ repos: existsSync(file) ? watchedRepos(file) : null, engineRunning: await engineRunning(folder) }),
    setWatchedRepos: ({ repos }) => withEngineOutcome(announced(setWatchedRepos(repos, file, folder)), folder),
    watchProject: ({ repo }) => withEngineOutcome(announced(watchRepo(repo, file, folder)), folder),
    unwatchProject: ({ repo }) => withEngineOutcome(announced(unwatchRepo(repo, file, folder)), folder),
    editBehavior: ({ changes }) => withEngineOutcome(announced(editBehavior(changes, file, folder)), folder),
    editRole: ({ role, changes }) => withEngineOutcome(announced(editRole(role, changes, file, folder)), folder),
    editRepoRole: ({ repo, role, fields }) => withEngineOutcome(announced(editRepoRole(repo, role, fields, file, folder)), folder),
    editPersona: ({ role, name, prompt }) => withEngineOutcome(announced(editPersona(role, name, prompt, file, folder)), folder),
    editFailover: ({ role, first, second }) => withEngineOutcome(announced(editFailover(role, first, second, file, folder)), folder),
    setLeadReviewer: ({ draft }) => withEngineOutcome(announced(setLeadReviewer(draft, file, folder)), folder),
    setOrchestratorProfile: ({ name }) => withEngineOutcome(announced(setOrchestratorProfile(name, file, folder)), folder),
    addExtraReviewer: ({ draft }) => withEngineOutcome(announced(addExtraReviewer(draft, file, folder)), folder),
    removeExtraReviewer: ({ key }) => withEngineOutcome(announced(removeExtraReviewer(key, file, folder)), folder),
    setRepoExtraReviewers: ({ repo, reviewers }) => withEngineOutcome(announced(setRepoExtraReviewers(repo, reviewers, file, folder)), folder),
  } satisfies Pick<ChatControls, 'getEngineConfig' | 'getEngineSetup' | 'createEngineConfig' | 'listForgeAgents' | 'listWatchedRepos' | 'setWatchedRepos' | 'watchProject' | 'unwatchProject' | 'editBehavior' | 'editRole' | 'editRepoRole' | 'editPersona' | 'editFailover' | 'setLeadReviewer' | 'setOrchestratorProfile' | 'addExtraReviewer' | 'removeExtraReviewer' | 'setRepoExtraReviewers'>;
};
