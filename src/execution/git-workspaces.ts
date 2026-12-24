import { execFile } from 'node:child_process';
import { existsSync } from 'node:fs';
import { mkdir, mkdtemp, realpath, rm, rmdir } from 'node:fs/promises';
import { tmpdir } from 'node:os';
import { basename, dirname, join } from 'node:path';
import { promisify } from 'node:util';
import type { EnginePlaces } from '../config/places.ts';
import { notAProject } from '../config/load.ts';
import { repoNamePattern } from '../config/schema.ts';
import type { GitHubProfile } from '../integrations/github.ts';
import { slugPattern } from '../config/extra-reviewer-key.ts';
import { LOCK_WORDS, realSleep, retryOnLock, type Sleep } from './git-lock.ts';
import { BranchInProjectFolder, type Workspaces } from './workspaces.ts';

const execFileAsync = promisify(execFile);

/** The environment that makes git send `token` as the HTTPS credential: in the environment, never in argv, a file or a log. */
export const tokenEnv = (token: string): NodeJS.ProcessEnv => ({
  GIT_CONFIG_COUNT: '1',
  GIT_CONFIG_KEY_0: 'http.extraHeader',
  GIT_CONFIG_VALUE_0: `Authorization: Basic ${Buffer.from(`x-access-token:${token}`).toString('base64')}`,
});

export interface GitWorkspacesOptions {
  /** The engine's places: reviewer checkouts go to `<reviews>/<name>/<epic>`, an epic's worktree to `<worktrees>/epic-<epic>/<name>`. */
  places: Pick<EnginePlaces, 'reviews' | 'worktrees'>;
  /** The folder of the clone of a repository, which is the project's (`projectClone`); undefined when the repository has no project. The engine never clones on its own. */
  clonePath: (repo: string) => string | undefined;
  /** Token for git over HTTPS as the author's profile, minted per command and never stored. Absent: no credentials (local remotes). */
  token?: (repo: string) => Promise<string>;
  /** What the reviewer checks out for a PR; defaults to GitHub's `refs/pull/<pr>/head`. */
  reviewRef?: (pr: number) => string;
  /** Per git command; the process is killed when it passes. */
  timeoutMs?: number;
  /** The wait before a fetch or a worktree prune is tried again after a lock held by another git process; tests give their own. */
  sleep?: Sleep;
}

const defaultRemoteUrl = (repo: string) => `https://github.com/${repo}.git`;

async function git(args: string[], opts: { cwd?: string; env?: NodeJS.ProcessEnv; timeoutMs?: number } = {}) {
  try {
    const { stdout } = await execFileAsync('git', args, {
      cwd: opts.cwd,
      env: { ...process.env, GIT_TERMINAL_PROMPT: '0', ...opts.env },
      timeout: opts.timeoutMs,
      maxBuffer: 16 * 1024 * 1024,
      encoding: 'utf8',
    });
    return stdout.trim();
  } catch (error) {
    // execFile's own message repeats the argv; the credentials only travel in the environment, which it never prints.
    const failed = error as { stderr?: string; message: string };
    throw new Error(`git ${args[0]} failed: ${(failed.stderr || failed.message).trim().slice(0, 500)}`);
  }
}

/**
 * Token of a GitHub profile. Forge picks the App installation from the `origin` of the cwd, so it runs in a
 * throwaway repo pointing at the target: that works before the clone exists, too.
 */
export function profileToken(profile: GitHubProfile, remoteUrl: (repo: string) => string = defaultRemoteUrl): (repo: string) => Promise<string> {
  return async (repo) => {
    if (profile.kind === 'gh') return (await execFileAsync('gh', ['auth', 'token'], { encoding: 'utf8' })).stdout.trim();
    const scratch = await mkdtemp(join(tmpdir(), 'carrier-token-'));
    try {
      await git(['init', '-q'], { cwd: scratch });
      await git(['remote', 'add', 'origin', remoteUrl(repo)], { cwd: scratch });
      return (await execFileAsync('agent-forge', ['token', '--agent', profile.agent], { cwd: scratch, encoding: 'utf8' })).stdout.trim();
    } catch (error) {
      // Never echo the child's output or argv beyond this: they are the only place a token could appear.
      throw new Error(`could not mint a token for ${profile.kind === 'forge' ? profile.agent : 'gh'}: ${(error as { stderr?: string }).stderr?.trim().slice(0, 300) ?? 'failed'}`);
    } finally {
      await rm(scratch, { recursive: true, force: true });
    }
  };
}

export class GitWorkspaces implements Workspaces {
  private readonly places: GitWorkspacesOptions['places'];
  private readonly token?: (repo: string) => Promise<string>;
  private readonly clonePath: GitWorkspacesOptions['clonePath'];
  private readonly reviewRef: (pr: number) => string;
  private readonly timeoutMs: number;
  private readonly sleep: Sleep;
  private readonly queues = new Map<string, Promise<unknown>>();

  constructor(options: GitWorkspacesOptions) {
    this.places = options.places;
    this.token = options.token;
    this.clonePath = options.clonePath;
    this.reviewRef = options.reviewRef ?? ((pr) => `refs/pull/${pr}/head`);
    this.timeoutMs = options.timeoutMs ?? 10 * 60_000;
    this.sleep = options.sleep ?? realSleep;
  }

  /** `git` for a fetch or a worktree prune: another process (the sessions service, the person) may hold a `.lock` of the same clone, so one that fails for it is tried once more after a short wait, and says why if it fails again. */
  private async retried(args: string[], opts: { cwd?: string; env?: NodeJS.ProcessEnv; timeoutMs?: number } = {}) {
    const attempt = () => git(args, opts).then((out) => ({ out }), (error: Error) => ({ error }));
    const { result, locked } = await retryOnLock(attempt, (tried) => ('error' in tried ? tried.error.message : undefined), this.sleep);
    if ('error' in result) throw locked ? new Error(`git ${args[0]} failed: ${LOCK_WORDS}`) : result.error;
    return result.out;
  }

  /** One git operation at a time per repo: concurrent fetches and worktree adds on one clone collide on its locks. */
  private serial<T>(repo: string, work: () => Promise<T>): Promise<T> {
    const run = (this.queues.get(repo) ?? Promise.resolve()).catch(() => {}).then(work);
    this.queues.set(repo, run.catch(() => {}));
    return run;
  }

  /** Git over the network with the profile's token in the environment (not in argv, not in any config file). */
  private async remote(repo: string, args: string[], cwd?: string) {
    const env = this.token ? tokenEnv(await this.token(repo)) : {};
    const opts = { cwd, env, timeoutMs: this.timeoutMs };
    return args[0] === 'fetch' ? this.retried(args, opts) : git(args, opts);
  }

  /** Fetches in the project's clone, which is only fetched: its branch, index and files stay as the person left them. Refuses a repo with no project. Callers hold the repo's queue. */
  private async ensureClone(repo: string) {
    if (!repoNamePattern.test(repo)) throw new Error(`invalid repo "${repo}", expected owner/name`);
    const path = this.clonePath(repo);
    if (path === undefined) throw new Error(`${repo} ${notAProject}`);
    if (!existsSync(join(path, '.git'))) throw new Error(`the folder of the project ${repo} (${path}) is not a git repository any more`);
    await this.remote(repo, ['fetch', '--prune', 'origin'], path);
    return path;
  }

  /** The folder of an epic's worktree: named after the repository inside one named after the epic, so two epics never share a directory. */
  private authorPath(repo: string, epic: number) {
    return join(this.places.worktrees, `epic-${epic}`, repo.split('/')[1]!);
  }

  private triagePath(repo: string, epic: number) {
    return `${this.authorPath(repo, epic)}--triage`;
  }

  /** Whether a worktree has what is nowhere else: uncommitted files, or commits of a detached HEAD on no branch. */
  private async holdsWork(path: string) {
    return (await git(['status', '--porcelain'], { cwd: path })) !== '' || (await git(['rev-list', '--count', 'HEAD', '--not', '--branches', '--remotes'], { cwd: path })) !== '0';
  }

  /** The worktree of the epic's triage as git reports it, by its real path; undefined when there is none. */
  private async triageWorktree(clone: string, repo: string, epic: number) {
    const path = this.triagePath(repo, epic);
    if (!existsSync(join(path, '.git'))) return undefined;
    const real = await realpath(path);
    return (await this.linkedWorktrees(clone)).find((w) => w.path === real)?.path;
  }

  /** A worktree at `path`, detached at the fetched default branch. Callers hold the repo's queue. */
  private async addAtDefault(repo: string, clone: string, path: string) {
    const head = /^ref: refs\/heads\/(\S+)\tHEAD$/m.exec(await this.remote(repo, ['ls-remote', '--symref', 'origin', 'HEAD'], clone))?.[1];
    if (head === undefined) throw new Error(`could not tell the default branch of ${repo}`);
    await mkdir(dirname(path), { recursive: true });
    await this.retried(['worktree', 'prune'], { cwd: clone });
    await git(['worktree', 'add', '--detach', path, `origin/${head}`], { cwd: clone });
  }

  async prepareTriage(repo: string, epic: number, { keep }: { keep: boolean }) {
    assertCount(epic, 'epic');
    return this.serial(repo, async () => {
      const clone = await this.ensureClone(repo);
      const path = this.triagePath(repo, epic);
      const there = await this.triageWorktree(clone, repo, epic);
      if (there !== undefined) {
        if (keep) return path;
        await git(['worktree', 'remove', '--force', there], { cwd: clone });
      }
      await this.addAtDefault(repo, clone, path);
      return path;
    });
  }

  /**
   * The epic's own worktree, cut from the project's clone detached at the fetched default branch: the tree `ship` is given and drains in, so the project's
   * folder keeps its branch, index and files. One that exists (the engine restarted, or the stage is run again) is reused as it is, with the work in it.
   */
  async prepareAuthor(repo: string, epic: number) {
    assertCount(epic, 'epic');
    return this.serial(repo, async () => {
      const clone = await this.ensureClone(repo);
      // A branch the triage left checked out could not be checked out in the epic's worktree.
      const triage = await this.triageWorktree(clone, repo, epic);
      if (triage !== undefined) {
        if (await this.holdsWork(triage)) await git(['switch', '--detach'], { cwd: triage }); // its files stay, its branch is free
        else await git(['worktree', 'remove', '--force', triage], { cwd: clone });
      }
      const path = this.authorPath(repo, epic);
      // git reports real paths; the engine's folder may be reached through a link.
      if (existsSync(join(path, '.git'))) {
        const real = await realpath(path);
        if ((await this.linkedWorktrees(clone)).some((w) => w.path === real)) return path;
      }
      await this.addAtDefault(repo, clone, path);
      return path;
    });
  }

  /** The linked worktrees of the clone, as `git worktree list` says; `branch` is null for a detached one. */
  private async linkedWorktrees(clone: string) {
    const list = await git(['worktree', 'list', '--porcelain'], { cwd: clone });
    // One block per worktree: `worktree <path>`, then `branch refs/heads/<name>` unless it is detached.
    // The first is the clone itself, the person's folder: it is not a worktree an epic works in.
    return list.split('\n\n').slice(1).map((block) => {
      const lines = block.split('\n');
      const branch = lines.find((l) => l.startsWith('branch refs/heads/'));
      return { path: lines.find((l) => l.startsWith('worktree '))!.slice('worktree '.length), branch: branch ? branch.slice('branch refs/heads/'.length) : null };
    });
  }

  async exists(path: string) {
    return existsSync(path);
  }

  /** Where `branch` is checked out in a worktree of the clone; refuses, in words, a branch that the project's own folder has checked out, where an epic cannot work. */
  async findWorktree(repo: string, branch: string) {
    return this.serial(repo, async () => {
      const clone = this.clonePath(repo);
      if (clone === undefined) return null;
      const found = (await this.linkedWorktrees(clone)).find((w) => w.branch === branch)?.path;
      if (found === undefined && (await git(['branch', '--show-current'], { cwd: clone })) === branch) throw new BranchInProjectFolder(branch, clone);
      return found ?? null;
    });
  }

  /**
   * What a merged or cancelled epic leaves on the disk goes: the checkouts of its reviewers, the epic's worktree (the one the engine cut, or the one that has `branch`)
   * and its lanes, which Solve puts where the repo's solve.md says: the folders `<feature>--lane-<N>` of the epic's feature that git reports, then the epic's local branches whose tip is already on the remote. A worktree with
   * work nowhere else and a branch not on the remote are kept, and returned so the caller can say why. Only paths `git worktree list`
   * reports for this clone are removed.
   */
  async cleanUp(repo: string, epic: number, branch: string | null) {
    assertCount(epic, 'epic');
    return this.serial(repo, async () => {
      const clone = this.clonePath(repo);
      if (clone === undefined || !existsSync(join(clone, '.git'))) return { kept: [] };
      const linked = await this.linkedWorktrees(clone);
      const author = branch ? linked.find((w) => w.branch === branch)?.path : undefined;
      // Every checkout of the epic's reviewers: the mandatory one's path, and the paths beside it that are named with a slot (an extra reviewer's key, or the lead).
      // git reports real paths, and the engine's folder may be reached through a link.
      const reviewPath = this.reviewPath(repo, epic, 'reviewer');
      const reviewBase = existsSync(dirname(reviewPath)) ? join(await realpath(dirname(reviewPath)), basename(reviewPath)) : reviewPath;
      const isReview = (path: string) => path === reviewBase || (path.startsWith(`${reviewBase}--`) && this.isSlot(path.slice(reviewBase.length + 2)));
      const own = this.authorPath(repo, epic);
      const ownReal = existsSync(own) ? await realpath(own) : own;
      // `<prefix>/<feature>/epic` has its lanes in `<feature>--lane-<N>`, wherever they are.
      const feature = branch?.endsWith('/epic') ? branch.split('/').at(-2) || undefined : undefined; // `/epic` and `a//epic` name no feature
      const isLane = (path: string) => feature !== undefined && basename(path).startsWith(`${feature}--lane-`) && /^\d+$/.test(basename(path).slice(feature.length + '--lane-'.length));
      const triage = await this.triageWorktree(clone, repo, epic);
      const doomed = linked.filter((w) => isReview(w.path) || w.path === ownReal || w.path === triage || w.path === author || isLane(w.path));
      // Fetched first, so a commit is judged against the remote as it is now.
      if (branch) await this.remote(repo, ['fetch', '--prune', 'origin'], clone);
      const kept: string[] = [];
      // One already deleted by hand is only a stale entry: `prune` drops it.
      for (const { path } of doomed.filter((w) => existsSync(w.path))) {
        // A reviewer's checkout is detached at the PR's head, which is on the remote; an author or lane worktree may hold work nowhere else:
        // uncommitted files, or commits of a detached HEAD on no branch. Such a one stays, and its branch with it (it is checked out).
        if (!isReview(path)) {
          if (await this.holdsWork(path)) {
            kept.push(path);
            continue;
          }
        }
        await git(['worktree', 'remove', '--force', path], { cwd: clone });
      }
      await this.retried(['worktree', 'prune'], { cwd: clone });
      // The epic's folder goes with its worktree; one that kept a worktree is not empty and stays. Only cosmetic: a failure leaves an empty folder.
      await rmdir(dirname(own)).catch(() => {});
      if (!branch) return { kept };
      // The epic branch and, for Solve's `<prefix>/epic`, its slices under `<prefix>/`; never a wider prefix.
      const refs = branch.endsWith('/epic') ? `refs/heads/${branch.slice(0, -'epic'.length)}` : `refs/heads/${branch}`;
      const locals = (await git(['for-each-ref', '--format=%(refname:short)', refs], { cwd: clone })).split('\n').filter(Boolean);
      // A branch still checked out (in the clone, or a worktree that is not the epic's) cannot go, and is not ours to move.
      const checkedOut = new Set([await git(['branch', '--show-current'], { cwd: clone }), ...(await this.linkedWorktrees(clone)).map((w) => w.branch)]);
      for (const local of locals) {
        const pushed = (await git(['branch', '-r', '--contains', local], { cwd: clone })) !== '';
        if (pushed && !checkedOut.has(local)) await git(['branch', '-D', local], { cwd: clone });
        else kept.push(local);
      }
      return { kept };
    });
  }

  /** What names a checkout beside the mandatory reviewer's: the lead, or an extra reviewer's key, which is a slug, so it is never a path. */
  private isSlot = (slot: string) => slot === 'lead' || slugPattern.test(slot);

  /** The mandatory reviewer's checkout keeps the path it has always had; every other slot is beside it, never inside it. */
  private reviewPath(repo: string, epic: number, slot: string) {
    const path = join(this.places.reviews, repo.split('/')[1]!, String(epic));
    return slot === 'reviewer' ? path : `${path}--${slot}`;
  }

  /**
   * A checkout of a slot detached at `commit` (the PR's head when none is given), apart from the author's and from Solve's `worktrees/`; each round
   * re-points it, resets the tracked files to it and removes the untracked ones, keeping the ignored (a review does not rebuild its dependencies).
   * Returns the commit it is at. A `commit` has to be in the PR's history, which is fetched first.
   */
  async prepareReviewer(repo: string, epic: number, pr: number, options: { slot?: string; commit?: string } = {}) {
    const { slot = 'reviewer', commit } = options;
    assertCount(epic, 'epic');
    assertCount(pr, 'pr');
    if (slot !== 'reviewer' && !this.isSlot(slot)) throw new Error(`invalid slot ${slot}`);
    if (commit !== undefined && !/^[0-9a-f]{40}$/.test(commit)) throw new Error(`invalid commit ${commit}`);
    return this.serial(repo, async () => {
      const clone = await this.ensureClone(repo);
      await this.remote(repo, ['fetch', 'origin', this.reviewRef(pr)], clone);
      const sha = await git(['rev-parse', '--verify', `${commit ?? 'FETCH_HEAD'}^{commit}`], { cwd: clone });
      const path = this.reviewPath(repo, epic, slot);
      if (existsSync(join(path, '.git'))) {
        await git(['reset', '--hard', sha], { cwd: path });
        await git(['clean', '-fd'], { cwd: path });
      } else {
        await mkdir(dirname(path), { recursive: true });
        await this.retried(['worktree', 'prune'], { cwd: clone });
        await git(['worktree', 'add', '--detach', path, sha], { cwd: clone });
      }
      return { path, commit: sha };
    });
  }
}

function assertCount(value: number, name: string) {
  if (!Number.isSafeInteger(value) || value <= 0) throw new Error(`invalid ${name} ${value}`);
}
