import { execFileSync } from 'node:child_process';
import { existsSync, mkdirSync, mkdtempSync, readFileSync, readdirSync, realpathSync, rmSync, writeFileSync } from 'node:fs';
import { tmpdir } from 'node:os';
import { join } from 'node:path';
import { afterEach, beforeEach, describe, expect, test } from 'vitest';
import { GitWorkspaces, profileToken, tokenEnv } from './git-workspaces.ts';
import { BranchInProjectFolder } from './workspaces.ts';
import { enginePlacesOf } from '../config/places.ts';

const git = (cwd: string, ...args: string[]) =>
  execFileSync('git', args, {
    cwd,
    encoding: 'utf8',
    env: { ...process.env, GIT_AUTHOR_NAME: 't', GIT_AUTHOR_EMAIL: 't@t', GIT_COMMITTER_NAME: 't', GIT_COMMITTER_EMAIL: 't@t' },
  }).trim();

const repo = 'AshuLab/demo';
let tmp: string;
let root: string;
let bare: string;
let work: string;
let project: string; // the person's folder of the repo: the clone the engine uses, which it only fetches

// A local bare remote stands in for GitHub: `refs/pull/<n>/head` is how GitHub exposes a PR's head.
const commit = (name: string) => {
  writeFileSync(join(work, name), name);
  git(work, 'add', '.');
  git(work, 'commit', '-qm', name);
  return git(work, 'rev-parse', 'HEAD');
};
const openPr = (pr: number, sha: string) => git(work, 'push', '-qf', 'origin', `${sha}:refs/pull/${pr}/head`);

beforeEach(() => {
  tmp = realpathSync(mkdtempSync(join(tmpdir(), 'carrier-ws-')));
  root = join(tmp, 'root');
  bare = join(tmp, 'remote.git');
  work = join(tmp, 'work');
  git(tmp, 'init', '-q', '--bare', '-b', 'main', bare);
  git(tmp, 'clone', '-q', bare, work);
  commit('one');
  git(work, 'push', '-q', 'origin', 'HEAD:main');
  project = join(tmp, 'project');
  git(tmp, 'clone', '-q', bare, project);
});
afterEach(() => rmSync(tmp, { recursive: true, force: true }));

const clonePath = (name: string) => (name === repo ? project : undefined);
const workspaces = (token?: () => Promise<string>) => new GitWorkspaces({ places: enginePlacesOf(root), clonePath, token });

describe('GitWorkspaces against a local bare remote', () => {
  test('prepareAuthor cuts a worktree detached at the fetched default branch in the epic\'s own folder, makes nothing under the engine\'s repos folder, and reuses it', async () => {
    const ws = workspaces();
    const path = await ws.prepareAuthor(repo, 3);
    expect(path).toBe(join(root, 'engine', 'worktrees', 'epic-3', 'demo'));
    expect(existsSync(join(root, 'engine', 'repos'))).toBe(false);
    expect(git(path, 'rev-parse', 'HEAD')).toBe(git(work, 'rev-parse', 'HEAD'));
    expect(git(path, 'branch', '--show-current')).toBe(''); // detached
    expect(git(project, 'worktree', 'list')).toContain(path);

    // The default branch moves: the project's folder is only fetched, and a new epic starts at the new head.
    const next = commit('two');
    git(work, 'push', '-q', 'origin', 'HEAD:main');
    const second = await ws.prepareAuthor(repo, 4);
    expect(second).toBe(join(root, 'engine', 'worktrees', 'epic-4', 'demo'));
    expect(git(second, 'rev-parse', 'HEAD')).toBe(next);
    expect(git(project, 'rev-parse', 'origin/main')).toBe(next);
    expect(existsSync(join(project, 'two'))).toBe(false);
  });

  test('an epic resumed after the engine restarts reuses its worktree with the work in it and makes no second one', async () => {
    const path = await workspaces().prepareAuthor(repo, 3);
    // What `ship` does there: the epic branch, and work on it.
    git(path, 'switch', '-q', '-c', 'feat/demo/epic');
    writeFileSync(join(path, 'work'), 'in progress');
    commit('moved'); // the default branch moves meanwhile
    git(work, 'push', '-q', 'origin', 'HEAD:main');

    expect(await workspaces().prepareAuthor(repo, 3)).toBe(path); // a new engine
    expect(git(path, 'branch', '--show-current')).toBe('feat/demo/epic');
    expect(readFileSync(join(path, 'work'), 'utf8')).toBe('in progress');
    expect(git(project, 'worktree', 'list').split('\n').filter((l) => l.includes('epic-3'))).toHaveLength(1);
  });

  test('an epic worktree deleted by hand is cut again', async () => {
    const ws = workspaces();
    const path = await ws.prepareAuthor(repo, 3);
    rmSync(path, { recursive: true });
    expect(await ws.prepareAuthor(repo, 3)).toBe(path);
    expect(existsSync(join(path, 'one'))).toBe(true);
  });

  test('the project\'s folder keeps its branch, its index and every file through prepareAuthor, a reviewer and the end of an epic, with uncommitted changes in it', async () => {
    const ws = workspaces();
    git(project, 'checkout', '-q', '-b', 'my/feature');
    writeFileSync(join(project, 'one'), 'edited, staged');
    git(project, 'add', 'one');
    writeFileSync(join(project, 'one'), 'edited again, not staged');
    writeFileSync(join(project, 'staged-new'), 'new file in the index');
    git(project, 'add', 'staged-new');
    writeFileSync(join(project, 'untracked'), 'not added');
    const snapshot = () => ({
      branch: git(project, 'branch', '--show-current'),
      head: git(project, 'rev-parse', 'HEAD'),
      index: git(project, 'ls-files', '--stage'),
      status: git(project, 'status', '--porcelain=v2'),
      files: Object.fromEntries(['one', 'staged-new', 'untracked'].map((name) => [name, readFileSync(join(project, name), 'utf8')])),
    });
    const before = snapshot();

    const next = commit('two');
    git(work, 'push', '-q', 'origin', 'HEAD:main');
    openPr(7, next);
    const epic = await ws.prepareAuthor(repo, 3);
    // What `ship` does in the epic's worktree: its branch, a lane, work, a push.
    git(epic, 'switch', '-q', '-c', 'feat/demo/epic');
    writeFileSync(join(epic, 'slice'), 'work of the epic');
    git(epic, 'add', '.');
    git(epic, 'commit', '-qm', 'slice');
    git(epic, 'push', '-q', 'origin', 'feat/demo/epic');
    git(project, 'worktree', 'add', '-q', '--detach', join(root, 'worktrees', 'demo', 'demo--lane-1'), 'origin/main');
    expect(await ws.findWorktree(repo, 'feat/demo/epic')).toBe(epic);
    const { path: review } = await ws.prepareReviewer(repo, 3, 7);
    expect(git(review, 'rev-parse', 'HEAD')).toBe(next); // the reviewer's worktree is cut from the same clone
    expect(git(project, 'worktree', 'list')).toContain(review);
    expect(await ws.cleanUp(repo, 3, 'feat/demo/epic')).toEqual({ kept: [] });
    expect(existsSync(join(root, 'worktrees', 'demo', 'demo--lane-1'))).toBe(false); // the lane, found by git, goes with the epic
    expect(existsSync(review)).toBe(false);

    expect(git(project, 'rev-parse', 'origin/main')).toBe(next); // it did fetch
    expect(existsSync(epic)).toBe(false); // the epic's worktree is gone, and so is the folder of the epic
    expect(existsSync(join(root, 'engine', 'worktrees', 'epic-3'))).toBe(false);
    expect(snapshot()).toEqual(before);
  });

  test('a repo with no project is refused and never cloned on the side', async () => {
    const ws = workspaces();
    await expect(ws.prepareAuthor('AshuLab/other', 3)).rejects.toThrow('AshuLab/other is not a project');
    await expect(ws.prepareReviewer('AshuLab/other', 3, 7)).rejects.toThrow('AshuLab/other is not a project');
    expect(await ws.findWorktree('AshuLab/other', 'feat/x/epic')).toBeNull();
    expect(await ws.cleanUp('AshuLab/other', 3, 'feat/x/epic')).toEqual({ kept: [] });
    expect(existsSync(root)).toBe(false);
  });

  test('a project whose folder is no longer a repository is refused in words, and nothing is cloned in its place', async () => {
    rmSync(project, { recursive: true });
    await expect(workspaces().prepareAuthor(repo, 3)).rejects.toThrow('is not a git repository any more');
    expect(existsSync(project)).toBe(false);
    expect(existsSync(root)).toBe(false);
  });

  test('prepareReviewer checks out the PR head detached, reuses the path and re-points it', async () => {
    const ws = workspaces();
    const first = commit('feature');
    git(work, 'push', '-q', 'origin', 'HEAD:refs/heads/feat/x/epic');
    openPr(7, first);

    const { path, commit: firstCommit } = await ws.prepareReviewer(repo, 3, 7);
    expect(path).toBe(join(root, 'engine', 'reviews', 'demo', '3'));
    expect(firstCommit).toBe(first);
    expect(git(path, 'rev-parse', 'HEAD')).toBe(first);
    expect(git(path, 'branch', '--show-current')).toBe('');

    expect((await ws.prepareReviewer(repo, 3, 7)).path).toBe(path);

    const second = commit('fix');
    openPr(7, second);
    expect(await ws.prepareReviewer(repo, 3, 7)).toEqual({ path, commit: second });
    expect(git(path, 'rev-parse', 'HEAD')).toBe(second);
    expect(existsSync(join(path, 'fix'))).toBe(true);

    // Lives outside the project's folder and outside worktrees/, but the clone knows it.
    const clone = project;
    expect(path.startsWith(clone)).toBe(false);
    expect(git(clone, 'worktree', 'list')).toContain(path);
    expect(git(clone, 'status', '--porcelain')).toBe('');
  });

  test('each round resets the reviewer checkout to its head and cleans untracked files, keeping ignored ones', async () => {
    const ws = workspaces();
    writeFileSync(join(work, '.gitignore'), 'cache/\n');
    const head = commit('feature');
    openPr(7, head);
    const { path } = await ws.prepareReviewer(repo, 3, 7);
    mkdirSync(join(path, 'cache'));
    writeFileSync(join(path, 'cache', 'dep'), 'ignored');
    writeFileSync(join(path, 'untracked'), 'left by the last round');
    mkdirSync(join(path, 'scratch'));
    writeFileSync(join(path, 'scratch', 'note'), 'untracked too');
    writeFileSync(join(path, 'feature'), 'changed by the last round');

    expect(await ws.prepareReviewer(repo, 3, 7)).toEqual({ path, commit: head });
    expect(existsSync(join(path, 'untracked'))).toBe(false);
    expect(existsSync(join(path, 'scratch'))).toBe(false);
    expect(readFileSync(join(path, 'feature'), 'utf8')).toBe('feature');
    expect(git(path, 'status', '--porcelain')).toBe('');
    expect(readFileSync(join(path, 'cache', 'dep'), 'utf8')).toBe('ignored');
  });

  test('a reviewer checkout deleted by hand is recreated', async () => {
    const ws = workspaces();
    openPr(7, git(work, 'rev-parse', 'HEAD'));
    const { path } = await ws.prepareReviewer(repo, 3, 7);
    rmSync(path, { recursive: true });
    expect((await ws.prepareReviewer(repo, 3, 7)).path).toBe(path);
    expect(existsSync(join(path, 'one'))).toBe(true);
  });

  test('two epics of the same repo in parallel get a worktree each and separate reviewer checkouts, all from one clone', async () => {
    const ws = workspaces();
    const sha = git(work, 'rev-parse', 'HEAD');
    openPr(7, sha);
    openPr(8, sha);
    const [a, b, r1, r2] = await Promise.all([
      ws.prepareAuthor(repo, 1),
      ws.prepareAuthor(repo, 2),
      ws.prepareReviewer(repo, 1, 7).then((r) => r.path),
      ws.prepareReviewer(repo, 2, 8).then((r) => r.path),
    ]);
    expect(new Set([r1, r2, a, b]).size).toBe(4);
    for (const path of [a, b, r1, r2]) {
      expect(git(path, 'rev-parse', 'HEAD')).toBe(sha);
      expect(git(project, 'worktree', 'list')).toContain(path);
    }
  });

  test('each slot of an epic gets its own checkout at the commit it is given, reused and moved to a new one', async () => {
    const ws = workspaces();
    const first = commit('feature');
    openPr(7, first);
    const clone = project;

    const mandatory = await ws.prepareReviewer(repo, 3, 7);
    const second = await ws.prepareReviewer(repo, 3, 7, { slot: 'seguridad-api', commit: first });
    const lead = await ws.prepareReviewer(repo, 3, 7, { slot: 'lead' });
    const paths = [mandatory.path, second.path, lead.path];
    expect(mandatory.path).toBe(join(root, 'engine', 'reviews', 'demo', '3'));
    expect(second.path).toBe(`${mandatory.path}--seguridad-api`); // an extra reviewer's folder is named with its key
    expect(new Set(paths).size).toBe(3);
    for (const a of paths) for (const b of [...paths, clone]) if (a !== b) expect(a.startsWith(`${b}/`)).toBe(false);
    for (const p of paths) expect(git(p, 'rev-parse', 'HEAD')).toBe(first);
    expect(second.commit).toBe(first);

    // The head moves: a slot asked for the new head is there, and one asked for the old commit stays on it.
    const moved = commit('fix');
    openPr(7, moved);
    expect(await ws.prepareReviewer(repo, 3, 7, { slot: 'seguridad-api' })).toEqual({ path: second.path, commit: moved });
    expect(git(second.path, 'rev-parse', 'HEAD')).toBe(moved);
    expect(await ws.prepareReviewer(repo, 3, 7, { slot: 'seguridad-api', commit: first })).toEqual({ path: second.path, commit: first });
    expect(git(second.path, 'rev-parse', 'HEAD')).toBe(first);
  });

  test('two slots of one epic prepared at the same time do not collide', async () => {
    const ws = workspaces();
    const sha = git(work, 'rev-parse', 'HEAD');
    openPr(7, sha);
    const slots = ['reviewer', 'seguridad-api', 'usabilidad', 'rendimiento'];
    const results = await Promise.all(slots.map((slot) => ws.prepareReviewer(repo, 3, 7, { slot, commit: sha })));
    expect(new Set(results.map((r) => r.path)).size).toBe(4);
    for (const r of results) expect(git(r.path, 'rev-parse', 'HEAD')).toBe(sha);
  });

  test('cleanUp removes the checkouts of every slot, dirty ones too, and leaves another epic alone', async () => {
    const ws = workspaces();
    openPr(7, git(work, 'rev-parse', 'HEAD'));
    const mine = await Promise.all(['reviewer', 'seguridad-api', 'usabilidad', 'lead'].map((slot) => ws.prepareReviewer(repo, 3, 7, { slot })));
    const other = await ws.prepareReviewer(repo, 4, 7, { slot: 'seguridad-api' });
    writeFileSync(join(mine[1]!.path, 'one'), 'dirty');

    expect(await ws.cleanUp(repo, 3, null)).toEqual({ kept: [] });
    for (const { path } of mine) expect(existsSync(path)).toBe(false);
    expect(existsSync(other.path)).toBe(true);
    expect(git(project, 'worktree', 'list')).toContain(other.path);
  });

  test('a slot that is not a reviewer slot, or a commit that is not a sha, is refused before the disk', async () => {
    const ws = workspaces();
    await expect(ws.prepareReviewer(repo, 1, 7, { slot: '../x' })).rejects.toThrow('invalid slot');
    await expect(ws.prepareReviewer(repo, 1, 7, { slot: 'Seguridad' })).rejects.toThrow('invalid slot');
    await expect(ws.prepareReviewer(repo, 1, 7, { slot: '2a' })).rejects.toThrow('invalid slot');
    await expect(ws.prepareReviewer(repo, 1, 7, { commit: '--help' })).rejects.toThrow('invalid commit');
    expect(existsSync(root)).toBe(false);
  });

  test('findWorktree reads where a branch is really checked out, from `git worktree list`', async () => {
    const ws = workspaces();
    const clone = project;
    // What Solve's ship does: the epic branch and a lane get their own worktrees outside the engine folder.
    const epicPath = join(root, 'worktrees', 'demo', 'feature');
    git(clone, 'worktree', 'add', '-q', '-b', 'feat/feature/epic', epicPath, 'origin/main');
    git(clone, 'worktree', 'add', '-q', '-b', 'feat/feature/001-x', join(root, 'worktrees', 'demo', 'feature--lane-1'), 'origin/main');

    expect(await ws.findWorktree(repo, 'feat/feature/epic')).toBe(epicPath);
    expect(await ws.findWorktree(repo, 'feat/feature/001-x')).toBe(join(root, 'worktrees', 'demo', 'feature--lane-1'));
    expect(await ws.findWorktree(repo, 'feat/feature')).toBeNull(); // a prefix is not the branch
    expect(await ws.findWorktree(repo, 'feat/other/epic')).toBeNull();
    // The person's own folder has the epic's branch: an epic cannot work there, and the engine says so.
    git(clone, 'checkout', '-q', '-b', 'feat/inplace/epic');
    await expect(ws.findWorktree(repo, 'feat/inplace/epic')).rejects.toThrow(`the branch feat/inplace/epic is checked out in the project's folder ${project}`);
    await expect(ws.findWorktree(repo, 'feat/inplace/epic')).rejects.toBeInstanceOf(BranchInProjectFolder);
  });

  test('cleanUp removes the epic worktree, its lanes and its reviewer checkout, and deletes only the local branches on the remote', async () => {
    const ws = workspaces();
    openPr(7, git(work, 'rev-parse', 'HEAD'));
    const clone = project;
    const { path: review } = await ws.prepareReviewer(repo, 3, 7);
    const epicPath = join(root, 'worktrees', 'demo', 'feature');
    git(clone, 'worktree', 'add', '-q', '-b', 'feat/feature/epic', epicPath, 'origin/main');
    git(clone, 'worktree', 'add', '-q', '--detach', `${epicPath}--lane-1`, 'origin/main');
    git(clone, 'worktree', 'add', '-q', '-b', 'feat/feature/001-x', `${epicPath}--lane-2`, 'origin/main');
    writeFileSync(join(`${epicPath}--lane-2`, 'local'), 'only here');
    git(`${epicPath}--lane-2`, 'add', '.');
    git(`${epicPath}--lane-2`, 'commit', '-qm', 'local only'); // never pushed: its branch must stay
    const other = join(root, 'worktrees', 'demo', 'other');
    git(clone, 'worktree', 'add', '-q', '-b', 'feat/other/epic', other, 'origin/main');
    const otherLane = join(root, 'worktrees', 'demo', 'other--lane-1'); // another epic's lane stays
    git(clone, 'worktree', 'add', '-q', '--detach', otherLane, 'origin/main');
    git(clone, 'branch', 'feat/featurex/epic', 'origin/main'); // a sibling prefix, not this epic's

    expect(await ws.cleanUp(repo, 3, 'feat/feature/epic')).toEqual({ kept: ['feat/feature/001-x'] });
    for (const gone of [review, epicPath, `${epicPath}--lane-1`, `${epicPath}--lane-2`]) expect(existsSync(gone)).toBe(false);
    expect(existsSync(other)).toBe(true);
    expect(existsSync(otherLane)).toBe(true);
    const branches = git(clone, 'for-each-ref', '--format=%(refname:short)', 'refs/heads/');
    expect(branches).not.toContain('feat/feature/epic');
    expect(branches).toContain('feat/feature/001-x');
    expect(branches).toContain('feat/other/epic');
    expect(branches).toContain('feat/featurex/epic');
    expect(git(clone, 'worktree', 'list')).not.toContain(epicPath + '\n');

    // Again, and for an epic that never had a branch: nothing left to do, nothing fails.
    expect(await ws.cleanUp(repo, 3, 'feat/feature/epic')).toEqual({ kept: ['feat/feature/001-x'] });
    expect(await ws.cleanUp(repo, 4, null)).toEqual({ kept: [] });
  });

  test('cleanUp of an epic that never got a branch removes the worktree the engine cut for it', async () => {
    const ws = workspaces();
    const path = await ws.prepareAuthor(repo, 4);
    expect(await ws.cleanUp(repo, 4, null)).toEqual({ kept: [] });
    expect(existsSync(path)).toBe(false);
    expect(git(project, 'worktree', 'list')).not.toContain(path);
  });

  test('cleanUp keeps the epic\'s worktree when it holds work nowhere else, and its folder with it', async () => {
    const ws = workspaces();
    const path = await ws.prepareAuthor(repo, 4);
    writeFileSync(join(path, 'notes.md'), 'not committed');
    expect(await ws.cleanUp(repo, 4, null)).toEqual({ kept: [path] });
    expect(existsSync(join(path, 'notes.md'))).toBe(true);
  });

  test('cleanUp keeps a worktree with uncommitted files or with commits on no branch, and the branch it has checked out', async () => {
    const ws = workspaces();
    const clone = project;
    const epicPath = join(root, 'worktrees', 'demo', 'unsaved');
    git(clone, 'worktree', 'add', '-q', '-b', 'feat/unsaved/epic', epicPath, 'origin/main');
    writeFileSync(join(epicPath, 'notes.md'), 'not committed');
    const detached = `${epicPath}--lane-1`;
    git(clone, 'worktree', 'add', '-q', '--detach', detached, 'origin/main');
    writeFileSync(join(detached, 'x'), 'x');
    git(detached, 'add', '.');
    git(detached, 'commit', '-qm', 'on no branch');

    expect(await ws.cleanUp(repo, 3, 'feat/unsaved/epic')).toEqual({ kept: [epicPath, detached, 'feat/unsaved/epic'] });
    for (const path of [epicPath, detached]) expect(existsSync(path)).toBe(true);
  });

  test('the token never reaches a git config, and a failing minting is reported without leaking', async () => {
    const ws = workspaces(async () => 'SECRET-TOKEN-123');
    openPr(7, git(work, 'rev-parse', 'HEAD'));
    await ws.prepareAuthor(repo, 3);
    const clone = project;
    const { path: review } = await ws.prepareReviewer(repo, 3, 7);
    const configs = [join(clone, '.git', 'config'), ...readdirSync(join(clone, '.git', 'worktrees')).map((d) => join(clone, '.git', 'worktrees', d, 'config.worktree'))];
    for (const file of configs.filter(existsSync)) expect(readFileSync(file, 'utf8')).not.toContain('SECRET');
    expect(readFileSync(join(review, '.git'), 'utf8')).not.toContain('SECRET');
    expect(git(clone, 'remote', 'get-url', 'origin')).toBe(bare);

    await expect(new GitWorkspaces({ places: enginePlacesOf(root), clonePath, token: async () => Promise.reject(new Error('no token')) }).prepareAuthor(repo, 3)).rejects.toThrow('no token');
  });

  test('rejects malformed input before touching the disk', async () => {
    const ws = workspaces();
    for (const bad of ['demo', '../x', 'a/..', 'a/b/c', 'a b/c', '-x/y/']) await expect(ws.prepareAuthor(bad, 1)).rejects.toThrow();
    await expect(ws.prepareAuthor(repo, 0)).rejects.toThrow('invalid epic');
    await expect(ws.prepareReviewer(repo, 1, -1)).rejects.toThrow('invalid pr');
    expect(existsSync(root)).toBe(false);
  });
});

// Real GitHub through Forge, read only: clone and fetch, no push, no GitHub write. Needs both set explicitly:
//   CARRIER_IT_WS_REPO=owner/name (e.g. AshuLab/agent-forge)  CARRIER_IT_WS_FORGE_AGENT=<agent in the Forge registry>
// The reviewer checkout is at the repo's current commit, so the test needs no PR.
const { CARRIER_IT_WS_REPO: realRepo, CARRIER_IT_WS_FORGE_AGENT: agent } = process.env;
const enabled = Boolean(realRepo && agent);
if (!enabled) console.warn('GitWorkspaces Forge test skipped: set CARRIER_IT_WS_REPO and CARRIER_IT_WS_FORGE_AGENT to run it.');

describe.skipIf(!enabled)('GitWorkspaces against GitHub through Forge', () => {
  test(
    'fetches the project\'s clone and checks out a commit without leaving a token behind',
    async () => {
      const real = mkdtempSync(join(tmpdir(), 'carrier-ws-real-'));
      try {
        let sha = '';
        const token = profileToken({ kind: 'forge', agent: agent! });
        // The person's own clone, which the engine only fetches.
        const project = join(real, 'project');
        execFileSync('git', ['clone', '-q', `https://github.com/${realRepo}.git`, project], { env: { ...process.env, GIT_TERMINAL_PROMPT: '0', ...tokenEnv(await token(realRepo!)) } });
        const ws = new GitWorkspaces({
          places: enginePlacesOf(real),
          clonePath: () => project,
          token,
          reviewRef: () => sha,
          timeoutMs: 120_000,
        });
        const epicTree = await ws.prepareAuthor(realRepo!, 1);
        sha = git(project, 'rev-parse', 'origin/HEAD');
        expect(await ws.prepareAuthor(realRepo!, 1)).toBe(epicTree);
        expect(git(epicTree, 'rev-parse', 'HEAD')).toBe(sha);

        const { path: review } = await ws.prepareReviewer(realRepo!, 1, 1);
        expect(git(review, 'rev-parse', 'HEAD')).toBe(sha);
        expect(git(project, 'remote', 'get-url', 'origin')).toBe(`https://github.com/${realRepo}.git`);
        expect(readFileSync(join(project, '.git', 'config'), 'utf8')).not.toMatch(/extraheader|x-access-token|ghs_/i);
      } finally {
        rmSync(real, { recursive: true, force: true });
      }
    },
    300_000,
  );
});
