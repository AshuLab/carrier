import type { Losses } from '../../core/sessions/actions.ts';

export const stopsWords = (processes: string[]) => `This stops ${processes.join(', ')}.`;

export function lossWords({ sessions, worktrees, losing, files, commits, processes }: Losses): string {
  return [
    sessions === 1 ? 'Delete this session? It cannot be undone.' : `Delete ${sessions} sessions? It cannot be undone.`,
    ...(processes.length > 0 ? [`It stops ${processes.map(({ description }) => description).join(', ')}.`] : []),
    ...(losing > 0 ? [`${losing} worktrees have work that is nowhere else: ${files} files with changes, ${commits} commits.`] : worktrees > 0 ? [`${worktrees} worktrees go with it.`] : []),
  ].join('\n');
}
