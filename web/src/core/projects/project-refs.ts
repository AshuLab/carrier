import type { SessionsReplies, SessionsRequest } from '../../connection/protocol.ts';
import type { HostConnection } from '../host/host.ts';
import { store } from '../base/store.ts';
import { Refused } from '../../connection/service.ts';

// The branches and worktrees of a project, and removing them. The rule of it all: a removal says what the person saw, and the host refuses one that holds more than that now.

type List = SessionsReplies['listProjectRefs'];
export type ProjectRef = List['refs'][number];
export type CheckedRef = SessionsReplies['checkProjectRefs']['refs'][number];
export type Removal = Extract<SessionsRequest, { cmd: 'removeProjectRefs' }>['items'][number];
type Scope = NonNullable<Extract<SessionsRequest, { cmd: 'listProjectRefs' }>['scope']>;

const PAGE = 20;
const REMOVALS_PER_REQUEST = 40;

export type ProjectRefsState = {
  scope?: Scope;
  query: string;
  list?: List;
  /** What git and GitHub say of the ones on screen, by id: only what was checked can be removed. */
  checked: Record<string, CheckedRef>;
  /** The ones whose work is finished: safe to remove at once. */
  finished: CheckedRef[];
  loading: boolean;
  removing: string[];
  /** Why each one that stayed was not removed. */
  failed: Record<string, Error>;
  problem?: Error;
};

/** Whether removing it loses work that is nowhere else. A worktree's branch stays, unless it has none, and keeps its commits. */
export const losesWork = ({ where, branch, dirty, hidden, onlyHere }: CheckedRef) => dirty > 0 || hidden || (onlyHere > 0 && (where !== 'worktree' || branch === null));

/** The removal of one, as the person accepts it: `branch` takes a worktree's branch with it, `origin` the copy on GitHub, for everyone. */
export function removalOf(ref: CheckedRef, { branch = false, origin = false }: { branch?: boolean; origin?: boolean } = {}): Removal {
  return {
    id: ref.id, sha: ref.sha,
    ...(ref.dirty > 0 && { dirty: ref.dirty }), ...(ref.hidden && { hidden: true }), ...(ref.open && { stop: true }),
    ...(branch && ref.where === 'worktree' && ref.branch !== null && ref.isDefault === false && { branch: true }),
    ...(origin && ref.origin !== null && { origin: ref.origin }),
  };
}
/** Several at once: never one that a session works in, nor anything on GitHub. */
export const removalsOf = (refs: CheckedRef[]): Removal[] => refs.filter(({ unread, open, locked }) => !unread && !open && !locked).map((ref) => removalOf(ref));
/** The cleanup of finished work: the host leaves any that is not safe any more. */
export const cleanupOf = (refs: CheckedRef[]): Removal[] =>
  refs.map(({ id, sha, where, session, branch }) => ({ id, sha, safeOnly: true, ...(where === 'worktree' && session === null && branch !== null && { branch: true }) }));

export function projectRefsStore(host: HostConnection, folder: string) {
  const { state, set, subscribe } = store<ProjectRefsState>({ query: '', checked: {}, finished: [], loading: false, removing: [], failed: {} });
  let turn = 0;
  let limit = PAGE;

  const check = async (ids: string[], refetch = false) => {
    for (let from = 0; from < ids.length; from += PAGE) {
      const { refs } = await host.ask('checkProjectRefs', { folder, ids: ids.slice(from, from + PAGE), ...(refetch && from === 0 && { refetch }) });
      set({ checked: { ...state().checked, ...Object.fromEntries(refs.map((ref) => [ref.id, ref])) } });
    }
  };
  const load = async (refetch = false) => {
    const asked = ++turn;
    const { scope, query } = state();
    const scoped = scope !== undefined && { scope };
    set({ loading: true, problem: undefined });
    try {
      const list = await host.ask('listProjectRefs', { folder, ...scoped, ...(query !== '' && { query }), limit });
      if (asked !== turn) return;
      // one that moved since it was checked is not what was checked
      const now = new Map([list.main, ...list.refs].map(({ id, sha }) => [id, sha]));
      set({ list, checked: Object.fromEntries(Object.entries(state().checked).filter(([id, { sha }]) => (now.get(id) ?? sha) === sha)) });
      await check([list.main, ...list.refs].map(({ id }) => id).filter((id) => refetch || state().checked[id] === undefined), refetch);
      const { refs } = await host.ask('findFinishedRefs', { folder, ...scoped });
      if (asked === turn) set({ finished: refs, loading: false });
    } catch (error) {
      if (asked === turn) set({ problem: error as Error, loading: false });
    }
  };

  return {
    state,
    subscribe,
    load: () => load(),
    show: (scope: Scope | undefined, query = '') => {
      limit = PAGE;
      set({ scope, query });
      return load();
    },
    more: () => {
      limit += PAGE;
      return load();
    },
    /** Fetches from GitHub and checks everything again. */
    checkAgain: async () => {
      let unreachable: Error | undefined;
      await host.ask('fetch', { folder }).catch((error: Error) => (unreachable = error)); // what is on the disk is checked all the same
      set({ checked: {}, failed: {} });
      await load(true);
      if (unreachable !== undefined) set({ problem: unreachable });
    },
    /** Checks these before the person is asked about them. */
    check: async (ids: string[]) => {
      await check(ids.filter((id) => state().checked[id] === undefined));
      return ids.flatMap((id) => state().checked[id] ?? []);
    },
    /** Removes what the person accepted. A worktree goes alone, since it takes long, and branches in groups. */
    remove: async (removals: Removal[]) => {
      const wanted = removals.filter(({ id }) => state().removing.includes(id) === false);
      if (wanted.length === 0) return;
      const ids = new Set(wanted.map(({ id }) => id));
      const isTree = ({ id }: Removal) => (state().checked[id] ?? state().finished.find((ref) => ref.id === id))?.where === 'worktree';
      const trees = wanted.filter(isTree);
      const others = wanted.filter((removal) => trees.includes(removal) === false);
      const groups = [...trees.map((tree) => [tree]), ...Array.from({ length: Math.ceil(others.length / REMOVALS_PER_REQUEST) }, (_, at) => others.slice(at * REMOVALS_PER_REQUEST, (at + 1) * REMOVALS_PER_REQUEST))];
      set({ removing: [...state().removing, ...ids], failed: Object.fromEntries(Object.entries(state().failed).filter(([id]) => ids.has(id) === false)) });
      for (const items of groups) {
        let failed: Record<string, Error>;
        try {
          const { results } = await host.ask('removeProjectRefs', { folder, items });
          failed = Object.fromEntries(results.flatMap(({ id, error }) => (error === null ? [] : [[id, new Refused(error.text, error.code, error.params)]])));
        } catch (error) {
          failed = Object.fromEntries(items.map(({ id }) => [id, error as Error]));
        }
        const done = new Set(items.map(({ id }) => id));
        set({
          failed: { ...state().failed, ...failed },
          removing: state().removing.filter((id) => done.has(id) === false),
          checked: Object.fromEntries(Object.entries(state().checked).filter(([id]) => done.has(id) === false)), // gone, or not what was seen
        });
      }
      await load();
    },
  };
}
