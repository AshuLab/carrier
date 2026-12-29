import type { WorkspaceInfo } from '../../../../src/client/connection/protocol.ts';
import { fold } from '../../../../src/client/base/fold.ts';
import type { Side, StartPoint } from './workspace.ts';

export type BranchRow = {
  name: string;
  isDefault: boolean;
  checkedOut: boolean;
  /** A local branch with no copy on `origin`. */
  localOnly: boolean;
  /** The commits of its copy on `origin` that a local branch lacks, and the ones it has that are not pushed. */
  behind: number;
  ahead: number;
};

/** The branches of a repository that match what was typed, by where they are. */
export function branchRows({ branches, branch, defaultBranch }: WorkspaceInfo, typed: string): Record<Side, BranchRow[]> {
  const onOrigin = new Set(branches.filter(({ remote }) => remote).map(({ name }) => name));
  const rows = (remote: boolean) =>
    branches
      .filter((one) => one.remote === remote && fold(one.name).includes(fold(typed.trim())))
      .map(({ name, behind = 0, ahead = 0 }) => ({
        name, behind, ahead,
        isDefault: defaultBranch !== null && (name === defaultBranch || name === `origin/${defaultBranch}`),
        checkedOut: remote === false && name === branch,
        localOnly: remote === false && onOrigin.has(`origin/${name}`) === false,
      }));
  return { local: rows(false), remote: rows(true) };
}

/** A start as git calls it. */
export const refOf = ({ branch, side }: StartPoint) => (side === 'remote' ? `origin/${branch}` : branch);
