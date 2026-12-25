import { execFileSync } from 'node:child_process';
import { existsSync, mkdirSync, mkdtempSync, realpathSync, rmSync, symlinkSync, writeFileSync } from 'node:fs';
import { tmpdir } from 'node:os';
import { join } from 'node:path';
import { afterEach, beforeEach, expect, test } from 'vitest';
import { enginePlacesOf } from '../config/places.ts';
import { LOCK_WAIT_MS, LOCK_WORDS } from './git-lock.ts';
import { GitWorkspaces } from './git-workspaces.ts';

// A real clone and a local bare remote; the lock is the one a fetch meets when another process is updating the same ref.
// The tests of `cleanUp` below start from the same clone, with no lock held.
const git = (cwd: string, ...args: string[]) =>
  execFileSync('git', args, { cwd, encoding: 'utf8', env: { ...process.env, GIT_AUTHOR_NAME: 't', GIT_AUTHOR_EMAIL: 't@t', GIT_COMMITTER_NAME: 't', GIT_COMMITTER_EMAIL: 't@t' } }).trim();

const repo = 'AshuLab/demo';
let tmp: string;
let project: string;
let lock: string;
const waits: number[] = [];
let releaseOnWait = false;

beforeEach(() => {
  tmp = realpathSync(mkdtempSync(join(tmpdir(), 'carrier-lock-')));
  const bare = join(tmp, 'remote.git');
  const work = join(tmp, 'work');
  project = join(tmp, 'project');
  git(tmp, 'init', '-q', '--bare', '-b', 'main', bare);
  git(tmp, 'clone', '-q', bare, work);
  writeFileSync(join(work, 'one'), 'one');
  git(work, 'add', '.');
  git(work, 'commit', '-qm', 'one');
  git(work, 'push', '-q', 'origin', 'HEAD:main');
  git(tmp, 'clone', '-q', bare, project);
  // the remote moves, so the fetch has to update origin/main, which is the ref another process holds
  writeFileSync(join(work, 'two'), 'two');
  git(work, 'add', '.');
  git(work, 'commit', '-qm', 'two');
  git(work, 'push', '-q', 'origin', 'HEAD:main');
  lock = join(project, '.git', 'refs', 'remotes', 'origin', 'main.lock');
  mkdirSync(join(project, '.git', 'refs', 'remotes', 'origin'), { recursive: true });
  waits.length = 0;
  releaseOnWait = false;
});
afterEach(() => rmSync(tmp, { recursive: true, force: true }));

const workspaces = (root = join(tmp, 'root'), options: { reviewRef?: (pr: number) => string } = {}) =>
  new GitWorkspaces({
    ...options,
    places: enginePlacesOf(root),
    clonePath: (name) => (name === repo ? project : undefined),
    sleep: async (ms) => {
      waits.push(ms);
      if (releaseOnWait) rmSync(lock, { force: true });
    },
  });

const withLock = () => writeFileSync(lock, '');

test('a fetch that meets a lock another process holds is tried once more after a short wait, and goes on when the lock is gone', async () => {
  withLock();
  releaseOnWait = true;
  const path = await workspaces().prepareAuthor(repo, 3);
  expect(waits).toEqual([LOCK_WAIT_MS]);
  expect(existsSync(path)).toBe(true);
  expect(git(project, 'rev-parse', 'origin/main')).toBe(git(path, 'rev-parse', 'HEAD'));
});

test('a lock that is still held at the second try fails with the reason in words, after one wait only', async () => {
  withLock();
  await expect(workspaces().prepareAuthor(repo, 3)).rejects.toThrow(`git fetch failed: ${LOCK_WORDS}`);
  expect(waits).toEqual([LOCK_WAIT_MS]);
});

test('cleanUp finds the reviewer checkout when the engine folder is reached through a link, as git reports it by its real path', async () => {
  const real = join(tmp, 'real-root');
  const linked = join(tmp, 'linked-root');
  mkdirSync(real);
  symlinkSync(real, linked);
  const ws = workspaces(linked, { reviewRef: () => 'refs/heads/main' });
  const { path } = await ws.prepareReviewer(repo, 5, 9);
  expect(existsSync(path)).toBe(true);
  expect(await ws.cleanUp(repo, 5, null)).toEqual({ kept: [] });
  expect(existsSync(path)).toBe(false);
  expect(git(project, 'worktree', 'list')).not.toContain('reviews');
});

test('a branch that names no feature (`/epic`, `a//epic`) takes no folder for a lane of one', async () => {
  const stray = join(tmp, '--lane-1');
  git(project, 'worktree', 'add', '--detach', stray, 'origin/main');
  const ws = workspaces();
  for (const branch of ['/epic', 'a//epic']) expect(await ws.cleanUp(repo, 5, branch)).toEqual({ kept: [] });
  expect(existsSync(stray)).toBe(true);
  expect(git(project, 'worktree', 'list')).toContain(stray);
});

test('a triage has its own worktree at the default branch: a retry keeps it, a new run makes it again, and the epic\'s takes its place', async () => {
  const ws = workspaces();
  const path = await ws.prepareTriage(repo, 3, { keep: false });
  expect(git(path, 'rev-parse', 'HEAD')).toBe(git(project, 'rev-parse', 'origin/main'));
  writeFileSync(join(path, 'notes'), 'half done');
  expect(await ws.prepareTriage(repo, 3, { keep: true })).toBe(path);
  expect(existsSync(join(path, 'notes'))).toBe(true);
  expect(await ws.prepareTriage(repo, 3, { keep: false })).toBe(path);
  expect(existsSync(join(path, 'notes'))).toBe(false);

  git(path, 'switch', '-c', 'feat/x/epic');
  const author = await ws.prepareAuthor(repo, 3);
  expect(author).not.toBe(path);
  expect(existsSync(path)).toBe(false);
  git(author, 'switch', 'feat/x/epic'); // the branch the triage left is free for the epic
});

test('a triage worktree with work that is nowhere else stays when the epic starts and when it is cleaned', async () => {
  const ws = workspaces();
  const path = await ws.prepareTriage(repo, 3, { keep: false });
  git(path, 'switch', '-c', 'feat/x/epic');
  writeFileSync(join(path, 'notes'), 'only here');
  const author = await ws.prepareAuthor(repo, 3);
  expect(existsSync(join(path, 'notes'))).toBe(true);
  git(author, 'switch', 'feat/x/epic'); // the branch it had is free for the epic
  git(author, 'switch', '--detach');
  expect(await ws.cleanUp(repo, 3, null)).toEqual({ kept: [path] });
  rmSync(join(path, 'notes'));
  expect(await ws.cleanUp(repo, 3, null)).toEqual({ kept: [] });
  expect(existsSync(path)).toBe(false);
});
