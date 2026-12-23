import { execFileSync } from 'node:child_process';
import { createScopedLogger } from '@ashulab/universal-logger';
import { GITHUB_SSH_HOSTS, parseOrigin, sameRepository, sshAliasOf } from '../sessions/folder.ts';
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
  } catch (error) {
    // any other failure is an answer (no repository, no origin); this one is git saying nothing, and the project would be taken for one that is not there
    if ((error as NodeJS.ErrnoException).code === 'ETIMEDOUT') log.warn('git took more than 5 s to say where a project comes from, so the project matches no repository: try again', { folder: project.path });
    return undefined;
  }
}

const FAILED_FOR_MS = 60_000;
const sshHosts = new Map<string, { reached: string; failedAt?: number }>();

/**
 * The host `ssh` really reaches for `host`, which may be an alias of the person's ssh config (`ssh -G`, as `realGit.sshHost` does for the sessions service). An answer is kept for the life of
 * the process, so a change in the ssh config needs a restart (ponytail). When ssh cannot say (it is not on the engine's PATH, it fails or takes too long) the host stands for itself,
 * which is said in the log and kept for a minute only: a repository whose clone is found through an alias would be refused as not a project until a restart otherwise.
 */
function sshHostOf(host: string): string {
  const known = sshHosts.get(host);
  if (known !== undefined && (known.failedAt === undefined || Date.now() - known.failedAt < FAILED_FOR_MS)) return known.reached;
  try {
    // `host` starts with a letter or a digit (`sshAliasOf`) and `--` keeps it an argument and not an option
    const reached = /^hostname (\S+)$/m.exec(execFileSync('ssh', ['-G', '--', host], { encoding: 'utf8', timeout: 5_000, stdio: ['ignore', 'pipe', 'ignore'] }))?.[1];
    if (reached === undefined) throw new Error('ssh -G printed no hostname');
    sshHosts.set(host, { reached });
    return reached;
  } catch (error) {
    log.warn('ssh could not say where a host goes, so the host stands for itself for a minute', { host, problem: (error as Error).message });
    sshHosts.set(host, { reached: host, failedAt: Date.now() });
    return host;
  }
}

/** `owner/name`, as written, of an ssh remote whose host is an alias that `hostOf` says reaches GitHub (`git@github.com-work:o/n.git`); null for any other remote, GitHub's own address included. */
export function aliasedRepo(origin: string, hostOf: (host: string) => string = sshHostOf): string | null {
  if (parseOrigin(origin) !== null) return null; // GitHub's own address: nothing to ask ssh
  const aliased = sshAliasOf(origin);
  if (aliased === null || GITHUB_SSH_HOSTS.includes(hostOf(aliased.host).toLowerCase()) === false) return null;
  const repo = parseOrigin(`git@github.com:${aliased.path}`); // the same checks of the owner and the name as any other GitHub remote
  return repo === null ? null : `${repo.owner}/${repo.name}`;
}

/** Whether `origin` is the repository `repo`: written as GitHub's address, or as an ssh alias that `hostOf` says reaches GitHub (asked only for an ssh remote that is not GitHub's own address). */
function isRepository(origin: string, repo: string, hostOf: (host: string) => string): boolean {
  if (sameRepository(origin, repo)) return true;
  const aliased = aliasedRepo(origin, hostOf);
  return aliased !== null && sameRepository(aliased, repo);
}

/**
 * The clone of a repository (`owner/name`): the folder of the project whose `origin` is that repository (ADR 0062, 0063), or undefined when there is none. An `origin` that is an
 * ssh alias of GitHub counts, as in the sessions service (`hostOf` says where a host goes; ssh by default).
 * Reads each project's git config and changes nothing, so the engine never writes `projects.json` or a project's folder to know it.
 */
export function cloneOf(projects: ProjectEntry[], repo: string, hostOf: (host: string) => string = sshHostOf): string | undefined {
  const project = projects.find((entry) => {
    const origin = originOf(entry);
    return origin !== undefined && isRepository(origin, repo, hostOf);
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
