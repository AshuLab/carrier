import { existsSync, realpathSync, statSync } from 'node:fs';
import { basename, sep } from 'node:path';
import { createScopedLogger } from '@ashulab/universal-logger';
import { carrierHome, enginePlacesOf } from '../config/places.ts';
import type { Clock } from '../orchestration/clock.ts';
import type { CodedText } from '../orchestration/text-params.ts';
import type { RunningEpics } from './engine-epics.ts';
import { checkFolder } from './folder.ts';
import type { Git } from './git.ts';
import { worktreesDir } from './names.ts';
import type { HeadPullRequest, PullRequests, PullRequestState } from './pull-requests.ts';
import { ChatRefused } from './runner.ts';
import { hiddenIn, listWorktrees, parseCount, REMOVE_TIMEOUT_MS } from './worktree.ts';
import { checkout, countPorcelain, fetchFolder, resolveOrigin } from './workspace.ts';

const log = createScopedLogger('sessions');

export type RefCategory = 'sessions' | 'epics' | 'other';
export const refCategories: RefCategory[] = ['sessions', 'epics', 'other'];

/**
 * One thing of a project's repository that can be removed: the main clone's branch, a linked worktree, a local branch with no worktree, or a branch only origin has.
 * `id` is what the other requests name it by, and they resolve it against a fresh listing, so a client can only ever name what git lists.
 */
export type ProjectRef = {
  id: string;
  where: 'main' | 'worktree' | 'branch' | 'origin';
  category: RefCategory;
  /** The epic it belongs to, in the category `epics` only. */
  feature: string | null;
  path: string | null;
  /** Null for a detached worktree. */
  branch: string | null;
  sha: string;
  /** The commit of `origin/<branch>`, null when origin has no such branch. */
  origin: string | null;
  isDefault: boolean;
  session: { id: string; title: string | null } | null;
  /** The branch is the one its session comes back on: a session whose branch is deleted cannot be opened again. */
  sessionBranch: boolean;
  /** A session works in it now. */
  open: boolean;
  /** An epic that is running uses it: nothing removes it. */
  locked: boolean;
  /** ms since epoch: the session's last activity, else the folder's or the last commit's. */
  at: number;
};

export type RefVerdict = 'inUse' | 'unsaved' | 'inReview' | 'safe' | 'prClosed' | 'pushed' | 'unchecked';

export type CheckedRef = ProjectRef & {
  verdict: RefVerdict;
  /** Uncommitted files. */
  dirty: number;
  /** Work `git status` does not show (a submodule, a hidden change, a detached commit). */
  hidden: boolean;
  /** Commits that would be lost with it: no other branch, tag or remote branch holds them. */
  onlyHere: number;
  /** The `.env` files git ignores in the folder, which go with it. */
  env: string[];
  /** Git could not read it, so nothing is known about what it holds: it is not removed. */
  unread: boolean;
  pullRequest: { number: number; url: string; state: PullRequestState } | null;
};

export type ProjectRefsReply = {
  defaultBranch: string | null;
  main: ProjectRef;
  /** Per category: the folders of its worktrees and how many branches with none. */
  counts: Record<RefCategory, { worktrees: string[]; branches: number }>;
  /** Per category, what the query matches. Without a query, everything. */
  matches: Record<RefCategory, number>;
  /** The first `limit` of the scope that match; without a scope, the worktrees only. */
  refs: ProjectRef[];
  total: number;
  /** Every match of the scope that several-at-once may remove, shown or not. */
  pickable: string[];
};

/** One removal as the person accepted it: what was on screen, so anything that changed since refuses. */
export type RefRemoval = {
  id: string;
  sha: string;
  /** Uncommitted files accepted as lost. */
  dirty?: number;
  /** Work `status` does not show accepted as lost. */
  hidden?: boolean;
  /** A worktree's branch goes too. */
  branch?: boolean;
  /** The commit origin's branch must still be at to be deleted there too. */
  origin?: string;
  /** The open session that works in it is stopped first. */
  stop?: boolean;
  /** Refuse unless it is still safe to remove. */
  safeOnly?: boolean;
};

export type RefRemoved = { id: string; error: CodedText | null };

export type RefsDeps = {
  git: Git;
  pulls: PullRequests;
  clock: Clock;
  /** The sessions that work in a worktree of their own. */
  worktreeSessions: () => { id: string; title: string | null; path: string; branch: string; lastActiveAt: number }[];
  /** The folder of every session that works, or is about to, now. */
  openSessions: () => { id: string; folder: string }[];
  runningEpics: () => Promise<RunningEpics>;
  stop: (sessionId: string) => Promise<void>;
  /** Runs `work` while those sessions wait to open their folders. */
  holding: <T>(sessionIds: string[], work: () => Promise<T>) => Promise<T>;
};

const real = (path: string) => (existsSync(path) ? realpathSync(path) : path);
const within = (path: string, root: string) => path === root || path.startsWith(root + sep);
/** `<prefix>/<feature>/<rest>` cut to `<prefix>/<feature>`. */
const stem = (branch: string) => /^([^/]+\/[^/]+)\/./.exec(branch)?.[1];
const isEnv = (path: string) => /(^\.env(\..+)?|\.env)$/.test(basename(path));
/** The branches GitHub is asked about in one request. */
const HEADS_PER_REQUEST = 40;
/** shortcut: how many branches not in the default one "Finished work" asks GitHub about; page it when a repo squash-merges more than this and keeps the branches. */
const FINISHED_LOOKUPS = 200;

export function createProjectRefs({ git, pulls, clock, worktreeSessions, openSessions, runningEpics, stop, holding }: RefsDeps) {
  /** The repositories whose last fetch failed: nothing in them is called safe until one works. */
  const stale = new Set<string>();

  const read = async (folder: string, args: string[]) => {
    const result = await git.run(folder, args);
    if (result.ok === false) {
      log.error('git could not read a repository to list what can be removed', { command: args[0], code: result.code, timedOut: result.timedOut === true });
      throw new ChatRefused('worktree.listFailed', 'Git could not list the worktrees of this folder');
    }
    return result.out;
  };

  /** Everything the repository of `folder` holds, by a handful of git commands whatever its size. */
  async function inventory(folder: string) {
    const base = checkFolder(folder, carrierHome());
    const [mainEntry, ...linked] = await listWorktrees(git, base);
    const [refsOut, remoteHead, epics] = await Promise.all([
      read(base, ['for-each-ref', '--format=%(refname)%09%(objectname)%09%(committerdate:unix)', 'refs/heads', 'refs/remotes/origin']),
      git.run(base, ['symbolic-ref', '-q', 'refs/remotes/origin/HEAD']),
      runningEpics(),
    ]);
    const local = new Map<string, { sha: string; at: number }>();
    const remote = new Map<string, { sha: string; at: number }>();
    for (const line of refsOut.split('\n')) {
      const [name, sha, seconds] = line.split('\t');
      if (name === undefined || sha === undefined) continue;
      const entry = { sha, at: Number(seconds) * 1000 };
      if (name.startsWith('refs/heads/')) local.set(name.slice('refs/heads/'.length), entry);
      else if (name !== 'refs/remotes/origin/HEAD') remote.set(name.slice('refs/remotes/origin/'.length), entry);
    }
    const pointed = remoteHead.ok ? remoteHead.out.trim().replace('refs/remotes/origin/', '') : '';
    const defaultBranch = remote.has(pointed) ? pointed : null;
    // the branches the default one already holds, in one command
    const contained = new Set(defaultBranch === null ? [] : (await read(base, ['for-each-ref', `--merged=refs/remotes/origin/${defaultBranch}`, '--format=%(refname)', 'refs/heads', 'refs/remotes/origin'])).split('\n'));

    const engine = enginePlacesOf(carrierHome());
    const engineRoots = [real(engine.worktrees), real(engine.reviews)];
    const sessionsRoot = real(worktreesDir());
    const rows = worktreeSessions();
    const rowByPath = new Map(rows.map((row) => [real(row.path), row]));
    const rowByBranch = new Map(rows.map((row) => [row.branch, row]));
    const open = openSessions().map(({ id, folder }) => ({ id, folder: real(folder) }));
    const features = new Set([...local.keys(), ...remote.keys()].flatMap((name) => (name.endsWith('/epic') ? [stem(name)!] : [])).filter(Boolean));
    const featureOf = (branch: string | null) => {
      const found = branch === null ? undefined : stem(branch);
      return found !== undefined && features.has(found) ? found.split('/')[1]! : null;
    };

    // what a running epic uses: its worktrees, and every branch of its feature
    const paths = linked.map(({ path }) => path);
    const epicOfPath = (path: string) => /[/\\](?:epic-|reviews[/\\][^/\\]+[/\\])(\d+)(?:--[^/\\]*)?(?:[/\\]|$)/.exec(path)?.[1];
    const running = epics === 'unknown' ? new Set<string>() : new Set(epics.map((epic) => String(epic.issue)));
    const lockedPaths = new Set(paths.filter((path) => engineRoots.some((root) => within(real(path), root)) && (epics === 'unknown' || running.has(epicOfPath(real(path)) ?? ''))));
    const lockedStems = new Set(
      [...linked.filter(({ path }) => lockedPaths.has(path)).map(({ branch }) => branch), ...(epics === 'unknown' ? [] : epics.map((epic) => epic.branch))].flatMap((branch) => (branch === null ? [] : (stem(branch) ?? []))),
    );
    const lockedBranch = (branch: string | null) => branch !== null && (lockedStems.has(stem(branch) ?? '') || (epics === 'unknown' && featureOf(branch) !== null));

    const categoryOf = (path: string | null, branch: string | null, session: boolean): { category: RefCategory; feature: string | null } => {
      if (path !== null && engineRoots.some((root) => within(path, root))) return { category: 'epics', feature: featureOf(branch) ?? `#${epicOfPath(path) ?? '?'}` };
      if (session || (path !== null && within(path, sessionsRoot)) || branch?.startsWith('carrier/')) return { category: 'sessions', feature: null };
      const feature = featureOf(branch);
      return feature === null ? { category: 'other', feature } : { category: 'epics', feature };
    };
    const originOf = (branch: string | null) => (branch === null ? null : (remote.get(branch)?.sha ?? null));
    const head = (branch: string | null, listed: string) => (branch === null ? listed : (local.get(branch)?.sha ?? listed));

    const worktreeRef = (where: 'main' | 'worktree', path: string, branch: string | null, listed: string): ProjectRef => {
      const resolved = real(path);
      const row = where === 'main' ? undefined : rowByPath.get(resolved);
      // the main clone holds the whole project: only a session in it, not in a worktree nested under it, works in it
      const open_ = open.some(({ id, folder }) => id === row?.id || (where === 'main' ? folder === resolved : within(folder, resolved)));
      return {
        id: where === 'main' ? 'main' : `w:${path}`,
        where,
        ...categoryOf(where === 'main' ? null : resolved, branch, row !== undefined),
        path,
        branch,
        sha: head(branch, listed),
        origin: originOf(branch),
        isDefault: branch !== null && branch === defaultBranch,
        session: row === undefined ? null : { id: row.id, title: row.title },
        sessionBranch: row !== undefined && row.branch === branch,
        open: open_,
        locked: lockedPaths.has(path) || lockedBranch(branch),
        at: row?.lastActiveAt ?? (existsSync(path) ? statSync(path).mtimeMs : 0),
      };
    };
    const branchRef = (where: 'branch' | 'origin', branch: string, { sha, at }: { sha: string; at: number }): ProjectRef => {
      const row = where === 'branch' ? rowByBranch.get(branch) : undefined;
      return {
        id: `${where === 'branch' ? 'b' : 'o'}:${branch}`,
        where,
        ...categoryOf(null, branch, row !== undefined),
        path: null,
        branch,
        sha,
        origin: originOf(branch),
        isDefault: branch === defaultBranch,
        session: row === undefined ? null : { id: row.id, title: row.title },
        sessionBranch: row !== undefined,
        open: false,
        locked: lockedBranch(branch),
        at,
      };
    };

    const main = worktreeRef('main', base, mainEntry?.branch ?? null, mainEntry?.head ?? '');
    const checkedOut = new Set([mainEntry, ...linked].flatMap((entry) => entry?.branch ?? []));
    const newest = (a: ProjectRef, b: ProjectRef) => b.at - a.at;
    const refs = [
      ...linked.filter(({ path }) => existsSync(path)).map(({ path, branch, head }) => worktreeRef('worktree', path, branch, head ?? '')).sort(newest),
      ...[
        ...[...local].filter(([name]) => checkedOut.has(name) === false).map(([name, entry]) => branchRef('branch', name, entry)),
        ...[...remote].filter(([name]) => local.has(name) === false && name !== defaultBranch && checkedOut.has(name) === false).map(([name, entry]) => branchRef('origin', name, entry)),
      ].sort(newest),
    ];
    const isContained = (ref: ProjectRef) => ref.branch !== null && contained.has(ref.where === 'origin' ? `refs/remotes/origin/${ref.branch}` : `refs/heads/${ref.branch}`);
    return { base, defaultBranch, main, refs, isContained };
  }

  type Inventory = Awaited<ReturnType<typeof inventory>>;

  const pickable = (ref: ProjectRef) => ref.locked === false && ref.open === false && ref.isDefault === false && ref.where !== 'origin';

  /** Fetches origin unless a fetch is recent, so what is called safe is so against what origin has; a fetch that fails marks the repository stale. */
  async function freshen(base: string, refetch = false) {
    try {
      await fetchFolder(git, base, refetch || stale.has(base) ? {} : { now: clock.now() });
      stale.delete(base);
    } catch (error) {
      if (error instanceof ChatRefused === false) throw error;
      // with no origin nothing is in its default branch, so nothing there is called safe anyway
      if (error.code !== 'workspace.noOrigin') stale.add(base);
    }
  }

  /** The pull request of each branch; null when the repository is on GitHub and GitHub did not answer. */
  async function headsOf(base: string, branches: string[]): Promise<Map<string, HeadPullRequest> | null> {
    const found = new Map<string, HeadPullRequest>();
    if (branches.length === 0) return found;
    const url = await git.run(base, ['config', '--get', 'remote.origin.url']);
    const origin = url.ok ? await resolveOrigin(git, url.out.trim()) : null;
    if (origin === null) return found;
    for (let from = 0; from < branches.length; from += HEADS_PER_REQUEST) {
      const answered = await pulls.heads(`${origin.owner}/${origin.name}`, branches.slice(from, from + HEADS_PER_REQUEST));
      if (answered === null) return null;
      for (const [branch, pull] of answered) found.set(branch, pull);
    }
    return found;
  }

  const inDefault = async ({ base, defaultBranch }: Inventory, sha: string) => {
    if (defaultBranch === null) return false;
    const result = await git.run(base, ['merge-base', '--is-ancestor', sha, `refs/remotes/origin/${defaultBranch}`]);
    if (result.ok) return true;
    if (result.code === 1) return false;
    throw new ChatRefused('worktree.unreadable', 'Git could not read the worktree of a session');
  };

  /** What the removal of `ref` would lose and whether it is safe. Never throws for what git cannot read: that is `unchecked`. */
  async function check(found: Inventory, ref: ProjectRef, heads: Map<string, HeadPullRequest> | null): Promise<CheckedRef> {
    const pull = ref.branch === null || ref.isDefault ? undefined : heads?.get(ref.branch);
    // a pull request closed or merged at another commit is an older branch of the same name
    const current = pull !== undefined && (pull.state === 'open' || pull.state === 'draft' || pull.head === ref.sha) ? pull : undefined;
    const pullRequest = current === undefined ? null : { number: current.number, url: current.url, state: current.state };
    const result: CheckedRef = { ...ref, verdict: 'unchecked', dirty: 0, hidden: false, onlyHere: 0, env: [], unread: false, pullRequest };
    try {
      const folder = ref.path ?? found.base;
      if (ref.path !== null) {
        const [status, ignored] = await Promise.all([
          read(folder, ['--no-optional-locks', 'status', '--porcelain', '--untracked-files=normal']),
          // `--directory` names an ignored folder (node_modules) without walking into it
          read(folder, ['ls-files', '--others', '--ignored', '--exclude-standard', '--directory', '-z']),
        ]);
        result.dirty = countPorcelain(status);
        result.env = ignored.split('\0').filter((path) => path !== '' && isEnv(path)).slice(0, 10);
        if (ref.where === 'worktree') result.hidden = (await hiddenIn(git, ref.path, ref.branch)) !== null;
      }
      // a branch the default one holds loses no commit, and says so with no git run of its own
      const contained = (ref.path === null && found.isContained(ref)) || (await inDefault(found, ref.sha));
      if (contained === false) {
        const others = ref.where === 'origin' ? ['--branches', `--exclude=origin/${ref.branch}`, '--remotes'] : [...(ref.branch === null ? [] : [`--exclude=${ref.branch}`]), '--branches', '--remotes'];
        result.onlyHere = parseCount(await read(found.base, ['rev-list', '--count', ref.sha, '--not', ...others, '--tags']));
      }
      const merged = pullRequest?.state === 'merged';
      if (ref.open || ref.locked) result.verdict = 'inUse';
      else if (result.dirty > 0 || result.hidden) result.verdict = 'unsaved';
      else if (pullRequest?.state === 'open' || pullRequest?.state === 'draft') result.verdict = 'inReview';
      else if (contained || merged) result.verdict = stale.has(found.base) ? 'unchecked' : 'safe';
      else if (heads === null) result.verdict = 'unchecked';
      else if (result.onlyHere > 0) result.verdict = 'unsaved';
      else result.verdict = pullRequest?.state === 'closed' ? 'prClosed' : 'pushed';
    } catch (error) {
      if (error instanceof ChatRefused === false) log.error('could not check what a removal would lose', error);
      result.unread = true;
    }
    return result;
  }

  async function checkAll(found: Inventory, refs: ProjectRef[]) {
    const heads = await headsOf(found.base, [...new Set(refs.flatMap((ref) => (ref.branch === null || ref.isDefault ? [] : [ref.branch])))]);
    const checked: CheckedRef[] = [];
    // one after another: each reads a few git processes of one repository
    for (const ref of refs) checked.push(await check(found, ref, heads));
    return checked;
  }

  const deleteLocal = async (base: string, branch: string, sha: string) => {
    const deleted = await git.run(base, ['update-ref', '-d', `refs/heads/${branch}`, sha]);
    if (deleted.ok === false) {
      log.error('git could not delete a branch', { code: deleted.code });
      return false;
    }
    await git.run(base, ['config', '--remove-section', `branch.${branch}`]); // none is an answer
    return true;
  };

  const deleteOrigin = async (base: string, branch: string, sha: string) => {
    const pushed = await git.run(base, ['push', `--force-with-lease=refs/heads/${branch}:${sha}`, 'origin', `:refs/heads/${branch}`], { timeoutMs: 60_000 });
    if (pushed.ok) return;
    log.error('git could not delete a branch on origin', { code: pushed.code, timedOut: pushed.timedOut === true });
    throw new ChatRefused('worktree.originNotDeleted', 'Git could not delete the branch on origin, so nothing was removed');
  };

  const changed = () => new ChatRefused('worktree.changed', 'It changed since you looked; check it again');

  /** Removes one, or throws why not. Everything is checked again just before git is asked. */
  async function removeOne(found: Inventory, ref: ProjectRef, asked: RefRemoval) {
    if (ref.locked) throw new ChatRefused('worktree.epicRunning', 'Its epic is running: cancel the epic first');
    if (ref.sha !== asked.sha) throw changed();
    const current = ref.path === null && asked.safeOnly !== true ? undefined : (await checkAll(found, [ref]))[0]!;
    if (asked.safeOnly === true && current!.verdict !== 'safe') throw changed();
    if (current?.unread === true) throw new ChatRefused('worktree.unreadable', 'Git could not read the worktree of a session');
    if (ref.where === 'origin') return deleteOrigin(found.base, ref.branch!, ref.sha);
    /** Whether the branch itself goes: always for a branch and the main clone's, for a worktree only when asked. */
    const branch = ref.branch !== null && (ref.where !== 'worktree' || asked.branch === true) ? ref.branch : null;
    if (ref.where === 'main') {
      if (ref.open) throw new ChatRefused('worktree.sessionOpen', 'Its session is open');
      if (branch === null || ref.isDefault || found.defaultBranch === null) throw new ChatRefused('worktree.defaultBranch', 'The default branch cannot be deleted here');
      // git would refuse to switch, and by then origin's branch would be gone
      if (current!.dirty > 0) throw new ChatRefused('workspace.dirty', `The folder has ${current!.dirty} uncommitted ${current!.dirty === 1 ? 'file' : 'files'}, so its branch was not changed to ${found.defaultBranch}. Save the work and try again.`, { count: current!.dirty, branch: found.defaultBranch });
    } else if (ref.where === 'worktree' && (current!.dirty > (asked.dirty ?? 0) || (current!.hidden && asked.hidden !== true))) throw changed();
    // origin first: when it refuses, nothing on this machine was touched
    if (branch !== null && asked.origin !== undefined) {
      if (ref.isDefault) throw new ChatRefused('worktree.defaultBranch', 'The default branch cannot be deleted here');
      await deleteOrigin(found.base, branch, asked.origin);
    }
    if (ref.where === 'main') {
      const local = await git.run(found.base, ['rev-parse', '--verify', '--quiet', `refs/heads/${found.defaultBranch}`]);
      await checkout(git, found.base, local.ok ? found.defaultBranch! : `origin/${found.defaultBranch}`);
    } else if (ref.where === 'worktree') {
      const removed = await git.run(found.base, ['worktree', 'remove', '--force', ref.path!], { timeoutMs: REMOVE_TIMEOUT_MS });
      if (removed.ok === false) {
        log.error('git could not remove a worktree folder', { code: removed.code, timedOut: removed.timedOut === true });
        throw new ChatRefused('worktree.clearFailed', 'Git could not remove the worktree folder');
      }
      log.info('removed a worktree folder by request', { branch: ref.branch, withBranch: branch !== null });
    }
    if (branch === null || (ref.where === 'worktree' && ref.isDefault)) return;
    if ((await deleteLocal(found.base, branch, ref.sha)) === false) {
      throw ref.where === 'branch' ? new ChatRefused('worktree.branchNotDeleted', 'Git could not delete the branch') : new ChatRefused('worktree.branchKept', 'It was removed, but git could not delete the branch');
    }
  }

  const failure = (error: unknown): CodedText => {
    if (error instanceof ChatRefused) return { code: error.code, text: error.message, params: error.params };
    log.error('a removal failed', error);
    return { code: 'request.internal', text: 'internal error', params: {} };
  };

  return {
    async list({ folder, scope, query, limit = 20 }: { folder: string; scope?: RefCategory; query?: string; limit?: number }): Promise<ProjectRefsReply> {
      const { defaultBranch, main, refs } = await inventory(folder);
      const wanted = query?.trim().toLowerCase() ?? '';
      const matching = refs.filter((ref) => [ref.branch, ref.feature, ref.session?.title].some((word) => word?.toLowerCase().includes(wanted) === true) || wanted === '');
      const counts = Object.fromEntries(refCategories.map((category) => {
        const own = refs.filter((ref) => ref.category === category);
        const trees = own.filter((ref) => ref.where === 'worktree');
        return [category, { worktrees: trees.map((ref) => ref.path!), branches: own.length - trees.length }];
      })) as ProjectRefsReply['counts'];
      const matches = Object.fromEntries(refCategories.map((category) => [category, matching.filter((ref) => ref.category === category).length])) as ProjectRefsReply['matches'];
      let scoped = scope === undefined ? matching.filter((ref) => ref.where === 'worktree') : matching.filter((ref) => ref.category === scope);
      // one epic's together, so a page does not split them
      if (scope === 'epics') scoped = scoped.toSorted((a, b) => (a.feature ?? '').localeCompare(b.feature ?? ''));
      return { defaultBranch, main, counts, matches, refs: scoped.slice(0, limit), total: scoped.length, pickable: scope === undefined ? [] : scoped.filter(pickable).map((ref) => ref.id) };
    },

    /** What each one asked would lose, and whether it is safe. An id git no longer lists is left out. */
    async check({ folder, ids, refetch }: { folder: string; ids: string[]; refetch?: boolean }): Promise<{ refs: CheckedRef[] }> {
      await freshen(checkFolder(folder, carrierHome()), refetch);
      const found = await inventory(folder);
      const byId = new Map([found.main, ...found.refs].map((ref) => [ref.id, ref]));
      return { refs: await checkAll(found, ids.flatMap((id) => byId.get(id) ?? [])) };
    },

    /** The ones of a project, or of one category, that Clean up removes: safe, on this machine, and not the branch a session comes back on. */
    async finished({ folder, scope }: { folder: string; scope?: RefCategory }): Promise<{ refs: CheckedRef[] }> {
      await freshen(checkFolder(folder, carrierHome()));
      const found = await inventory(folder);
      const open = found.refs.filter((ref) => pickable(ref) && (scope === undefined || ref.category === scope) && (ref.where === 'worktree' || ref.sessionBranch === false));
      const inside: ProjectRef[] = [];
      const outside: ProjectRef[] = [];
      for (const ref of open) {
        if (ref.branch === null) continue;
        (found.isContained(ref) || (ref.where === 'worktree' && (await inDefault(found, ref.sha))) ? inside : outside).push(ref);
      }
      const asked = outside.slice(0, FINISHED_LOOKUPS);
      const heads = await headsOf(found.base, asked.map((ref) => ref.branch!));
      const merged = asked.filter((ref) => {
        const pull = heads?.get(ref.branch!);
        return pull?.state === 'merged' && pull.head === ref.sha;
      });
      return { refs: (await checkAll(found, [...inside, ...merged])).filter((ref) => ref.verdict === 'safe') };
    },

    /** Removes each one asked, and says why for each one it did not. Plain local branches go in one git command. */
    async remove({ folder, items }: { folder: string; items: RefRemoval[] }): Promise<{ results: RefRemoved[] }> {
      const base = checkFolder(folder, carrierHome());
      if (items.some((item) => item.safeOnly === true)) await freshen(base);
      let found = await inventory(folder);
      const byId = () => new Map([found.main, ...found.refs].map((ref) => [ref.id, ref]));
      let refs = byId();
      const errors = new Map<string, CodedText>();

      // every branch that needs nothing but its own deletion, in one transaction; when it fails they go one by one below
      const grouped = items.flatMap((item) => {
        const ref = refs.get(item.id);
        const plain = ref?.where === 'branch' && ref.locked === false && ref.sha === item.sha && item.origin === undefined && (item.safeOnly !== true || (found.isContained(ref) && stale.has(base) === false));
        return plain ? [ref] : [];
      });
      let done = new Set<string>();
      if (grouped.length > 1) {
        const deleted = await git.run(base, ['update-ref', '--stdin'], { input: grouped.map((ref) => `delete refs/heads/${ref.branch} ${ref.sha}\n`).join('') });
        if (deleted.ok) {
          done = new Set(grouped.map((ref) => ref.id));
          for (const ref of grouped) await git.run(base, ['config', '--remove-section', `branch.${ref.branch}`]);
          log.info('deleted branches by request', { count: grouped.length });
        }
      }

      let moved = false;
      for (const item of items) {
        if (done.has(item.id)) continue;
        // a removal changes what git lists (a freed branch, the main clone's)
        if (moved) {
          found = await inventory(folder);
          refs = byId();
          moved = false;
        }
        try {
          let ref = refs.get(item.id);
          if (ref === undefined) throw new ChatRefused('worktree.unknown', 'That is not a worktree of this project');
          const inside = ref.path === null ? [] : openSessions().filter((session) => session.id === ref!.session?.id || (ref!.where === 'worktree' && within(real(session.folder), real(ref!.path!))));
          if (inside.length > 0 && ref.where === 'worktree') {
            if (item.stop !== true) throw new ChatRefused('worktree.sessionOpen', 'Its session is open');
            for (const session of inside) await stop(session.id);
            found = await inventory(folder);
            refs = byId();
            ref = refs.get(item.id);
            if (ref === undefined) throw changed();
            if (ref.open) throw new ChatRefused('worktree.sessionOpen', 'Its session is open');
          }
          const target = ref;
          await holding(target.session === null ? [] : [target.session.id], () => removeOne(found, target, item));
        } catch (error) {
          errors.set(item.id, failure(error));
        }
        moved = true;
      }
      return { results: items.map(({ id }) => ({ id, error: errors.get(id) ?? null })) };
    },
  };
}
