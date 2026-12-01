import { execFileSync } from 'node:child_process';
import { sameRepository } from '../chat/folder.ts';
import { expandHome } from './places.ts';
import type { ProjectEntry } from './projects.ts';

/** `origin` of a project's folder as git resolves it; undefined when the folder is gone, is not a repository or has no origin, which is a project that matches nothing (ADR 0062). */
function originOf(project: ProjectEntry): string | undefined {
  try {
    return execFileSync('git', ['remote', 'get-url', 'origin'], { cwd: expandHome(project.path), encoding: 'utf8', timeout: 5_000, stdio: ['ignore', 'pipe', 'ignore'] });
  } catch {
    return undefined;
  }
}

/**
 * Whether a repository (`owner/name`) is a project: one whose `origin` is that repository (ADR 0061, 0062). Reads each project's git config once and changes nothing,
 * so the engine never writes `projects.json` or a project's folder to know it.
 */
export function projectFinder(projects: ProjectEntry[]): (repo: string) => boolean {
  const origins = projects.flatMap((project) => originOf(project) ?? []);
  return (repo) => origins.some((origin) => sameRepository(origin, repo));
}
