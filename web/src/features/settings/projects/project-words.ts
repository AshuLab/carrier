import type { ListedProject } from '../../../connection/protocol.ts';
import * as copy from '../../../core/copy/copy.generated.ts';
import { NotAProject } from '../../../core/projects/projects.ts';
import type { CheckedRef } from '../../../core/projects/project-refs.ts';

const locale = navigator.language;
export const projectName = ({ name, path }: Pick<ListedProject, 'name' | 'path'>) => name ?? path.split('/').at(-1) ?? path;

export function problemOf(error: Error): string {
  if (error instanceof NotAProject === false) return error.message;
  return error.why === 'worktree' ? copy.projectsFolderIsWorktree(locale) : error.why === 'taken' ? copy.projectsFolderAlreadyProject(locale) : copy.projectsFolderClash(locale, { project: error.other ?? '' });
}

/** Whether a branch or a worktree can go, in two words; nothing until it was checked. */
export function verdictWords({ verdict }: CheckedRef): string | undefined {
  return {
    inUse: copy.projectsWorktreeVerdictInUse(locale), unsaved: copy.projectsWorktreeVerdictUnsavedWork(locale), inReview: copy.projectsWorktreeVerdictInReview(locale),
    safe: copy.projectsWorktreeVerdictSafeToRemove(locale), prClosed: copy.projectsWorktreeVerdictPrClosed(locale), pushed: copy.projectsWorktreeVerdictPushed(locale), unchecked: undefined,
  }[verdict];
}

/** A size on the disk, in the person's own numbers. */
export function sizeWords(bytes: number): string {
  const units = ['byte', 'kilobyte', 'megabyte', 'gigabyte', 'terabyte'] as const;
  const at = Math.min(bytes === 0 ? 0 : Math.floor(Math.log10(bytes) / 3), units.length - 1);
  return new Intl.NumberFormat(locale, { style: 'unit', unit: units[at], maximumFractionDigits: at > 1 ? 1 : 0 }).format(bytes / 1000 ** at);
}
