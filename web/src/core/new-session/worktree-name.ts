import { offersWorktree } from '../projects/workspace.ts';
import { toClone, type Draft } from './state.ts';

const NAME_WAIT_MS = 400;

/** The worktree of a new session: whether there is one, and a name that is free. */
export function worktreeName({ host, state, set }: Draft) {
  let turn = 0; // changes with the name and the place: an answer about the one before is of no use
  let nameTimer: ReturnType<typeof setTimeout> | undefined;

  const checkName = async (asked: number, folder: string, name: string) => {
    try {
      const { valid, free, reason } = await host.ask('checkName', { folder, name });
      if (asked === turn) set(valid && free ? { nameState: 'free' } : { nameState: 'problem', nameReason: reason });
    } catch (error) {
      if (asked === turn) set({ nameState: 'problem', nameReason: (error as Error).message });
    }
  };
  const setName = (name: string) => {
    const asked = ++turn;
    clearTimeout(nameTimer);
    const folder = state().info?.folder;
    // a repository that is not cloned has nothing to check it against: the host does when it is
    set({ name, nameReason: undefined, nameState: toClone(state()) || folder === undefined ? 'free' : 'checking' });
    if (state().nameState === 'checking') nameTimer = setTimeout(() => void checkName(asked, folder!, name), NAME_WAIT_MS);
  };
  /** Another free name; a repository that is not cloned gets one from the host when it is. */
  const rollName = async () => {
    const asked = ++turn;
    clearTimeout(nameTimer);
    const folder = state().info?.folder;
    if (folder === undefined || toClone(state())) return set({ name: '', nameState: 'free', nameReason: undefined });
    set({ nameState: 'suggesting', nameReason: undefined });
    try {
      const { name } = await host.ask('suggestName', { folder });
      if (asked === turn) set({ name, nameState: 'free' });
    } catch (error) {
      if (asked === turn) set({ nameState: 'problem', nameReason: (error as Error).message });
    }
  };
  const useWorktree = async (on: boolean) => {
    if (on && offersWorktree(state().info) === false) return;
    set({ worktree: on });
    if (on && state().name === '') await rollName();
  };

  return {
    set: setName,
    roll: rollName,
    use: useWorktree,
    /** The place is another one: what was asked of this name is of no use. */
    drop: () => {
      turn++;
      clearTimeout(nameTimer);
    },
  };
}
export type WorktreeName = ReturnType<typeof worktreeName>;
