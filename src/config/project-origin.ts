import { execFileSync } from 'node:child_process';
import { createScopedLogger } from '@ashulab/universal-logger';
import { sameRepository } from '../chat/folder.ts';
import { expandHome } from './places.ts';
import { readProjectsFile, type ProjectEntry } from './projects.ts';

const log = createScopedLogger('project-origin');

/**
 * `origin` of a project's folder as git resolves it; undefined when the folder is gone, is not a repository, is only a subfolder of one (git would answer for the repository
 * around it, which is not this folder's own) or has no origin, which is a project that matches nothing (ADR 0063).
 */
function originOf(project: ProjectEntry): string | undefined {
  const git = (args: string[]) => execFileSync('git', args, { cwd: expandHome(project.path), encoding: 'utf8', timeout: 5_000, stdio: ['ignore', 'pipe', 'ignore'] });
  try {
    if (git(['rev-parse', '--show-prefix']).trim() !== '') return undefined; // empty at the top of a repository
    return git(['remote', 'get-url', 'origin']);
  } catch {
    return undefined;
  }
}

/**
 * The clone of a repository (`owner/name`): the folder of the project whose `origin` is that repository (ADR 0062, 0063), or undefined when there is none.
 * Reads each project's git config and changes nothing, so the engine never writes `projects.json` or a project's folder to know it.
 */
export function cloneOf(projects: ProjectEntry[], repo: string): string | undefined {
  const project = projects.find((entry) => {
    const origin = originOf(entry);
    return origin !== undefined && sameRepository(origin, repo);
  });
  return project === undefined ? undefined : expandHome(project.path);
}

/** Whether a repository is a project (`cloneOf` finds its folder). */
export function projectFinder(projects: ProjectEntry[]): (repo: string) => boolean {
  return (repo) => cloneOf(projects, repo) !== undefined;
}

/**
 * The one answer to "where is the engine's clone of this repository": it reads `projects.json` of the Carrier folder each time, so a project added or
 * removed while the engine runs is followed, and answers undefined for a repository with no project (the caller refuses; nothing is cloned on the side).
 * A `projects.json` that cannot be read answers the same, and says why in the log.
 */
export function projectClone(folder?: string): (repo: string) => string | undefined {
  return (repo) => {
    const read = readProjectsFile(folder);
    if (read.ok) return cloneOf(read.projects, repo);
    log.warn('projects.json cannot be read, so no repository has a clone', { problem: `${read.errors[0]!.path}: ${read.errors[0]!.message}` });
    return undefined;
  };
}
