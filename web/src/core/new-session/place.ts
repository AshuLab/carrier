import type { WorkspaceInfo } from '../../../../src/client/connection/protocol.ts';
import { Refused } from '../../../../src/client/connection/service.ts';
import { hasOrigin, keptPick, offersWorktree, projectAt, projectOfClone, worktreeClash } from '../projects/workspace.ts';
import type { AgentChoice } from './agent.ts';
import { found, nowhere, toClone, type Draft, type NewSessionState, type Place, type Wanted } from './state.ts';
import type { WorktreeName } from './worktree-name.ts';

/** Where a new session works: it is read when it is chosen, with its branches. */
export function placeChoice({ host, catalog, state, set }: Draft, agent: AgentChoice, worktree: WorktreeName) {
  const turn = { place: 0, fetch: 0 }; // changes with the place and the fetch: an answer about the one before is of no use
  let wanted: Wanted | undefined;
  /** The branch to cut a worktree from, where the place has it. */
  let cut: string | undefined;

  const goTo = (place: Place | undefined, wants?: Wanted, from?: string) => {
    [wanted, cut] = [wants, from];
    worktree.drop();
    turn.fetch++;
    set({ ...nowhere, place });
    return ++turn.place;
  };
  const fetchBranches = async (ifStale: boolean) => {
    const { info, fetching } = state();
    if (info === undefined || fetching || toClone(state())) return;
    const asked = ++turn.fetch;
    set({ fetching: true, fetchProblem: undefined });
    try {
      const fresh = await host.ask('fetch', { folder: info.folder, ifStale });
      if (asked === turn.fetch) set({ info: fresh, fetching: false, unreachable: false });
    } catch (error) {
      if (asked === turn.fetch) set({ fetching: false, ...(ifStale ? { unreachable: true } : { fetchProblem: error as Error }) });
    }
  };
  /** The place is read: what was wanted of it, else what the project and the host say. */
  const arrive = async (info: WorkspaceInfo, more: Partial<NewSessionState> = {}) => {
    set({ info, ...more });
    if (toClone(state()) === false && hasOrigin(info)) void fetchBranches(true);
    const wants = wanted;
    wanted = undefined;
    if (wants !== undefined) {
      set({ picked: keptPick(info, wants.branch, wants.worktree === true), side: wants.startFrom });
      if (wants.worktree !== true || offersWorktree(info) === false) return;
      set({ worktree: true });
      if (wants.worktreeName) return worktree.set(wants.worktreeName);
      return worktree.roll();
    }
    const from = cut;
    cut = undefined;
    const { own } = agent.usual();
    if (own?.agent !== undefined && found(catalog.state(), own.agent)) agent.choose(own.agent);
    const side = info.branches.some(({ name, remote }) => name === from && remote === false) ? 'local' : info.branches.some(({ name, remote }) => name === `origin/${from}` && remote) ? 'remote' : undefined;
    if (from !== undefined && side !== undefined) {
      set({ picked: from, side });
      return worktree.use(true);
    }
    const base = own?.baseBranch;
    if (base !== undefined && info.branches.some((branch) => branch.name === base || branch.name === `origin/${base}`)) set({ picked: base });
    if (own?.workIn === undefined ? catalog.state().settings?.newSession.workIn === 'newWorktree' : own.workIn === 'worktree') await worktree.use(true);
  };
  const chooseFolder = async (folder: string, wants?: Wanted, from?: string): Promise<void> => {
    const asked = goTo({ kind: 'folder', folder }, wants, from);
    try {
      const info = await host.ask('workspace', { folder });
      if (asked !== turn.place) return;
      const { projects, info: at } = catalog.state();
      const repo = info.repo && `${info.repo.owner}/${info.repo.name}`;
      if (projectAt(projects, folder, at?.home ?? '') === undefined) {
        const project = projectOfClone(projects, repo);
        if (project !== undefined) return await chooseFolder(project.path, wants, from);
        const clash = worktreeClash(projects, info.folder, repo);
        if (clash !== undefined) return set({ placeProblem: new Refused(`The worktrees of ${clash.project} already use the folder ${clash.directory}`, 'worktree.folderShared', clash) });
      }
      await arrive(info);
    } catch (error) {
      if (asked === turn.place) set({ placeProblem: error as Error });
    }
  };
  /** The folder where the host clones and makes projects. */
  const projectsFolder = async () => (catalog.state().info ?? (await host.ask('hostInfo', {}))).projectsFolder;
  const chooseRepo = async (repo: string, wants?: Wanted) => {
    const asked = goTo({ kind: 'repo', repo, folder: '', toClone: true }, wants);
    try {
      const folder = `${await projectsFolder()}/${repo}`;
      if (asked !== turn.place) return;
      set({ place: { kind: 'repo', repo, folder, toClone: true } });
      const there = await host.ask('workspace', { folder }).catch((error: unknown) => {
        if (error instanceof Refused) return undefined; // it is not cloned
        throw error;
      });
      if (asked !== turn.place) return;
      if (there !== undefined) return await arrive(there, { place: { kind: 'repo', repo, folder, toClone: false } });
      const { default: main, branches, hasMore } = await host.ask('repoBranches', { repo });
      if (asked !== turn.place) return;
      const names = branches.includes(main) ? branches : [main, ...branches];
      await arrive(
        { folder, git: true, bare: false, linkedWorktree: false, repo: null, branch: main, defaultBranch: main, dirty: 0, branches: names.map((name) => ({ name, remote: false })), fetchedAt: null },
        { branchesPartial: hasMore },
      );
    } catch (error) {
      if (asked === turn.place) set({ placeProblem: error as Error });
    }
  };
  const chooseNewProject = async (name: string) => {
    const asked = goTo({ kind: 'project', name, folder: '' });
    try {
      const folder = `${await projectsFolder()}/local/${name}`;
      if (asked === turn.place) set({ place: { kind: 'project', name, folder } });
    } catch (error) {
      if (asked === turn.place) set({ placeProblem: error as Error });
    }
  };
  const chooseScratch = () => void goTo({ kind: 'scratch' });
  /** Reads again a place that could not be read. */
  const retryPlace = async () => {
    const { place } = state();
    if (place?.kind === 'folder') await chooseFolder(place.folder, wanted, cut);
    if (place?.kind === 'repo') await chooseRepo(place.repo, wanted);
    if (place?.kind === 'project') await chooseNewProject(place.name);
  };

  return {
    chooseFolder,
    chooseRepo,
    chooseNewProject,
    chooseScratch,
    /** No place at all. */
    clear: () => void goTo(undefined),
    retry: retryPlace,
    fetchBranches,
    wanted: () => wanted,
  };
}
export type PlaceChoice = ReturnType<typeof placeChoice>;
