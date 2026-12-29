import type { ListedProject, SessionsReplies, SessionsRequest } from '../../../../src/client/connection/protocol.ts';
import type { CatalogState } from '../../../../src/client/host/catalog.ts';
import type { HostConnection } from '../../../../src/client/host/host.ts';
import { saver } from '../../../../src/client/base/saver.ts';
import { oneAtATime, store } from '../../../../src/client/base/store.ts';
import { expand, projectAt, projectOfClone, worktreeClash } from './workspace.ts';

/** How often a clone or a measure that runs is asked about: the host says nothing of its progress. */
const WORKING_MS = 1000;
const FOLDERS_PER_REQUEST = 100;

type Clone = SessionsReplies['listProjectClones']['clones'][number];
type Figure = SessionsReplies['listProjectDisk']['projects'][number];
export type ProjectsState = {
  /** The clones that run or failed; one that ends is a project. */
  clones: Clone[];
  /** What each folder takes on the disk. */
  disk: Record<string, Figure>;
  measuring: string[];
};
/** Why a folder cannot be a project, before the host is asked. */
export class NotAProject extends Error {
  readonly why: 'worktree' | 'taken' | 'clash';
  readonly other?: string;
  constructor(why: NotAProject['why'], other?: string) {
    super(`not a project: ${why}`);
    this.why = why;
    this.other = other;
  }
}
type ProjectChange = Extract<SessionsRequest['cmd'], 'updateProject' | 'updateProjectIcon' | 'setProjectIconImage' | 'updateProjectDefaults' | 'updateProjectTags' | 'updateProjectActions' | 'removeProject' | 'setProjectsFolder'>;

/** What the person does with the projects of a host. The list itself is the catalog's, which the host keeps up to date. */
export function projectsStore(host: HostConnection, catalog: { state(): CatalogState }) {
  const { state, set, subscribe } = store<ProjectsState>({ clones: [], disk: {}, measuring: [] });
  let unfollow: (() => void) | undefined;
  let next: ReturnType<typeof setTimeout> | undefined;
  const changes = saver();

  const home = () => catalog.state().info?.home ?? '';
  const keep = ({ projects, measuring }: SessionsReplies['listProjectDisk']) =>
    set({ measuring, disk: { ...state().disk, ...Object.fromEntries(projects.filter(({ bytes }) => bytes !== null).map((figure) => [figure.folder, figure])) } });
  const read = oneAtATime(async () => {
    clearTimeout(next);
    try {
      set({ clones: (await host.ask('listProjectClones', {})).clones });
      if (state().measuring.length > 0) keep(await host.ask('listProjectDisk', { folders: state().measuring }));
    } catch {
      return; // the next connection reads again
    }
    if (unfollow !== undefined && (state().measuring.length > 0 || state().clones.some((clone) => clone.state === 'cloning'))) next = setTimeout(read, WORKING_MS);
  });

  /** Looks at a folder before it becomes a project, or the place of one. */
  const inspect = async (folder: string, replacing?: string) => {
    const others = catalog.state().projects.filter(({ path }) => path !== replacing);
    const info = await host.ask('workspace', { folder });
    if (info.linkedWorktree) throw new NotAProject('worktree');
    const repo = info.repo === null ? null : `${info.repo.owner}/${info.repo.name}`;
    const known = projectAt(others, folder, home()) ?? (replacing === undefined ? projectOfClone(others, repo) : undefined);
    const clash = known === undefined ? worktreeClash(others, folder, repo) : undefined;
    if (clash !== undefined) throw new NotAProject('clash', clash.project);
    return known;
  };

  return {
    state,
    subscribe,
    changes,
    start: () => {
      if (unfollow !== undefined) return;
      unfollow = () => {}; // `read` asks whether this is followed
      unfollow = host.follow('projects', () => void read());
    },
    stop: () => {
      clearTimeout(next);
      unfollow?.();
      unfollow = undefined;
    },

    /** Measures the folders: the ones with no recent figure, or all of them `now`. */
    measure: async (folders: string[], refresh: 'stale' | 'now' = 'stale') => {
      if (folders.length === 0) return;
      keep(await host.ask('listProjectDisk', { folders: folders.map((folder) => expand(folder, home())), refresh }));
      void read();
    },
    /** Brings a repository of GitHub; how it goes is in `clones`. */
    clone: (repo: string, parent?: string) =>
      changes.save(`clone:${repo}`, async () => {
        const started = await host.ask('cloneProject', { repo, ...(parent !== undefined && { parent }) });
        void read();
        return started;
      }),
    dismissClone: async (repo: string) => set({ clones: (await host.ask('dismissClone', { repo })).clones }),
    create: (name: string, parent?: string) => changes.save('new', () => host.ask('newProject', { name, ...(parent !== undefined && { parent }) })),
    /** Makes a folder a project; answers its path, or the one of the project it is already. */
    add: (folder: string) =>
      changes.save('add', async (): Promise<{ path: string; added: boolean }> => {
        const known = await inspect(folder);
        if (known !== undefined) return { path: known.path, added: false };
        const { saved, added } = await host.ask('addProject', { folder });
        return { path: saved.path, added };
      }),
    /** Says where the folder of a project is now. */
    move: (path: string, folder: string) =>
      changes.save(path, async () => {
        const other = await inspect(folder, path);
        if (other !== undefined) throw new NotAProject('taken', other.name ?? other.path);
        return host.ask('moveProject', { path, folder });
      }),
    /** Changes one thing of a project; `key` names the row that shows how it goes. */
    change: <Command extends ProjectChange>(key: string, cmd: Command, fields: Parameters<typeof host.ask<Command>>[1]) =>
      changes.save(key, () => host.ask(cmd, fields)) as Promise<SessionsReplies[Command] | undefined>,

    /** The worktrees of each folder, or why one could not be read. */
    worktrees: async (folders: string[]) => {
      const all = folders.map((folder) => expand(folder, home()));
      const found: SessionsReplies['listProjectWorktrees']['projects'] = [];
      for (let from = 0; from < all.length; from += FOLDERS_PER_REQUEST) found.push(...(await host.ask('listProjectWorktrees', { folders: all.slice(from, from + FOLDERS_PER_REQUEST) })).projects);
      return found;
    },
    /** Deletes the folder of a project that Carrier made, with its worktrees, from the disk. The host refuses it while a session is open or work is not saved. */
    deleteFolder: (path: string) => changes.save(path, () => host.ask('deleteProjectFolder', { path })),
  };
}
export type Projects = ReturnType<typeof projectsStore>;

/** Only what Carrier cloned or created can be deleted from the disk. */
export const canDeleteFolder = ({ origin }: Pick<ListedProject, 'origin'>) => origin === 'cloned' || origin === 'created';
type Listed = SessionsReplies['list']['sessions'];
const isOf = (path: string, home: string) => ({ workspace, folder }: Listed[number]) => expand('base' in workspace ? workspace.base : folder, home) === expand(path, home);
/** When a session last worked in a project. */
export const lastActiveOf = (sessions: Listed, path: string, home: string): number | undefined => {
  const times = sessions.filter(isOf(path, home)).map(({ lastActiveAt }) => lastActiveAt);
  return times.length === 0 ? undefined : Math.max(...times);
};
/** The sessions of a project that must end before its folder is deleted. */
export const openSessionsOf = (sessions: Listed, path: string, home: string) => sessions.filter(isOf(path, home)).filter(({ live, state }) => live || state !== 'idle');
