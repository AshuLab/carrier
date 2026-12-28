import type { SessionsReplies } from '../../../../src/client/connection/protocol.ts';
import { Refused } from '../../../../src/client/connection/service.ts';
import type { CatalogState } from '../../../../src/client/host/catalog.ts';
import type { HostConnection } from '../../../../src/client/host/host.ts';
import { store } from '../../../../src/client/base/store.ts';

// What there is to choose from when the person says where to work, besides the projects of the catalog: GitHub's repositories, the folders of the host and a new project.

type Repository = SessionsReplies['githubRepos']['repos'][number];
export type RepositoriesState = { repos: Repository[]; page: number; hasMore: boolean; loading: boolean; problem?: Error };

/** The repositories the host's GitHub login can read, a page at a time. */
export function repositoriesStore(host: HostConnection) {
  const { state, set, subscribe } = store<RepositoriesState>({ repos: [], page: 0, hasMore: true, loading: false });
  return {
    state,
    subscribe,
    /** The next page; after a problem, the one that failed. */
    loadMore: async () => {
      const { repos, page, hasMore, loading } = state();
      if (loading || hasMore === false) return;
      set({ loading: true, problem: undefined });
      try {
        const next = await host.ask('githubRepos', { page: page + 1 });
        set({ repos: [...repos, ...next.repos], page: page + 1, hasMore: next.hasMore });
      } catch (error) {
        set({ problem: error as Error });
      } finally {
        set({ loading: false });
      }
    },
  };
}
/** The `owner/name` that was typed, alone or in an address of GitHub. */
export function repositoryIn(typed: string): string | undefined {
  const name = typed.trim().replace(/^(?:(?:https?:\/\/|ssh:\/\/git@)?(?:www\.)?github\.com\/|git@github\.com:)/i, '').replace(/\/+$/, '').replace(/\.git$/, '');
  return /^[\w.-]+\/[\w.-]+$/.test(name) && name.split('/').every((part) => part !== '.' && part !== '..') ? name : undefined;
}
/** The ones that are not projects already. */
export const otherRepositories = (repos: Repository[], projects: CatalogState['projects']) => {
  const taken = new Set(projects.map((project) => project.repo?.toLowerCase()));
  return repos.filter((repo) => taken.has(repo.name.toLowerCase()) === false);
};

export type FoldersState = { listing?: SessionsReplies['listDirectory']; loading: boolean; problem?: Error; /** The one asked for last. */ wanted?: string };
/** A walk through the folders of the host's disk; one that cannot be read leaves the last one on screen. */
export function foldersStore(host: HostConnection) {
  const { state, set, subscribe } = store<FoldersState>({ loading: false });
  let turn = 0;
  const list = async (path: string, orAbove: boolean): Promise<SessionsReplies['listDirectory']> => {
    try {
      return await host.ask('listDirectory', { path });
    } catch (error) {
      const isMissing = error instanceof Refused && error.code === 'folder.missing';
      if (orAbove && isMissing && /^\/./.test(path)) return list(path.slice(0, path.lastIndexOf('/')) || '/', orAbove);
      throw error;
    }
  };
  return {
    state,
    subscribe,
    /** `orAbove` opens the nearest folder over one that is not there yet. */
    open: async (path: string, orAbove = false) => {
      const asked = ++turn;
      set({ loading: true, problem: undefined, wanted: path });
      try {
        const listing = await list(path, orAbove);
        if (asked === turn) set({ listing, loading: false });
      } catch (error) {
        if (asked === turn) set({ problem: error as Error, loading: false });
      }
    },
  };
}

/** Why a new project cannot have that name. The host checks it again when it makes it. */
export async function projectNameProblem(host: HostConnection, projectsFolder: string, name: string): Promise<'invalid' | 'taken' | undefined> {
  if (/^\w[\w.-]{0,99}$/.test(name) === false) return 'invalid';
  try {
    const { entries } = await host.ask('listDirectory', { path: `${projectsFolder}/local` });
    return entries.some((entry) => entry.name.toLowerCase() === name.toLowerCase()) ? 'taken' : undefined;
  } catch (error) {
    if (error instanceof Refused && error.code === 'folder.missing') return undefined; // the first one
    throw error;
  }
}
