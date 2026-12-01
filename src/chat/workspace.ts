import { statSync } from 'node:fs';
import { resolve } from 'node:path';
import { createScopedLogger } from '@ashulab/universal-logger';
import { expandHome } from '../config/places.ts';
import { LOCK_WORDS } from '../execution/git-lock.ts';
import { sameRepository } from './folder.ts';
import type { Git, GitResult } from './git.ts';
import { ChatRefused } from './runner.ts';

const log = createScopedLogger('chat');

/** What a folder is as a git repository: the answer to the `workspace` request. */
export type WorkspaceInfo = {
  folder: string;
  git: boolean;
  bare: boolean;
  linkedWorktree: boolean;
  repo: { owner: string; name: string } | null;
  branch: string | null;
  defaultBranch: string | null;
  dirty: number;
  /** `ahead` (commits not on `origin/<name>`) and `behind` (commits of it the branch lacks) are on a local branch that has an `origin/<name>`, and nowhere else. */
  branches: { name: string; remote: boolean; ahead?: number; behind?: number }[];
  fetchedAt: number | null;
};

const lines = (out: string) => out.split('\n').filter((line) => line !== '');

/** `owner/name` of a GitHub remote in its https or ssh form (with or without `.git`, a trailing slash or credentials); null for any other remote. */
export function parseOrigin(url: string): { owner: string; name: string } | null {
  const found = /^(?:https:\/\/(?:[^@/\s]+@)?github\.com\/|(?:ssh:\/\/)?git@github\.com[:/])([\w.-]+)\/([\w.-]+?)(?:\.git)?\/?$/i.exec(url.trim());
  if (found === null || [found[1], found[2]].some((part) => part === '.' || part === '..')) return null;
  return { owner: found[1]!, name: found[2]! };
}

const ALIASED = /^(?:ssh:\/\/)?git@(\w[\w.-]*)(?::\d+)?[:/]([\w.-]+\/[\w.-]+)\/?$/;
const GITHUB_SSH_HOSTS = ['github.com', 'ssh.github.com'];

/** `parseOrigin`, and also an ssh remote whose host is an alias in the person's ssh config (`github.com-work`) that `ssh` resolves to GitHub, as `gh` does. */
export async function resolveOrigin(git: Git, url: string): Promise<{ owner: string; name: string } | null> {
  const plain = parseOrigin(url);
  if (plain !== null) return plain;
  const aliased = ALIASED.exec(url.trim());
  if (aliased === null || GITHUB_SSH_HOSTS.includes((await git.sshHost(aliased[1]!)).toLowerCase()) === false) return null;
  return parseOrigin(`git@github.com:${aliased[2]}`); // the same checks of the owner and the name as any other GitHub remote
}

/**
 * The folder of the project whose `origin` is `repo` (`owner/name`), or undefined. Only `origin` is looked at: a project whose origin is a fork is another repository
 * than the upstream, whatever its other remotes are. A project whose folder git cannot read is skipped, and so is one that is not the top of its repository: git walks up from a subfolder to the origin of the repository around it, which is not that folder's own (ADR 0063).
 */
export async function projectOfRepository(git: Git, repo: string, projects: { path: string }[]): Promise<string | undefined> {
  for (const project of projects) {
    const folder = expandHome(project.path);
    const prefix = await git.run(folder, ['rev-parse', '--show-prefix']); // empty at the top of a repository, the way down to the folder below it
    if (prefix.ok === false || prefix.out.trim() !== '') continue;
    const url = await git.run(folder, ['remote', 'get-url', 'origin']);
    if (url.ok === false) continue;
    const found = await resolveOrigin(git, url.out);
    if (found !== null && sameRepository(`${found.owner}/${found.name}`, repo)) return folder;
  }
  return undefined;
}

/** The number of lines `git status --porcelain` printed. */
export const countPorcelain = (out: string) => lines(out).length;

const REFS = '%(refname) %(objectname)'; // a ref name has no space

/** From `for-each-ref --format=%(refname) %(objectname) refs/heads refs/remotes/origin`: local branches, then `origin/x` ones, `origin/HEAD` left out. */
export function parseBranches(out: string): { name: string; remote: boolean }[] {
  const found: { name: string; remote: boolean }[] = [];
  for (const line of lines(out)) {
    const ref = line.split(' ')[0]!;
    if (ref.startsWith('refs/heads/')) found.push({ name: ref.slice('refs/heads/'.length), remote: false });
    else if (ref.startsWith('refs/remotes/origin/') && ref !== 'refs/remotes/origin/HEAD') found.push({ name: ref.slice('refs/remotes/'.length), remote: true });
  }
  return found.sort((a, b) => Number(a.remote) - Number(b.remote)); // stable: each group stays in git's order
}

/** How many commits each local branch that has an `origin/<name>` is ahead of it and behind it, in one `rev-list --left-right --count` per branch that differs (the same commit is 0 and 0 with no git call), a few at a time. A count git could not make is left out. */
async function countAheadBehind(git: Git, folder: string, refs: string): Promise<Map<string, { ahead: number; behind: number }>> {
  const shas = new Map(lines(refs).map((line) => line.split(' ') as [string, string]));
  const counts = new Map<string, { ahead: number; behind: number }>();
  const differing: string[] = [];
  for (const [ref, sha] of shas) {
    if (ref.startsWith('refs/heads/') === false) continue;
    const name = ref.slice('refs/heads/'.length);
    const remote = shas.get(`refs/remotes/origin/${name}`);
    if (remote === undefined) continue;
    if (remote === sha) counts.set(name, { ahead: 0, behind: 0 });
    else differing.push(name);
  }
  for (let from = 0; from < differing.length; from += COUNT_PARALLEL) {
    await Promise.all(
      differing.slice(from, from + COUNT_PARALLEL).map(async (name) => {
        const counted = await git.run(folder, ['rev-list', '--left-right', '--count', `refs/heads/${name}...refs/remotes/origin/${name}`]);
        const [ahead, behind] = counted.ok ? counted.out.trim().split(/\s+/).map(Number) : [];
        if (Number.isInteger(ahead) && Number.isInteger(behind)) counts.set(name, { ahead: ahead!, behind: behind! });
        else log.warn('git rev-list --left-right --count failed', { code: counted.ok ? 0 : counted.code });
      }),
    );
  }
  return counts;
}

const COUNT_PARALLEL = 8;

/** `origin/HEAD` (`symbolic-ref` printed `refs/remotes/origin/main`) when set, else `main`, else `master` when listed, else null. */
export function parseDefaultBranch(originHead: string | null, branches: { name: string }[]): string | null {
  const prefix = 'refs/remotes/origin/';
  const head = originHead?.trim() ?? '';
  if (head.startsWith(prefix) && head.length > prefix.length) return head.slice(prefix.length);
  return ['main', 'master'].find((name) => branches.some((branch) => branch.name === name || branch.name === `origin/${name}`)) ?? null;
}

const refused = () => new ChatRefused('workspace.unreadable', 'Git could not read that folder');

/** A command whose failure with exit status 1 is an answer ("not set", "detached"): the output, or null for that answer; any other failure refuses. */
function answer(result: GitResult, what: string): string | null {
  if (result.ok) return result.out.trim();
  if (result.code === 1) return null;
  log.error(`git ${what} failed`, { code: result.code });
  throw refused();
}

function mustRun(result: GitResult, what: string): string {
  if (result.ok) return result.out;
  log.error(`git ${what} failed`, { code: result.code });
  throw refused();
}

const mtimeOf = (path: string) => {
  try {
    return Math.floor(statSync(path).mtimeMs);
  } catch {
    return null;
  }
};

/** Asks git what `folder` (already checked, a real path) is. A folder git does not know as a repository answers `git: false`. */
export async function inspectFolder(git: Git, folder: string): Promise<WorkspaceInfo> {
  const plain: WorkspaceInfo = { folder, git: false, bare: false, linkedWorktree: false, repo: null, branch: null, defaultBranch: null, dirty: 0, branches: [], fetchedAt: null };
  const probe = await git.run(folder, ['rev-parse', '--is-bare-repository', '--git-dir', '--git-common-dir', '--git-path', 'FETCH_HEAD']);
  if (probe.ok === false && probe.code === 128) return plain; // "not a git repository"
  const printed = lines(mustRun(probe, 'rev-parse'));
  const [bare, gitDir, commonDir, fetchHead] = printed;
  if (fetchHead === undefined) {
    log.error('git rev-parse printed no FETCH_HEAD path', { printed: printed.length });
    throw refused();
  }
  const isBare = bare === 'true';
  const [url, branch, originHead, refs, status] = await Promise.all([
    git.run(folder, ['remote', 'get-url', 'origin']), // not `config --get`: this one applies `url.<base>.insteadOf`, as git does when it connects
    git.run(folder, ['symbolic-ref', '-q', '--short', 'HEAD']),
    git.run(folder, ['symbolic-ref', '-q', 'refs/remotes/origin/HEAD']),
    git.run(folder, ['for-each-ref', `--format=${REFS}`, 'refs/heads', 'refs/remotes/origin']),
    isBare ? Promise.resolve<GitResult>({ ok: true, out: '' }) : git.run(folder, ['--no-optional-locks', 'status', '--porcelain']),
  ]);
  const listed = mustRun(refs, 'for-each-ref');
  const counts = await countAheadBehind(git, folder, listed);
  const branches = parseBranches(listed).map((branch) => (branch.remote ? branch : { ...branch, ...counts.get(branch.name) }));
  const origin = url.ok === false && url.code === 2 ? null : answer(url, 'remote'); // `get-url` exits 2 for no origin
  return {
    folder,
    git: true,
    bare: isBare,
    linkedWorktree: resolve(folder, gitDir!) !== resolve(folder, commonDir!),
    repo: origin === null ? null : await resolveOrigin(git, origin),
    branch: answer(branch, 'symbolic-ref') || null,
    defaultBranch: parseDefaultBranch(answer(originHead, 'symbolic-ref'), branches),
    dirty: countPorcelain(mustRun(status, 'status')),
    branches,
    fetchedAt: mtimeOf(resolve(folder, fetchHead)),
  };
}

/** What a fetch may take before the host gives up on it. */
export const FETCH_TIMEOUT_MS = 60_000;

/** How long after a fetch of `origin` the host takes it as current and does not fetch again (ADR 0037). */
export const FETCH_FRESH_MS = 5 * 60_000;

/** Runs `git fetch origin --prune` in `folder` (already checked, a real path) and answers what the folder is after it; with `now`, a last fetch within `FETCH_FRESH_MS` of it is not repeated. A refusal never carries git's own words: they can hold a URL or a token. */
export async function fetchFolder(git: Git, folder: string, { signal, now }: { signal?: AbortSignal; now?: number } = {}): Promise<WorkspaceInfo> {
  if (now !== undefined) {
    // `ifStale`: a fetch within the window is not repeated, and the answer is what the folder is now
    const current = await inspectFolder(git, folder).catch(() => undefined); // a folder git cannot read goes on to the refusals below
    if (current?.fetchedAt != null && now - current.fetchedAt < FETCH_FRESH_MS) return current;
  }
  const probe = await git.run(folder, ['rev-parse', '--git-dir']);
  if (probe.ok === false && probe.code === 128) throw new ChatRefused('workspace.notGit', 'That folder is not a git repository');
  mustRun(probe, 'rev-parse');
  if (answer(await git.run(folder, ['config', '--get', 'remote.origin.url']), 'config') === null) throw new ChatRefused('workspace.noOrigin', 'That repository has no origin remote to fetch');
  const fetched = await git.run(folder, ['fetch', 'origin', '--prune'], { timeoutMs: FETCH_TIMEOUT_MS, signal });
  if (fetched.ok === false) {
    if (fetched.aborted === true) throw new ChatRefused('workspace.fetchStopped', 'The fetch was stopped'); // the person left: not a failure of git
    log.error('git fetch failed', { code: fetched.code, timedOut: fetched.timedOut === true, locked: fetched.locked === true });
    if (fetched.locked === true) throw new ChatRefused('workspace.fetchLocked', `The fetch of origin failed: ${LOCK_WORDS}`);
    throw fetched.timedOut === true ? new ChatRefused('workspace.fetchTimedOut', 'The fetch took too long and was stopped') : new ChatRefused('workspace.fetchFailed', 'The fetch of origin failed');
  }
  return inspectFolder(git, folder);
}

/**
 * Checks out `branch` (a name `inspectFolder` lists) in `folder` (already checked, a real path), so the folder follows what the person picked. A folder
 * with uncommitted changes is never switched: it refuses with the reason in words and the branch is left as it was. A remote branch is checked out as
 * a local one that tracks it, or as the local one of the same name when there is one.
 */
export async function checkout(git: Git, folder: string, branch: string): Promise<void> {
  const info = await inspectFolder(git, folder);
  if (info.git === false || info.bare) throw new ChatRefused('workspace.noWorkingFolder', 'That folder is not a git repository with a working folder, so it has no branch to check out');
  const listed = info.branches.find((candidate) => candidate.name === branch);
  if (listed === undefined) throw new ChatRefused('workspace.branchNotListed', 'That branch is not one this repository lists');
  if (info.branch === branch) return;
  if (info.dirty > 0) throw new ChatRefused('workspace.dirty', `The folder has ${info.dirty} uncommitted ${info.dirty === 1 ? 'file' : 'files'}, so its branch was not changed to ${branch}. Save the work and try again.`, { count: info.dirty, branch });
  const local = listed.remote ? branch.slice('origin/'.length) : branch;
  const twin = listed.remote && info.branches.some((candidate) => candidate.remote === false && candidate.name === local);
  const switched = await git.run(folder, listed.remote && twin === false ? ['switch', '--track', branch] : ['switch', local]);
  if (switched.ok === false) {
    log.error('git switch failed', { code: switched.code, timedOut: switched.timedOut === true });
    throw new ChatRefused('workspace.checkoutFailed', `Git could not check out ${branch}`, { branch });
  }
}
