import type { CatalogState } from '../../../../src/client/host/catalog.ts';
import { refOf } from '../projects/branches.ts';
import { branchChange } from '../projects/workspace.ts';
import { startOf, toClone, type NewSessionState } from './state.ts';

export type SendStep =
  | { does: 'download'; repo: string; into: string }
  | { does: 'update'; repo: string }
  | { does: 'change'; /** None on a detached HEAD. */ from: string | null; to: string }
  | { does: 'fetch'; ref: string }
  | { does: 'cut'; /** Empty until there is one. */ name: string; ref: string; isClone: boolean };

/** What sending does before the agent starts, in order; nothing when it only starts it in the folder. */
export function sendSteps(state: NewSessionState, has: CatalogState): SendStep[] {
  const { place, info, picked, worktree, name } = state;
  const isClone = toClone(state);
  const steps: SendStep[] = [];
  if (place?.kind === 'repo') steps.push(isClone ? { does: 'download', repo: place.repo, into: has.info?.projectsFolder ?? place.folder } : { does: 'update', repo: place.repo });
  const to = worktree || isClone ? undefined : branchChange(info, picked);
  if (to !== undefined) steps.push({ does: 'change', from: info?.branch ?? null, to });
  const start = startOf(state, has);
  if (start === undefined) return steps;
  if (start.side === 'remote' && place?.kind !== 'repo') steps.push({ does: 'fetch', ref: refOf(start) });
  return [...steps, { does: 'cut', name, ref: refOf(start), isClone }];
}
