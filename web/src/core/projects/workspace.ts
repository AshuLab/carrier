import type { ListedProject, WorkspaceInfo } from '../../../../src/client/connection/protocol.ts';

// The rules of where a session works: what a folder allows, the branch a worktree starts from and which project a folder is. The Swift apps have the same ones (`WorktreeChoice.swift`).

/** Which copy of a branch a worktree starts from: the one on `origin` or the one on the host's disk. */
export type Side = 'remote' | 'local';

/** A worktree needs a repository with a working folder and a commit to start from. */
export const offersWorktree = (info: WorkspaceInfo | undefined): info is WorkspaceInfo => info !== undefined && info.git && info.bare === false && info.branches.length > 0;
/** Whether there is an `origin` to fetch from. */
export const hasOrigin = (info: WorkspaceInfo) => info.git && info.bare === false && (info.repo !== null || info.branches.some((branch) => branch.remote));

const has = (info: WorkspaceInfo, name: string, remote: boolean) => info.branches.some((branch) => branch.name === name && branch.remote === remote);

/** The branch a worktree starts from when none was picked: the default one as it is listed, else the checked-out one, else none and the person is asked. */
const usualStart = (info: WorkspaceInfo) =>
  [info.defaultBranch, `origin/${info.defaultBranch}`].find((name) => info.branches.some((branch) => branch.name === name)) ?? info.branch ?? undefined;

/**
 * The branch of a kept plan as a pick: only when it is not the one the draft has by itself. Kept as a pick, the default of a worktree would switch the base folder, and the base folder's branch would
 * be where a worktree starts.
 */
export function keptPick(info: WorkspaceInfo, branch: string | undefined, worktree: boolean): string | undefined {
  const own = worktree ? usualStart(info) : info.branch;
  return own === branch || (worktree && own === `origin/${branch}`) ? undefined : branch;
}

export type StartPoint = { branch: string; side?: Side };
/**
 * Where a worktree is cut from: the branch by its bare name, and its side. A branch that is only on one side starts there, whatever was chosen; one on both starts on the chosen side, else on
 * the one its picked name says, else on the host's setting. A repository that is not cloned yet has no sides.
 */
export function startPoint(info: WorkspaceInfo, { picked, side, setting, toClone }: { picked?: string; side?: Side; setting: Side; toClone: boolean }): StartPoint | undefined {
  const named = picked ?? usualStart(info);
  if (named === undefined) return undefined;
  const namedRemote = has(info, named, true);
  const branch = namedRemote ? named.slice('origin/'.length) : named;
  if (toClone) return { branch };
  if (has(info, `origin/${branch}`, true) === false) return { branch, side: 'local' };
  if (has(info, branch, false) === false) return { branch, side: 'remote' };
  return { branch, side: side ?? (namedRemote ? 'remote' : setting) };
}

/** What the person should know of a start: a local branch that lacks commits of its copy on `origin`, or a remote one that lacks commits not pushed. */
export function startWarning(info: WorkspaceInfo, start: StartPoint): { kind: 'behind' | 'notPushed'; count: number } | undefined {
  const local = info.branches.find((branch) => branch.remote === false && branch.name === start.branch);
  const count = (start.side === 'local' ? local?.behind : start.side === 'remote' ? local?.ahead : 0) ?? 0;
  return count > 0 ? { kind: start.side === 'local' ? 'behind' : 'notPushed', count } : undefined;
}

/** The branch the folder itself is moved to: the picked one, when it is not the checked-out one and no worktree is asked for. */
export const branchChange = (info: WorkspaceInfo | undefined, picked: string | undefined): string | undefined =>
  info !== undefined && info.git && info.bare === false && picked !== info.branch ? picked : undefined;

/** A path as it is read, with `~` for the folder of the person. */
export const shorten = (path: string, home: string) => (home !== '' && (path === home || path.startsWith(`${home}/`)) ? `~${path.slice(home.length)}` : path);
export const expand = (path: string, home: string) => (path === '~' || path.startsWith('~/') ? home + path.slice(1) : path).replace(/(?<=.)\/+$/, '');
export const projectAt = (projects: ListedProject[], folder: string, home: string) => projects.find((project) => expand(project.path, home) === expand(folder, home));

const nameOf = (folder: string) => folder.split('/').findLast((part) => part !== '') ?? folder;
const directoryOf = (folder: string, repo: string | null) => repo ?? `local/${nameOf(folder)}`;

/** The project that `folder` is another clone of: choosing one is choosing the other (ADR 0063). */
export const projectOfClone = (projects: ListedProject[], repo: string | null) => (repo === null ? undefined : projects.find((project) => project.repo?.toLowerCase() === repo.toLowerCase()));
/** The project whose worktrees live where the ones of `folder` would; two cannot share it (ADR 0041). */
export function worktreeClash(projects: Pick<ListedProject, 'path' | 'name' | 'repo'>[], folder: string, repo: string | null): { project: string; directory: string } | undefined {
  const mine = directoryOf(folder, repo).toLowerCase();
  const other = projects.find((project) => project.path !== folder && directoryOf(project.path, project.repo).toLowerCase() === mine);
  return other && { project: other.name ?? nameOf(other.path), directory: directoryOf(other.path, other.repo) };
}
