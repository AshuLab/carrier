/** The epic's branch is checked out in the project's own folder, where the engine never works: a person has to move that folder to another branch. */
export class BranchInProjectFolder extends Error {
  readonly branch: string;
  readonly folder: string;
  constructor(branch: string, folder: string) {
    super(`the branch ${branch} is checked out in the project's folder ${folder}, where an epic cannot work: switch that folder to another branch and resume the epic`);
    this.branch = branch;
    this.folder = folder;
  }
}

export interface Workspaces {
  /** The epic's own worktree, cut from the project's clone and detached at its default branch: the tree `ship` is given. The same one when asked again. */
  prepareAuthor(repo: string, epic: number): Promise<string>;
  /**
   * The worktree of an issue's triage, beside the epic's own and never the same: made again at the default branch, or the one that is there with `keep` (a retry).
   * `prepareAuthor` removes it, unless it holds work that is nowhere else.
   */
  prepareTriage(repo: string, epic: number, options: { keep: boolean }): Promise<string>;
  /**
   * A separate checkout for a reviewer slot (`reviewer` by default, then an extra reviewer's key, named in the folder, and `lead`), at `commit` or, when none is given, the PR's
   * head, reset and cleaned of untracked files: its path and the commit it was made at. The same slot of an epic reuses its checkout; two slots never share one.
   */
  prepareReviewer(repo: string, epic: number, pr: number, options?: { slot?: string; commit?: string }): Promise<{ path: string; commit: string }>;
  /**
   * Where `branch` is checked out among the linked worktrees of the repo's clone (what `git worktree list` says), null when
   * nowhere; throws `BranchInProjectFolder` when the project's own folder has it. The real path is read back after `ship`, never assumed.
   */
  findWorktree(repo: string, branch: string): Promise<string | null>;
  /** Whether a saved workspace path is still on disk. */
  exists(path: string): Promise<boolean>;
  /**
   * Removes what a merged or cancelled epic left: the checkouts of its reviewers, the worktree of its triage, the epic's worktree and its lanes (found by what git reports), and the
   * epic's local branches already on the remote. Returns the worktrees it kept because they hold uncommitted or unsaved work, and the
   * local branches it kept because they were not on the remote.
   */
  cleanUp(repo: string, epic: number, branch: string | null): Promise<{ kept: string[] }>;
}
