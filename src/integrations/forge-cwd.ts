import { execFileSync, spawnSync } from 'node:child_process';
import { existsSync, mkdirSync } from 'node:fs';
import { join } from 'node:path';
import type { EnginePlaces } from '../config/places.ts';
import { repoNamePattern } from '../config/schema.ts';

/**
 * Where to run `gh` / Forge for a repo. Forge picks the App installation from the `origin` of the cwd, so it must
 * be a repo under the right owner: the project's clone (`clonePath`, ADR 0061) when the repo has one, and when it has none (the
 * first poll comes first, and a repo with no project is only reported) a stub repo whose only content is that `origin`.
 */
export function forgeCwd(places: Pick<EnginePlaces, 'state'>, clonePath: (repo: string) => string | undefined, remoteUrl: (repo: string) => string = (repo) => `https://github.com/${repo}.git`): (repo: string) => string {
  return (repo) => {
    if (!repoNamePattern.test(repo)) throw new Error(`invalid repo "${repo}", expected owner/name`);
    const clone = clonePath(repo);
    if (clone !== undefined && existsSync(join(clone, '.git'))) return clone;
    const stub = join(places.state, 'forge-cwd', repo);
    if (!existsSync(join(stub, '.git'))) {
      mkdirSync(stub, { recursive: true });
      execFileSync('git', ['init', '-q'], { cwd: stub });
    }
    // Separate step: a process killed between init and here leaves a stub that the next call completes.
    if (spawnSync('git', ['remote', 'get-url', 'origin'], { cwd: stub }).status !== 0) execFileSync('git', ['remote', 'add', 'origin', remoteUrl(repo)], { cwd: stub });
    return stub;
  };
}
