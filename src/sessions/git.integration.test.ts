import { execFileSync } from 'node:child_process';
import { appendFileSync, chmodSync, existsSync, mkdirSync, mkdtempSync, readFileSync, readlinkSync, realpathSync, rmSync, statSync, symlinkSync, truncateSync, writeFileSync } from 'node:fs';
import { tmpdir } from 'node:os';
import { join } from 'node:path';
import { afterAll, afterEach, beforeAll, beforeEach, describe, expect, test, vi } from 'vitest';
import { realGit } from './git.ts';
import { deleteSnapshots, MAX_UNTRACKED_BYTES, restoreSnapshot, takeSnapshot } from './snapshot.ts';
import { createProject, createProjects } from './projects.ts';
import { ChatRefused } from './runner.ts';
import { clearWorktree, createWorktree, isAncestor, previewWorktree, removeWorktree, restoreWorktree } from './worktree.ts';
import { openSessionsDatabase } from './db.ts';
import { loadSessionsConfig } from './config.ts';
import { FakeChatRunner, fakeProjects } from './fake.ts';
import { createSessions, type LiveSessionsDeps, type ProjectWorktreesOf } from './sessions.ts';
import { pullRequestKey, type PullRequestInfo, type PullRequests } from './pull-requests.ts';
import { sessions } from './schema.ts';
import { eq } from 'drizzle-orm';
import { FakeClock } from '../orchestration/fake.ts';
import { fetchFolder, inspectFolder } from './workspace.ts';

// What the host's `workspace` request finds in real repositories made in temporary folders, with the `git` on this
// machine: a repository with and without a remote, a detached HEAD, a bare repository, a linked worktree as the
// folder, an untracked file and a modified file counted in `dirty`. Nothing leaves the machine: the "remote" is a
// bare repository in a temporary folder, and only its URL is then changed to a GitHub one. It also makes session
// worktrees (from a local and from a remote branch, from a detached HEAD and from a linked worktree), checks that the
// base folder is the same after, that a failure leaves nothing and that removing takes the folder and the branch. It only runs when this is
// set explicitly (it also deletes sessions in worktrees through the host's sessions, with a fake agent, a temporary SQLite and the real git, with the base folder there and gone):
//   CARRIER_IT_GIT=1
// It also takes, restores and deletes turn snapshots (`snapshot.ts`) and runs `git gc` over them.
// It also clones, fetches and aborts a clone through `cloneRepo`, with the GitHub URLs rewritten to local ones by a git config of its own (no network, no token).
const enabled = process.env.CARRIER_IT_GIT === '1';

const logged = vi.hoisted(() => [] as { level: string; args: unknown[] }[]);
vi.mock('@ashulab/universal-logger', async (importOriginal) => {
  const at = (level: string) => (...args: unknown[]) => void logged.push({ level, args });
  return { ...(await importOriginal<object>()), createScopedLogger: () => ({ debug: at('debug'), info: at('info'), warn: at('warn'), error: at('error') }) };
});

/** GitHub as the host asks it for the states of pull requests: what it answers by `repo#number`, each request noted, or a failure. */
class FakePulls implements PullRequests {
  answers: Record<string, PullRequestInfo> = {};
  asked: string[][] = [];
  failure: Error | null = null;
  async find() {
    return null;
  }
  async states(refs: { repo: string; number: number }[]) {
    this.asked.push(refs.map((ref) => pullRequestKey(ref.repo, ref.number)).sort());
    if (this.failure !== null) throw this.failure;
    return new Map(refs.flatMap((ref) => { const key = pullRequestKey(ref.repo, ref.number); return key in this.answers ? [[key, this.answers[key]!] as const] : []; }));
  }
}

/** The single-folder answer of `listProjectWorktrees`: a folder that was refused is thrown as the refusal the folder got. */
async function worktreesOf(s: { listProjectWorktrees: (args: { folders: string[] }) => Promise<{ projects: ProjectWorktreesOf[] }> }, folder: string) {
  const [found] = (await s.listProjectWorktrees({ folders: [folder] })).projects;
  if ('error' in found!) throw new ChatRefused(found.error.code, found.error.text, found.error.params);
  const { folder: _asked, ...answer } = found!;
  return answer;
}

let dir: string;
const git = (cwd: string, ...args: string[]) =>
  execFileSync('git', args, { cwd, encoding: 'utf8', stdio: ['ignore', 'pipe', 'pipe'], env: { ...process.env, GIT_AUTHOR_NAME: 't', GIT_AUTHOR_EMAIL: 't@t', GIT_COMMITTER_NAME: 't', GIT_COMMITTER_EMAIL: 't@t', GIT_CONFIG_GLOBAL: '/dev/null', GIT_CONFIG_SYSTEM: '/dev/null' } });
const repoAt = (name: string) => {
  const path = join(dir, name);
  mkdirSync(path);
  git(path, 'init', '-q', '-b', 'main');
  writeFileSync(join(path, 'a.txt'), 'a\n');
  git(path, 'add', '.');
  git(path, 'commit', '-q', '-m', 'one');
  return realpathSync(path);
};

describe.skipIf(!enabled)('the workspace of a folder, with the real git', () => {
  beforeAll(() => void (dir = realpathSync(mkdtempSync(join(tmpdir(), 'carrier-git-')))));
  afterAll(() => rmSync(dir, { recursive: true, force: true }));

  test('a folder that is not a repository is a plain one', async () => {
    const plain = join(dir, 'plain');
    mkdirSync(plain);
    expect(await inspectFolder(realGit, plain)).toEqual({ folder: plain, git: false, bare: false, linkedWorktree: false, repo: null, branch: null, defaultBranch: null, dirty: 0, branches: [], fetchedAt: null });
  });

  test('a repository without a remote: its branch, main as the default, a clean tree and no fetch', async () => {
    const repo = repoAt('local');
    git(repo, 'branch', 'dev');
    expect(await inspectFolder(realGit, repo)).toEqual({ folder: repo, git: true, bare: false, linkedWorktree: false, repo: null, branch: 'main', defaultBranch: 'main', dirty: 0, branches: [{ name: 'dev', remote: false }, { name: 'main', remote: false }], fetchedAt: null });
  });

  test('a repository with no commit yet still has its branch', async () => {
    const path = join(dir, 'empty');
    mkdirSync(path);
    git(path, 'init', '-q', '-b', 'trunk');
    expect(await inspectFolder(realGit, path)).toMatchObject({ git: true, branch: 'trunk', defaultBranch: null, branches: [] });
  });

  test('a repository with a remote: origin/HEAD is the default, remote branches follow the local ones, a fetch leaves a time and a GitHub URL gives the repo', async () => {
    const origin = repoAt('origin-src');
    git(origin, 'branch', 'release');
    git(origin, 'checkout', '-q', 'release');
    const bare = join(dir, 'origin.git');
    git(dir, 'clone', '-q', '--bare', origin, bare);
    const clone = join(dir, 'clone');
    git(dir, 'clone', '-q', bare, clone);
    git(clone, 'checkout', '-q', '-b', 'mine');
    git(clone, 'fetch', '-q', 'origin');
    git(clone, 'remote', 'set-url', 'origin', 'git@github.com:acme/app.git');
    const info = await inspectFolder(realGit, realpathSync(clone));
    expect(info).toMatchObject({ git: true, repo: { owner: 'acme', name: 'app' }, branch: 'mine', defaultBranch: 'release' });
    expect(info.branches).toEqual([{ name: 'mine', remote: false }, { name: 'release', remote: false, ahead: 0, behind: 0 }, { name: 'origin/main', remote: true }, { name: 'origin/release', remote: true }]);
    expect(info.fetchedAt).toBeGreaterThan(Date.now() - 60_000);
    git(clone, 'checkout', '-q', 'release');
    git(clone, 'commit', '-q', '--allow-empty', '-m', 'local only');
    git(origin, 'commit', '-q', '--allow-empty', '-m', 'remote one');
    git(origin, 'commit', '-q', '--allow-empty', '-m', 'remote two');
    git(bare, 'fetch', '-q', origin, 'release:release'); // the origin the clone follows moves two ahead
    git(clone, 'fetch', '-q', bare, '+release:refs/remotes/origin/release'); // by path: `origin` is a GitHub URL by now
    expect((await inspectFolder(realGit, realpathSync(clone))).branches).toContainEqual({ name: 'release', remote: false, ahead: 1, behind: 2 });
    git(clone, 'remote', 'set-url', 'origin', 'https://gitlab.com/acme/app.git');
    expect((await inspectFolder(realGit, realpathSync(clone))).repo).toBeNull();
  });

  test('a fetch brings a branch pushed to a local origin into branches and moves fetchedAt', async () => {
    const bare = join(dir, 'fetch-origin.git');
    git(dir, 'clone', '-q', '--bare', repoAt('fetch-src'), bare);
    const clone = join(dir, 'fetch-clone');
    git(dir, 'clone', '-q', bare, clone);
    const folder = realpathSync(clone);
    const before = await inspectFolder(realGit, folder);
    expect(before.branches.map((branch) => branch.name)).not.toContain('origin/pushed');
    const other = join(dir, 'fetch-other');
    git(dir, 'clone', '-q', bare, other);
    git(other, 'push', '-q', 'origin', 'main:pushed');
    await new Promise((done) => setTimeout(done, 20)); // FETCH_HEAD is stamped in ms
    const after = await fetchFolder(realGit, folder);
    expect(after.branches).toContainEqual({ name: 'origin/pushed', remote: true });
    expect(after.fetchedAt).toBeGreaterThan(before.fetchedAt ?? 0);
    git(other, 'push', '-q', 'origin', '--delete', 'pushed');
    expect((await fetchFolder(realGit, folder)).branches).not.toContainEqual({ name: 'origin/pushed', remote: true }); // --prune
  });

  test('a fetch refuses a folder that is not a repository and a repository with no origin', async () => {
    const plain = join(dir, 'fetch-plain');
    mkdirSync(plain);
    await expect(fetchFolder(realGit, plain)).rejects.toThrow('not a git repository');
    await expect(fetchFolder(realGit, repoAt('fetch-local'))).rejects.toThrow('no origin');
  });

  test('a detached HEAD has no branch', async () => {
    const repo = repoAt('detached');
    git(repo, 'checkout', '-q', '--detach');
    expect(await inspectFolder(realGit, repo)).toMatchObject({ git: true, branch: null, branches: [{ name: 'main', remote: false }] });
  });

  test('a bare repository is bare, has no work tree to be dirty and is not a linked worktree', async () => {
    const bare = join(dir, 'just-bare.git');
    git(dir, 'clone', '-q', '--bare', repoAt('bare-src'), bare);
    expect(await inspectFolder(realGit, realpathSync(bare))).toMatchObject({ git: true, bare: true, linkedWorktree: false, branch: 'main', dirty: 0, branches: [{ name: 'main', remote: false }] });
  });

  test('a linked worktree as the folder says so, on its own branch', async () => {
    const repo = repoAt('main-checkout');
    const linked = join(dir, 'linked');
    git(repo, 'worktree', 'add', '-q', '-b', 'side', linked);
    expect(await inspectFolder(realGit, realpathSync(linked))).toMatchObject({ git: true, linkedWorktree: true, branch: 'side' });
    expect((await inspectFolder(realGit, repo)).linkedWorktree).toBe(false);
  });

  test('an untracked file and a modified file are two in dirty, and a folder inside the repository is still the repository', async () => {
    const repo = repoAt('dirty');
    writeFileSync(join(repo, 'a.txt'), 'changed\n');
    writeFileSync(join(repo, 'new.txt'), 'new\n');
    expect((await inspectFolder(realGit, repo)).dirty).toBe(2);
    mkdirSync(join(repo, 'sub'));
    expect(await inspectFolder(realGit, join(repo, 'sub'))).toMatchObject({ git: true, dirty: 2 });
  });

  test('a folder name with spaces and a dash goes to git as one argument', async () => {
    const path = join(dir, '-odd name; echo hi');
    mkdirSync(path);
    git(path, 'init', '-q', '-b', 'main');
    expect(await inspectFolder(realGit, realpathSync(path))).toMatchObject({ git: true, branch: 'main' });
  });
});

describe.skipIf(!enabled)('a session worktree, with the real git', () => {
  let home: string;
  beforeAll(() => void (dir = realpathSync(mkdtempSync(join(tmpdir(), 'carrier-wt-')))));
  afterAll(() => rmSync(dir, { recursive: true, force: true }));
  beforeEach(() => {
    home = join(dir, `home-${Math.random().toString(36).slice(2)}`);
    vi.stubEnv('CARRIER_HOME', home);
  });
  afterEach(() => void vi.unstubAllEnvs());

  /** Everything the base folder is: HEAD, branch, index, working tree changes and the refs other than the new branch. */
  const snapshot = (folder: string) => ({
    head: git(folder, 'rev-parse', 'HEAD').trim(),
    branch: git(folder, 'branch', '--show-current').trim(),
    index: git(folder, 'ls-files', '-s'),
    status: git(folder, 'status', '--porcelain'),
    refs: git(folder, 'for-each-ref', '--format=%(refname) %(objectname)').split('\n').filter((line) => line.includes('refs/heads/carrier/') === false).join('\n'),
    stash: git(folder, 'stash', 'list'),
  });
  const cloneOf = (name: string) => {
    const bare = join(dir, `${name}.git`);
    git(dir, 'clone', '-q', '--bare', repoAt(`${name}-src`), bare);
    const other = join(dir, `${name}-other`);
    git(dir, 'clone', '-q', bare, other);
    git(other, 'push', '-q', 'origin', 'main:release');
    const clone = join(dir, name);
    git(dir, 'clone', '-q', bare, clone);
    git(clone, 'fetch', '-q', 'origin');
    git(clone, 'remote', 'set-url', 'origin', 'git@github.com:acme/app.git');
    return realpathSync(clone);
  };

  test('from a local and from a remote branch: the folder, the new branch at the right commit, the base untouched, then removed with its branch', async () => {
    const clone = cloneOf('both');
    git(clone, 'checkout', '-q', '-b', 'local-only');
    writeFileSync(join(clone, 'b.txt'), 'b\n');
    git(clone, 'add', '.');
    git(clone, 'commit', '-q', '-m', 'two');
    writeFileSync(join(clone, 'a.txt'), 'dirty\n'); // uncommitted: must survive
    writeFileSync(join(clone, 'untracked.txt'), 'u\n');
    const before = snapshot(clone);

    const fromLocal = await createWorktree(realGit, clone, { from: 'local-only', name: 'one' });
    expect(fromLocal).toEqual({ path: join(home, 'sessions', 'worktrees', 'acme', 'app', 'one'), branch: 'carrier/one', from: 'local-only', base: clone });
    expect(git(fromLocal.path, 'branch', '--show-current').trim()).toBe('carrier/one');
    expect(git(clone, 'rev-parse', 'carrier/one').trim()).toBe(before.head);
    expect(git(clone, 'for-each-ref', '--format=%(upstream)', 'refs/heads/carrier/one').trim()).toBe(''); // no upstream

    const fromRemote = await createWorktree(realGit, clone, { from: 'origin/release', name: 'two' });
    expect(git(fromRemote.path, 'branch', '--show-current').trim()).toBe('carrier/two');
    expect(git(clone, 'rev-parse', 'carrier/two').trim()).toBe(git(clone, 'rev-parse', 'origin/release').trim());
    expect(git(clone, 'for-each-ref', '--format=%(upstream)', 'refs/heads/carrier/two').trim()).toBe('');
    expect(snapshot(clone)).toEqual(before);

    await removeWorktree(realGit, fromLocal);
    expect(existsSync(fromLocal.path)).toBe(false);
    expect(git(clone, 'branch', '--list', 'carrier/one').trim()).toBe('');
    expect(git(clone, 'worktree', 'list')).not.toContain(fromLocal.path);
    expect(existsSync(fromRemote.path)).toBe(true); // only the one asked
    expect(snapshot(clone)).toEqual(before);
  });

  test('the cleanup removes only the folder, ignored files with it, and the folder comes back on the same branch with its commits', async () => {
    const repo = repoAt('cleaned');
    writeFileSync(join(repo, '.gitignore'), 'build/\n');
    git(repo, 'add', '.');
    git(repo, 'commit', '-q', '-m', 'ignore');
    const made = await createWorktree(realGit, repo, { from: 'main', name: 'cleaned' });
    writeFileSync(join(made.path, 'work.txt'), 'w\n');
    git(made.path, 'add', '.');
    git(made.path, 'commit', '-q', '-m', 'work');
    const tip = git(made.path, 'rev-parse', 'HEAD').trim();
    mkdirSync(join(made.path, 'build'));
    writeFileSync(join(made.path, 'build', 'big.bin'), 'x'); // ignored: not uncommitted work, goes with the folder
    expect(await previewWorktree(realGit, made, [made.branch])).toMatchObject({ dirty: 0 });

    await clearWorktree(realGit, made);
    expect(existsSync(made.path)).toBe(false);
    expect(git(repo, 'rev-parse', made.branch).trim()).toBe(tip);

    await restoreWorktree(realGit, made);
    expect(git(made.path, 'branch', '--show-current').trim()).toBe(made.branch);
    expect(readFileSync(join(made.path, 'work.txt'), 'utf8')).toBe('w\n');
    expect(existsSync(join(made.path, 'build'))).toBe(false);
  });

  test('a name is generated when none is given, and refused when taken by a branch', async () => {
    const repo = repoAt('names');
    git(repo, 'branch', 'carrier/taken');
    const made = await createWorktree(realGit, repo, { from: 'main' });
    expect(made.branch).toMatch(/^carrier\/[a-z]+-[a-z]+-[a-z]+$/);
    expect(made.path).toBe(join(home, 'sessions', 'worktrees', 'local', 'names', made.branch.slice('carrier/'.length)));
    await expect(createWorktree(realGit, repo, { from: 'main', name: 'taken' })).rejects.toBeInstanceOf(ChatRefused);
    await expect(createWorktree(realGit, repo, { from: 'dev', name: 'free' })).rejects.toThrow('not one this repository lists');
  });

  test('from a base folder with a detached HEAD, which stays detached', async () => {
    const repo = repoAt('detached-base');
    git(repo, 'checkout', '-q', '--detach');
    const before = snapshot(repo);
    const made = await createWorktree(realGit, repo, { from: 'main', name: 'from-detached' });
    expect(git(made.path, 'branch', '--show-current').trim()).toBe('carrier/from-detached');
    expect(snapshot(repo)).toEqual(before);
    expect(before.branch).toBe('');
  });

  test('with a local main behind origin/main a remote start begins at origin/main\'s tip and a local start at the local main', async () => {
    const clone = cloneOf('behind');
    const other = join(dir, 'behind-other');
    writeFileSync(join(other, 'newer.txt'), 'n\n');
    git(other, 'add', '.');
    git(other, 'commit', '-q', '-m', 'landed on origin');
    git(other, 'push', '-q', 'origin', 'main');
    git(clone, 'fetch', '-q', join(dir, 'behind.git'), '+refs/heads/*:refs/remotes/origin/*'); // the clone's origin URL is a GitHub one: fetch from the bare repository itself
    const stale = git(clone, 'rev-parse', 'main').trim();
    const tip = git(clone, 'rev-parse', 'origin/main').trim();
    expect(tip).not.toBe(stale);

    const fromRemote = await createWorktree(realGit, clone, { from: 'main', name: 'fresh', startFrom: 'remote' });
    expect(fromRemote.from).toBe('origin/main');
    expect(git(fromRemote.path, 'rev-parse', 'HEAD').trim()).toBe(tip);
    expect(git(clone, 'for-each-ref', '--format=%(upstream)', 'refs/heads/carrier/fresh').trim()).toBe('');
    const fromLocal = await createWorktree(realGit, clone, { from: 'main', name: 'stale', startFrom: 'local' });
    expect(git(fromLocal.path, 'rev-parse', 'HEAD').trim()).toBe(stale);
    expect(git(clone, 'rev-parse', 'main').trim()).toBe(stale); // the local main is never moved
  });

  test('from a base folder that is itself a linked worktree', async () => {
    const repo = repoAt('linked-main');
    const linked = join(dir, 'linked-base');
    git(repo, 'worktree', 'add', '-q', '-b', 'side', linked);
    const base = realpathSync(linked);
    const before = snapshot(base);
    const mainBefore = snapshot(repo);
    const made = await createWorktree(realGit, base, { from: 'main', name: 'from-linked' });
    expect(made.base).toBe(base);
    expect(existsSync(made.path)).toBe(true);
    expect(snapshot(base)).toEqual(before);
    expect(snapshot(repo)).toEqual(mainBefore);
  });

  test('a failure of git leaves no folder, no branch and no worktree entry', async () => {
    const repo = repoAt('failing');
    mkdirSync(home, { recursive: true });
    writeFileSync(join(home, 'sessions'), 'a file where the folder should go');
    const before = snapshot(repo);
    await expect(createWorktree(realGit, repo, { from: 'main', name: 'doomed' })).rejects.toThrow('Git could not create the worktree');
    expect(git(repo, 'branch', '--list', 'carrier/*').trim()).toBe('');
    expect(git(repo, 'worktree', 'list').trim().split('\n')).toHaveLength(1);
    expect(snapshot(repo)).toEqual(before);
  });

  test('a bare repository and a plain folder are refused', async () => {
    const bare = join(dir, 'refused.git');
    git(dir, 'clone', '-q', '--bare', repoAt('refused-src'), bare);
    await expect(createWorktree(realGit, realpathSync(bare), { from: 'main' })).rejects.toThrow('bare');
    const plain = join(dir, 'refused-plain');
    mkdirSync(plain);
    await expect(createWorktree(realGit, plain, { from: 'main' })).rejects.toThrow('Worktrees need a git repository');
  });
});

describe.skipIf(!enabled)('deleting a session in a worktree, with the real git', () => {
  let home: string;
  beforeAll(() => void (dir = realpathSync(mkdtempSync(join(tmpdir(), 'carrier-del-')))));
  afterAll(() => rmSync(dir, { recursive: true, force: true }));
  beforeEach(() => {
    home = join(dir, `home-${Math.random().toString(36).slice(2)}`);
    vi.stubEnv('CARRIER_HOME', home);
  });
  afterEach(() => void vi.unstubAllEnvs());

  const sessionsOf = () => createSessions({ db: openSessionsDatabase(join(home, 'sessions.db')), agents: [{ name: 'claude', account: 'claude' }], clock: new FakeClock(), runners: { claude: new FakeChatRunner() }, env: {}, git: realGit, projects: fakeProjects(realGit), binaryFound: () => true, ages: () => ({ archiveAfterDays: 15, deleteAfterDays: 30 }), onLiveChange: () => {} });
  const stateOf = (folder: string) => ({ head: git(folder, 'rev-parse', 'HEAD').trim(), status: git(folder, 'status', '--porcelain'), branches: git(folder, 'branch', '--format=%(refname:short)').split('\n').filter((line) => line.startsWith('carrier/') === false).join('\n') });
  /** A session in a worktree with an uncommitted change, an untracked file and one commit nobody else has. */
  async function session(name: string) {
    const base = repoAt(name);
    mkdirSync(home, { recursive: true });
    const s = sessionsOf();
    const { session: opened } = await s.open({ agent: 'claude', folder: base, worktree: { from: 'main', name: 'work' } });
    const { path, branch } = opened.workspace as { path: string; branch: string };
    writeFileSync(join(path, 'committed.txt'), 'c\n');
    git(path, 'add', 'committed.txt');
    git(path, 'commit', '-q', '-m', 'two');
    writeFileSync(join(path, 'a.txt'), 'changed\n');
    writeFileSync(join(path, 'untracked.txt'), 'u\n');
    return { s, id: opened.id, base: realpathSync(base), path, branch };
  }

  test('the preview counts the changes and the commit, and delete removes the folder and the branch and leaves the base as it was', async () => {
    const { s, id, base, path, branch } = await session('with-base');
    const before = stateOf(base);
    expect(await s.deletePreview({ sessionIds: [id] })).toEqual({ sessions: [{ sessionId: id, worktree: { path, branch, dirty: 2, unpushed: 1 } }] });
    git(path, 'update-ref', `refs/remotes/origin/${branch}`, git(path, 'rev-parse', 'HEAD').trim()); // as if it was pushed: nobody else's any more
    expect((await s.deletePreview({ sessionIds: [id] })).sessions[0]!.worktree).toMatchObject({ dirty: 2, unpushed: 0 });
    git(base, 'update-ref', '-d', `refs/remotes/origin/${branch}`);

    await s.delete({ sessionId: id });
    expect(existsSync(path)).toBe(false);
    expect(git(base, 'branch', '--list', branch).trim()).toBe('');
    expect(git(base, 'worktree', 'list').trim().split('\n')).toHaveLength(1);
    expect(stateOf(base)).toEqual(before);
    expect(s.list({}).sessions).toEqual([]);
  });

  test('the default clock pass takes the folder of a session archived and idle 14 days, with its ignored build, and keeps the branch, the unpushed commit and the session; resuming brings the folder back', async () => {
    const base = repoAt('clock-clean');
    writeFileSync(join(base, '.gitignore'), 'build/\n');
    git(base, 'add', '.');
    git(base, 'commit', '-q', '-m', 'ignore');
    mkdirSync(home, { recursive: true });
    const clock = new FakeClock();
    const s = createSessions({ db: openSessionsDatabase(join(home, 'sessions.db')), agents: [{ name: 'claude', account: 'claude' }], clock, runners: { claude: new FakeChatRunner() }, env: {}, git: realGit, projects: fakeProjects(realGit), binaryFound: () => true, ages: () => ({ archiveAfterDays: 15, deleteAfterDays: 30 }), onLiveChange: () => {} });
    const { session: opened } = await s.open({ agent: 'claude', folder: base, worktree: { from: 'main', name: 'parked' } });
    const { path, branch } = opened.workspace as { path: string; branch: string };
    writeFileSync(join(path, 'work.txt'), 'w\n');
    git(path, 'add', '.');
    git(path, 'commit', '-q', '-m', 'work'); // on no remote
    const tip = git(path, 'rev-parse', 'HEAD').trim();
    mkdirSync(join(path, 'build'));
    writeFileSync(join(path, 'build', 'big.bin'), 'x'.repeat(100_000));
    await s.close({ sessionId: opened.id });
    await s.archive({ sessionId: opened.id, archived: true });
    const settings = loadSessionsConfig({});
    if (settings.ok === false) throw new Error('the defaults load');

    clock.time += 13 * 24 * 60 * 60_000;
    await s.applyClock(settings.settings);
    expect(existsSync(path)).toBe(true); // 13 days: not yet
    clock.time += 24 * 60 * 60_000;
    await s.applyClock(settings.settings);
    expect(existsSync(path)).toBe(false);
    expect(git(base, 'rev-parse', branch).trim()).toBe(tip);
    expect(s.list({ archived: true }).sessions.map((one) => one.id)).toEqual([opened.id]);

    await s.resume({ sessionId: opened.id });
    expect(git(path, 'branch', '--show-current').trim()).toBe(branch);
    expect(readFileSync(join(path, 'work.txt'), 'utf8')).toBe('w\n');
    expect(existsSync(join(path, 'build'))).toBe(false);
  });

  test('the clock pass keeps the folder when the worktree HEAD is detached with a commit or mid-rebase, and cleans one on another branch, whose commit the shared clone keeps', async () => {
    const base = repoAt('clock-head');
    mkdirSync(home, { recursive: true });
    const clock = new FakeClock();
    const s = createSessions({ db: openSessionsDatabase(join(home, 'sessions.db')), agents: [{ name: 'claude', account: 'claude' }], clock, runners: { claude: new FakeChatRunner() }, env: {}, git: realGit, projects: fakeProjects(realGit), binaryFound: () => true, ages: () => ({ archiveAfterDays: 15, deleteAfterDays: 30 }), onLiveChange: () => {} });
    const parked = async (name: string) => {
      const { session } = await s.open({ agent: 'claude', folder: base, worktree: { from: 'main', name } });
      await s.close({ sessionId: session.id });
      await s.archive({ sessionId: session.id, archived: true });
      return session.workspace as { path: string; branch: string };
    };
    const commit = (path: string, file: string, text: string) => {
      writeFileSync(join(path, file), text);
      git(path, 'add', '.');
      git(path, 'commit', '-q', '-m', `edit ${file}`);
      return git(path, 'rev-parse', 'HEAD').trim();
    };
    const detached = await parked('detached');
    git(detached.path, 'switch', '-q', '--detach');
    const lost = commit(detached.path, 'only-here.txt', 'x\n'); // held by no branch
    const aside = await parked('aside');
    git(aside.path, 'switch', '-q', '-c', 'other');
    const onOther = commit(aside.path, 'other.txt', 'x\n');
    const rebasing = await parked('rebasing');
    commit(rebasing.path, 'README.md', 'mine\n');
    commit(base, 'README.md', 'theirs\n'); // main moves on the same line
    expect(() => git(rebasing.path, 'rebase', 'main')).toThrow(); // stops on the conflict
    const settled = await parked('settled'); // control: on its branch, nothing to keep
    const settings = loadSessionsConfig({});
    if (settings.ok === false) throw new Error('the defaults load');

    clock.time += 14 * 24 * 60 * 60_000;
    await s.applyClock(settings.settings);
    expect([detached, aside, rebasing, settled].map((w) => existsSync(w.path))).toEqual([true, false, true, false]);
    expect(git(detached.path, 'rev-parse', 'HEAD').trim()).toBe(lost);
    expect(git(base, 'rev-parse', 'other').trim()).toBe(onOther); // the branch lives in the clone, not in the removed folder
  });

  /** A host over the real git with a clock of its own, and sessions parked (closed and archived) in worktrees of `base`; `pass` is the clock's cleanup 14 days later, with the default settings. */
  const parkedHost = (base: string) => {
    mkdirSync(home, { recursive: true });
    const clock = new FakeClock();
    const s = createSessions({ db: openSessionsDatabase(join(home, 'sessions.db')), agents: [{ name: 'claude', account: 'claude' }], clock, runners: { claude: new FakeChatRunner() }, env: {}, git: realGit, projects: fakeProjects(realGit), binaryFound: () => true, ages: () => ({ archiveAfterDays: 15, deleteAfterDays: 30 }), onLiveChange: () => {} });
    const parked = async (name: string) => {
      const { session } = await s.open({ agent: 'claude', folder: base, worktree: { from: 'main', name } });
      await s.close({ sessionId: session.id });
      await s.archive({ sessionId: session.id, archived: true });
      return { id: session.id, ...(session.workspace as { path: string; branch: string }) };
    };
    const pass = async () => {
      const settings = loadSessionsConfig({});
      if (settings.ok === false) throw new Error('the defaults load');
      clock.time += 14 * 24 * 60 * 60_000;
      await s.applyClock(settings.settings);
    };
    return { s, parked, pass };
  };
  const commitIn = (path: string, file: string, text: string) => {
    writeFileSync(join(path, file), text);
    git(path, 'add', '.');
    git(path, 'commit', '-q', '-m', `edit ${file}`);
    return git(path, 'rev-parse', 'HEAD').trim();
  };

  test('the clock pass keeps a worktree whose submodule holds a commit no branch has, though its status is clean', async () => {
    const base = repoAt('clock-sub');
    const source = repoAt('sub-source');
    const { parked, pass } = parkedHost(base);
    const subbed = await parked('subbed');
    const plain = await parked('plain'); // control
    git(subbed.path, '-c', 'protocol.file.allow=always', 'submodule', 'add', '-q', source, 'sub');
    git(subbed.path, 'commit', '-q', '-m', 'add the submodule');
    const inside = commitIn(join(subbed.path, 'sub'), 'inside.txt', 'x\n'); // in the submodule's git dir, which lives in the worktree's own
    git(subbed.path, 'add', 'sub');
    git(subbed.path, 'commit', '-q', '-m', 'move the pointer');
    expect(git(subbed.path, 'status', '--porcelain')).toBe('');
    await pass();
    expect([subbed, plain].map((w) => existsSync(w.path))).toEqual([true, false]);
    expect(git(join(subbed.path, 'sub'), 'rev-parse', 'HEAD').trim()).toBe(inside);
  });

  test('the clock pass keeps a worktree with changes git is told not to see, and one whose git config hides untracked files', async () => {
    const base = repoAt('clock-shadow');
    const { parked, pass } = parkedHost(base);
    const assumed = await parked('assumed');
    const skipped = await parked('skipped');
    const hidden = await parked('hidden');
    const settled = await parked('settled'); // control
    for (const [w, flag] of [[assumed, '--assume-unchanged'], [skipped, '--skip-worktree']] as const) {
      git(w.path, 'update-index', flag, 'a.txt');
      writeFileSync(join(w.path, 'a.txt'), 'only here\n');
      expect(git(w.path, 'status', '--porcelain')).toBe('');
    }
    git(hidden.path, 'config', 'status.showUntrackedFiles', 'no');
    writeFileSync(join(hidden.path, 'notes.md'), 'only here\n');
    expect(git(hidden.path, 'status', '--porcelain')).toBe('');
    await pass();
    expect([assumed, skipped, hidden, settled].map((w) => existsSync(w.path))).toEqual([true, true, true, false]);
    expect(readFileSync(join(assumed.path, 'a.txt'), 'utf8')).toBe('only here\n');
  });

  test('the clock pass keeps a worktree with a commit made on a detached HEAD and then switched back to its branch, and not one whose commits were only amended or rebased', async () => {
    const base = repoAt('clock-dangling');
    const { parked, pass } = parkedHost(base);
    const dangling = await parked('dangling');
    git(dangling.path, 'switch', '-q', '--detach');
    const lost = commitIn(dangling.path, 'only-here.txt', 'x\n');
    git(dangling.path, 'switch', '-q', dangling.branch);
    expect(git(dangling.path, 'status', '--porcelain')).toBe('');
    const rewritten = await parked('rewritten'); // a commit amended and one rebased away: their old versions are in the reflog and held by no branch
    commitIn(rewritten.path, 'one.txt', '1\n');
    git(rewritten.path, 'commit', '-q', '--amend', '-m', 'amended');
    commitIn(rewritten.path, 'two.txt', '2\n');
    commitIn(base, 'moved.txt', 'm\n');
    git(rewritten.path, 'rebase', '-q', 'main');
    const pushed = await parked('pushed'); // a detached commit that a branch holds is safe
    git(pushed.path, 'switch', '-q', '--detach');
    commitIn(pushed.path, 'kept.txt', 'x\n');
    git(pushed.path, 'branch', 'saved');
    git(pushed.path, 'switch', '-q', pushed.branch);
    await pass();
    expect([dangling, rewritten, pushed].map((w) => existsSync(w.path))).toEqual([true, false, false]);
    expect(git(dangling.path, 'cat-file', '-t', lost).trim()).toBe('commit');
  });

  test('a commit made detached and left behind is still found under a long reflog, with no window on it', async () => {
    const base = repoAt('clock-long-reflog');
    const { parked, pass } = parkedHost(base);
    const buried = await parked('buried');
    git(buried.path, 'switch', '-q', '--detach');
    const lost = commitIn(buried.path, 'only-here.txt', 'x\n');
    git(buried.path, 'switch', '-q', buried.branch);
    // 1,100 later entries of HEAD's reflog, written the way git does, so the commit is far from its top
    const log = join(git(buried.path, 'rev-parse', '--absolute-git-dir').trim(), 'logs', 'HEAD');
    const tip = git(buried.path, 'rev-parse', 'HEAD').trim();
    appendFileSync(log, Array.from({ length: 1100 }, () => `${tip} ${tip} Carrier <c@example.com> 1700000000 +0000\tcheckout: moving from a to b\n`).join(''));
    await pass();
    expect(existsSync(buried.path)).toBe(true);
    expect(git(buried.path, 'cat-file', '-t', lost).trim()).toBe('commit');
  });

  test('a folder git cannot read, with no .git or a .git that is a dangling link, is kept with all its files, and a good one beside it is cleaned', async () => {
    const base = repoAt('clock-half');
    const { parked, pass } = parkedHost(base);
    const none = await parked('none');
    const dangling = await parked('dangling-link');
    const good = await parked('good');
    for (const w of [none, dangling]) writeFileSync(join(w.path, 'mine.txt'), 'm');
    rmSync(join(none.path, '.git'));
    rmSync(join(dangling.path, '.git'));
    symlinkSync(join(dir, 'nowhere'), join(dangling.path, '.git'));
    await pass();
    expect([none, dangling, good].map((w) => existsSync(w.path))).toEqual([true, true, false]);
    expect([none, dangling].map((w) => readFileSync(join(w.path, 'mine.txt'), 'utf8'))).toEqual(['m', 'm']);
    expect(git(base, 'worktree', 'list').trim().split('\n')).toHaveLength(3); // registrations stay: the fix is by hand
  });

  test('with the base folder removed first the files left in the worktree folder are counted, and the folder is removed directly', async () => {
    const { s, id, base, path } = await session('no-base');
    rmSync(base, { recursive: true, force: true });
    // a.txt, committed.txt and untracked.txt: the commit went with the base folder, so only the files are counted
    expect((await s.deletePreview({ sessionIds: [id] })).sessions[0]!.worktree).toMatchObject({ dirty: 3, unpushed: 0 });
    await s.delete({ sessionId: id });
    expect(existsSync(path)).toBe(false);
    expect(s.list({}).sessions).toEqual([]);
  });

  test('two sessions that share a commit: the preview of each counts it, since deleting both loses it', async () => {
    const { s, id, base, branch } = await session('shared');
    const { session: twin } = await s.open({ agent: 'claude', folder: base, worktree: { from: branch, name: 'twin' } });
    expect((await s.deletePreview({ sessionIds: [id, twin.id] })).sessions.map((preview) => preview.worktree?.unpushed)).toEqual([1, 1]);
  });

  test('a branch deleted by hand: the preview counts nothing and does not refuse the batch', async () => {
    const { s, id, base, path, branch } = await session('no-branch');
    git(base, 'worktree', 'remove', '--force', path);
    git(base, 'branch', '-D', branch);
    expect((await s.deletePreview({ sessionIds: [id] })).sessions[0]!.worktree).toMatchObject({ dirty: 0, unpushed: 0 });
    await s.delete({ sessionId: id });
    expect(s.list({}).sessions).toEqual([]);
  });

  test('a worktree folder already deleted by hand is forgotten by git and the branch still goes', async () => {
    const { s, id, base, path, branch } = await session('hand');
    rmSync(path, { recursive: true, force: true });
    await s.delete({ sessionId: id });
    expect(git(base, 'branch', '--list', branch).trim()).toBe('');
    expect(git(base, 'worktree', 'list').trim().split('\n')).toHaveLength(1);
  });
});

describe.skipIf(!enabled)('the worktrees of a project, with the real git', () => {
  let home: string;
  beforeAll(() => void (dir = realpathSync(mkdtempSync(join(tmpdir(), 'carrier-pw-')))));
  afterAll(() => rmSync(dir, { recursive: true, force: true }));
  beforeEach(() => {
    home = join(dir, `home-${Math.random().toString(36).slice(2)}`);
    mkdirSync(home, { recursive: true });
    vi.stubEnv('CARRIER_HOME', home);
  });
  afterEach(() => void vi.unstubAllEnvs());

  const db = () => openSessionsDatabase(join(home, 'sessions.db'));
  const sessionsOf = (sessionsDb = db(), extra: Partial<LiveSessionsDeps> = {}) => createSessions({ db: sessionsDb, agents: [{ name: 'claude', account: 'claude' }], clock: new FakeClock(), runners: { claude: new FakeChatRunner() }, env: {}, git: realGit, projects: fakeProjects(realGit), binaryFound: () => true, ages: () => ({ archiveAfterDays: 15, deleteAfterDays: 30 }), onLiveChange: () => {}, ...extra });

  test('lists the main clone and every worktree git reports for it, wherever it lives, with its kind, joined to its session, with its activity and its integration, a vanished folder left out', async () => {
    const sessionsDb = db();
    const s = sessionsOf(sessionsDb);
    const base = repoAt('project');
    const open = async (name: string, { live = false } = {}) => {
      const { session } = await s.open({ agent: 'claude', folder: base, worktree: { from: 'main', name } });
      if (live === false) await s.close({ sessionId: session.id });
      return { id: session.id, ...(session.workspace as { path: string; branch: string }) };
    };
    const names = ['clean', 'pushed', 'ahead', 'dirty', 'merged', 'merged-empty', 'pr-open', 'pr-draft', 'pr-closed', 'orphan', 'adrift', 'held', 'gone'];
    const made: Record<string, Awaited<ReturnType<typeof open>>> = {};
    for (const name of names) made[name] = await open(name); // one after another: each makes a worktree of the same repository
    const live = await open('live', { live: true });
    const commit = (entry: { path: string }, message: string) => git(entry.path, 'commit', '-q', '--allow-empty', '-m', message);
    const publish = (entry: { path: string; branch: string }) => git(entry.path, 'update-ref', `refs/remotes/origin/${entry.branch}`, git(entry.path, 'rev-parse', 'HEAD').trim());
    const saved = (entry: { id: string }, prState: 'open' | 'draft' | 'merged' | 'closed', number: number) => sessionsDb.update(sessions).set({ prState, prNumber: number, prUrl: `https://github.com/acme/app/pull/${number}`, prRepo: 'acme/app' }).where(eq(sessions.id, entry.id)).run();
    commit(made['pushed']!, 'pushed');
    publish(made['pushed']!);
    commit(made['ahead']!, 'mine'); // a commit no other branch holds
    writeFileSync(join(made['dirty']!.path, 'a.txt'), 'changed\n');
    commit(made['merged']!, 'squashed on GitHub'); // not on any remote branch either, but its pull request is merged
    saved(made['merged']!, 'merged', 41);
    saved(made['merged-empty']!, 'merged', 42); // its HEAD is in main too: the pull request still wins
    for (const [name, prState, number] of [['pr-open', 'open', 43], ['pr-draft', 'draft', 44], ['pr-closed', 'closed', 45]] as const) {
      commit(made[name]!, name);
      publish(made[name]!);
      saved(made[name]!, prState, number);
    }
    for (const name of ['orphan', 'adrift', 'held']) sessionsDb.delete(sessions).where(eq(sessions.id, made[name]!.id)).run();
    for (const name of ['orphan', 'adrift', 'held']) git(made[name]!.path, 'checkout', '-q', '--detach'); // no branch to hold commits
    commit(made['adrift']!, 'held by no branch');
    commit(made['held']!, 'held by a branch');
    git(base, 'branch', 'keeps-held', git(made['held']!.path, 'rev-parse', 'HEAD').trim());
    rmSync(made['gone']!.path, { recursive: true, force: true }); // git still lists the folder until it prunes
    // the worktrees git lists that are not a session's: the person's own anywhere else, an epic's and a reviewer's under the engine's folders
    const own = join(dir, `elsewhere-${Math.random().toString(36).slice(2)}`);
    const epic = join(home, 'engine', 'worktrees', 'epic-7', 'project');
    const reviewer = join(home, 'engine', 'reviews', 'project', '7');
    git(base, 'worktree', 'add', '-q', '-b', 'mine', own);
    for (const path of [epic, reviewer]) git(base, 'worktree', 'add', '-q', '--detach', path, 'main');
    // the remote default branch: origin/HEAD points at origin/main, which is where main is
    git(base, 'update-ref', 'refs/remotes/origin/main', git(base, 'rev-parse', 'main').trim());
    git(base, 'symbolic-ref', 'refs/remotes/origin/HEAD', 'refs/remotes/origin/main');

    const { main, worktrees } = await worktreesOf(s, base);
    const found = Object.fromEntries(worktrees.map((entry) => [entry.path, entry]));
    const of = (entry: { path: string }) => found[entry.path];
    // the project's only commit is held by remote branches
    expect(main).toEqual({ path: realpathSync(base), branch: 'main', state: 'clean' });
    expect(Object.keys(found).sort()).toEqual([...names.filter((name) => name !== 'gone').map((name) => made[name]!), live].map((entry) => entry.path).concat(realpathSync(own), realpathSync(epic), realpathSync(reviewer)).sort());
    // a session's has its session; one under the engine's worktrees folder is an epic's, under its reviews folder a reviewer's, and any other with no session is the person's own
    expect(of(made['clean']!)).toMatchObject({ kind: 'session' });
    expect(of(made['orphan']!)).toMatchObject({ kind: 'session', session: null });
    expect(of({ path: realpathSync(epic) })).toMatchObject({ kind: 'epic', branch: null, session: null });
    expect(of({ path: realpathSync(reviewer) })).toMatchObject({ kind: 'reviewer', branch: null, session: null });
    expect(of({ path: realpathSync(own) })).toMatchObject({ kind: 'own', branch: 'mine', session: null });
    expect(of(made['clean']!)).toMatchObject({ branch: made['clean']!.branch, session: { id: made['clean']!.id }, activity: null, integration: 'inMain', pullRequest: null });
    expect(of(made['pushed']!)).toMatchObject({ activity: null, integration: 'pushed', pullRequest: null });
    expect(of(made['ahead']!)).toMatchObject({ activity: null, integration: 'notPushed' });
    // uncommitted changes are an activity, and what is in main is said apart from it
    expect(of(made['dirty']!)).toMatchObject({ activity: 'uncommitted', integration: 'inMain' });
    expect(of(live)).toMatchObject({ activity: 'sessionOpen', integration: 'inMain' });
    // a merged pull request wins over what main holds, and links
    expect(of(made['merged']!)).toMatchObject({ integration: 'merged', pullRequest: { number: 41, url: 'https://github.com/acme/app/pull/41' } });
    expect(of(made['merged-empty']!)).toMatchObject({ integration: 'merged', pullRequest: { number: 42, url: 'https://github.com/acme/app/pull/42' } });
    expect(of(made['pr-open']!)).toMatchObject({ integration: 'prOpen', pullRequest: { number: 43 } });
    expect(of(made['pr-draft']!)).toMatchObject({ integration: 'prOpen', pullRequest: { number: 44 } });
    expect(of(made['pr-closed']!)).toMatchObject({ integration: 'prClosed', pullRequest: { number: 45 } });
    // an orphan has no session, and its age is the folder's modification time
    expect(of(made['orphan']!)).toMatchObject({ branch: null, session: null, activity: null, integration: 'inMain', pullRequest: null, lastActiveAt: statSync(made['orphan']!.path).mtimeMs });
    // a detached HEAD: its commit that no branch holds is not pushed, and one a branch holds is not
    expect(of(made['adrift']!)).toMatchObject({ branch: null, integration: 'notPushed' });
    expect(of(made['held']!)).toMatchObject({ branch: null, integration: 'pushed' });
    // with a session the age is its last activity
    expect(of(made['clean']!)?.lastActiveAt).toBe(sessionsDb.select().from(sessions).where(eq(sessions.id, made['clean']!.id)).get()!.lastActiveAt);
    // the reply has no `state` for a worktree
    expect(Object.keys(of(made['clean']!)!).sort()).toEqual(['activity', 'branch', 'integration', 'kind', 'lastActiveAt', 'path', 'pullRequest', 'session']);
    // the main clone: a commit no remote holds is not pushed, a changed file is uncommitted (and wins over it)
    git(base, 'commit', '-q', '--allow-empty', '-m', 'local only');
    expect((await worktreesOf(s, base)).main.state).toBe('notPushed');
    writeFileSync(join(base, 'a.txt'), 'changed\n');
    expect((await worktreesOf(s, base)).main.state).toBe('uncommitted');
  });

  test('no worktree is in main without origin/HEAD, or when it points at a branch that is not there', async () => {
    const { sessionsDb, s, base, made } = await projectWith(['fresh', 'work']);
    git(made['work']!.path, 'commit', '-q', '--allow-empty', '-m', 'work');
    git(made['work']!.path, 'update-ref', `refs/remotes/origin/${made['work']!.branch}`, git(made['work']!.path, 'rev-parse', 'HEAD').trim());
    const integrations = async () => Object.fromEntries((await worktreesOf(s, base)).worktrees.map((entry) => [entry.session?.id, entry.integration]));
    // no origin/HEAD: the host does not guess main
    expect(await integrations()).toEqual({ [made['fresh']!.id]: 'pushed', [made['work']!.id]: 'pushed' });
    // origin/HEAD that points nowhere says nothing either
    git(base, 'symbolic-ref', 'refs/remotes/origin/HEAD', 'refs/remotes/origin/main');
    expect(await integrations()).toEqual({ [made['fresh']!.id]: 'pushed', [made['work']!.id]: 'pushed' });
    // once the remote default branch is there, the worktree that never had work is in main and the one with a commit of its own is not
    git(base, 'update-ref', 'refs/remotes/origin/main', git(base, 'rev-parse', 'main').trim());
    expect(await integrations()).toEqual({ [made['fresh']!.id]: 'inMain', [made['work']!.id]: 'pushed' });
    expect(sessionsDb.select().from(sessions).all()).toHaveLength(2);
  });

  test('a worktree with no commit yet or whose folder went is not in main, and a folder git cannot read still refuses', async () => {
    const base = repoAt('in-main-edges');
    const tip = git(base, 'rev-parse', 'main').trim();
    const made = await createWorktree(realGit, base, { from: 'main', name: 'edges' });
    expect(await isAncestor(realGit, made.path, tip)).toBe(true);
    // HEAD on a branch with no commit yet, as `git worktree add --orphan` leaves it
    const orphan = join(dir, 'orphan-worktree');
    git(base, 'worktree', 'add', '-q', '--orphan', '-b', 'orphan', orphan);
    expect(await isAncestor(realGit, orphan, tip)).toBe(false);
    // the folder removed while the page was reading
    rmSync(made.path, { recursive: true });
    expect(await isAncestor(realGit, made.path, tip)).toBe(false);
    // a folder that is there but is not a repository is a failure, not an answer
    const plain = join(dir, 'in-main-plain');
    mkdirSync(plain);
    await expect(isAncestor(realGit, plain, tip)).rejects.toMatchObject({ code: 'worktree.unreadable' });
  });

  /** A project with one session per name, each in its own worktree and closed unless `live`. */
  const projectWith = async (names: string[], live: string[] = []) => {
    const sessionsDb = db();
    const s = sessionsOf(sessionsDb);
    const base = repoAt(`project-${Math.random().toString(36).slice(2)}`);
    const made: Record<string, { id: string; path: string; branch: string }> = {};
    for (const name of names) {
      const { session } = await s.open({ agent: 'claude', folder: base, worktree: { from: 'main', name } });
      if (live.includes(name) === false) await s.close({ sessionId: session.id });
      made[name] = { id: session.id, ...(session.workspace as { path: string; branch: string }) };
    }
    return { sessionsDb, s, base, made };
  };
  const merge = (sessionsDb: ReturnType<typeof db>, id: string) => sessionsDb.update(sessions).set({ prState: 'merged' }).where(eq(sessions.id, id)).run();

  test('removing a worktree takes only its folder (ignored files too): the branch and its commits and the session stay, and the next message of the session brings the folder back', async () => {
    const { sessionsDb, s, base, made } = await projectWith(['gone-soon']);
    const { id, path, branch } = made['gone-soon']!;
    writeFileSync(join(path, 'work.txt'), 'w\n');
    git(path, 'add', '.');
    git(path, 'commit', '-q', '-m', 'work');
    const tip = git(path, 'rev-parse', 'HEAD').trim();
    mkdirSync(join(path, 'node_modules'));
    writeFileSync(join(path, 'node_modules', 'big.bin'), 'x'); // untracked but ignored through info/exclude below
    writeFileSync(join(base, '.git', 'info', 'exclude'), 'node_modules/\n');

    await s.removeProjectWorktree({ folder: base, path });
    expect(existsSync(path)).toBe(false);
    expect(git(base, 'rev-parse', branch).trim()).toBe(tip);
    expect(sessionsDb.select().from(sessions).where(eq(sessions.id, id)).get()).toMatchObject({ worktreePath: path, worktreeBranch: branch });
    expect((await worktreesOf(s, base)).worktrees).toEqual([]);

    await s.resume({ sessionId: id });
    expect(git(path, 'branch', '--show-current').trim()).toBe(branch);
    expect(readFileSync(join(path, 'work.txt'), 'utf8')).toBe('w\n');
    expect(existsSync(join(path, 'node_modules'))).toBe(false);
  });

  test('removing is refused with its reason for a worktree whose session is open, one with uncommitted changes and one the project does not list, and nothing is touched', async () => {
    const { s, base, made } = await projectWith(['open', 'dirty', 'fine'], ['open']);
    writeFileSync(join(made['dirty']!.path, 'a.txt'), 'changed\n');
    await expect(s.removeProjectWorktree({ folder: base, path: made['open']!.path })).rejects.toThrow('Its session is open');
    await expect(s.removeProjectWorktree({ folder: base, path: made['dirty']!.path })).rejects.toThrow('It has uncommitted changes');
    await expect(s.removeProjectWorktree({ folder: base, path: join(dir, 'not-listed') })).rejects.toThrow('That is not a worktree of this project');
    expect([made['open'], made['dirty']].map((entry) => existsSync(entry!.path))).toEqual([true, true]);
    expect(readFileSync(join(made['dirty']!.path, 'a.txt'), 'utf8')).toBe('changed\n');
    // what is not blocked goes by hand, merged or not
    await s.removeProjectWorktree({ folder: base, path: made['fine']!.path });
    expect(existsSync(made['fine']!.path)).toBe(false);
  });

  test('an epic\'s, a reviewer\'s and the person\'s own worktree are never removed or cleaned up, even when they read as In main, and a session\'s still is', async () => {
    const { s, base, made } = await projectWith(['done']);
    const own = join(dir, `own-${Math.random().toString(36).slice(2)}`);
    const epic = join(home, 'engine', 'worktrees', 'epic-9', 'project');
    const reviewer = join(home, 'engine', 'reviews', 'project', '9');
    git(base, 'worktree', 'add', '-q', '-b', 'mine', own, 'main');
    for (const path of [epic, reviewer]) git(base, 'worktree', 'add', '-q', '--detach', path, 'main'); // freshly made: no commit of its own, so In main
    git(base, 'update-ref', 'refs/remotes/origin/main', git(base, 'rev-parse', 'main').trim());
    git(base, 'symbolic-ref', 'refs/remotes/origin/HEAD', 'refs/remotes/origin/main');
    const listed = (await worktreesOf(s, base)).worktrees;
    expect(listed.filter(({ path }) => path !== made['done']!.path).map(({ kind, integration }) => [kind, integration]).sort()).toEqual([['epic', 'inMain'], ['own', 'inMain'], ['reviewer', 'inMain']]);
    const preview = await s.previewProjectCleanup({ folder: base });
    expect(preview.removed.map((entry) => entry.path)).toEqual([made['done']!.path]);
    expect(await s.cleanProjectWorktrees({ folder: base })).toEqual(preview);
    expect([own, epic, reviewer].map((path) => existsSync(path))).toEqual([true, true, true]);
    for (const path of [own, epic, reviewer]) await expect(s.removeProjectWorktree({ folder: base, path: realpathSync(path) })).rejects.toThrow('That is not a worktree of this project');
    expect([own, epic, reviewer].map((path) => existsSync(path))).toEqual([true, true, true]);
  });

  test('a worktree with no session can be removed by hand, and is never in the clean-up', async () => {
    const { sessionsDb, s, base, made } = await projectWith(['orphan']);
    sessionsDb.delete(sessions).where(eq(sessions.id, made['orphan']!.id)).run();
    git(base, 'update-ref', 'refs/remotes/origin/main', git(base, 'rev-parse', 'main').trim()); // its HEAD is in main, and still it is not taken
    git(base, 'symbolic-ref', 'refs/remotes/origin/HEAD', 'refs/remotes/origin/main');
    expect(await s.cleanProjectWorktrees({ folder: base })).toEqual({ removed: [], skipped: [] });
    expect(existsSync(made['orphan']!.path)).toBe(true);
    await s.removeProjectWorktree({ folder: base, path: made['orphan']!.path });
    expect(existsSync(made['orphan']!.path)).toBe(false);
    expect(git(base, 'branch', '--list', made['orphan']!.branch).trim()).toBe(made['orphan']!.branch);
  });

  test('the clean-up lists the worktrees with a session that are merged or in main and nothing blocks, with their size, and the blocked ones with the reason, and removing takes the first only', async () => {
    const { sessionsDb, s, base, made } = await projectWith(['done', 'done-too', 'in-main', 'busy', 'wip', 'wip-main', 'unmerged', 'orphan'], ['busy']);
    writeFileSync(join(base, '.git', 'info', 'exclude'), '*.bin\n');
    writeFileSync(join(made['done']!.path, 'big.bin'), 'x'.repeat(100_000)); // ignored: not uncommitted work
    writeFileSync(join(made['wip']!.path, 'a.txt'), 'changed\n');
    writeFileSync(join(made['wip-main']!.path, 'a.txt'), 'changed\n');
    for (const name of ['done', 'done-too', 'busy', 'wip']) merge(sessionsDb, made[name]!.id);
    // `unmerged` has a commit of its own that no remote holds: neither merged nor in main
    git(made['unmerged']!.path, 'commit', '-q', '--allow-empty', '-m', 'mine');
    // `orphan` has no session, and its HEAD is in main: never taken
    sessionsDb.delete(sessions).where(eq(sessions.id, made['orphan']!.id)).run();
    // the remote default branch is where main is, so every worktree that never had a commit of its own is in main
    git(base, 'update-ref', 'refs/remotes/origin/main', git(base, 'rev-parse', 'main').trim());
    git(base, 'symbolic-ref', 'refs/remotes/origin/HEAD', 'refs/remotes/origin/main');

    const preview = await s.previewProjectCleanup({ folder: base });
    expect(preview.removed.map((entry) => entry.path).sort()).toEqual([made['done']!.path, made['done-too']!.path, made['in-main']!.path].sort());
    expect(preview.removed.find((entry) => entry.path === made['done']!.path)!.bytes).toBeGreaterThanOrEqual(100_000);
    const byPath = (a: { path: string }, b: { path: string }) => a.path.localeCompare(b.path);
    expect(preview.skipped.sort(byPath)).toEqual(
      [
        { path: made['busy']!.path, reason: 'Its session is open', code: 'worktree.sessionOpen', params: {} },
        { path: made['wip']!.path, reason: 'It has uncommitted changes', code: 'worktree.uncommitted', params: {} },
        { path: made['wip-main']!.path, reason: 'It has uncommitted changes', code: 'worktree.uncommitted', params: {} },
      ].sort(byPath),
    );
    expect(Object.values(made).every((entry) => existsSync(entry.path))).toBe(true); // a preview removes nothing

    expect(await s.cleanProjectWorktrees({ folder: base })).toEqual(preview);
    expect(Object.fromEntries(Object.entries(made).map(([name, entry]) => [name, existsSync(entry.path)]))).toEqual({ done: false, 'done-too': false, 'in-main': false, busy: true, wip: true, 'wip-main': true, unmerged: true, orphan: true });
    // the branches and the sessions stay
    expect(git(base, 'branch', '--list', 'carrier/done*', 'carrier/in-main').trim().split('\n').map((line) => line.trim()).sort()).toEqual(['carrier/done', 'carrier/done-too', 'carrier/in-main']);
    expect(sessionsDb.select().from(sessions).where(eq(sessions.id, made['in-main']!.id)).get()).toBeDefined();
  });

  describe('the pull request state is asked when the page opens', () => {
    const merged = (number: number): PullRequestInfo => ({ number, url: `https://github.com/acme/app/pull/${number}`, state: 'merged', checks: null });
    /** Sessions that saved their pull request with a state the sweep would not ask again yet (checked just now); `archive` ones are archived. */
    const savedProject = async (saved: Record<string, 'open' | 'draft' | 'merged' | 'closed' | null>, archive: string[] = []) => {
      const pulls = new FakePulls();
      const clock = new FakeClock();
      clock.time = 5_000;
      const { sessionsDb, base, made } = await projectWith(Object.keys(saved));
      const s = sessionsOf(sessionsDb, { pulls, clock });
      let number = 40;
      for (const [name, prState] of Object.entries(saved)) {
        number += 1;
        if (prState !== null) sessionsDb.update(sessions).set({ prState, prNumber: number, prUrl: `https://github.com/acme/app/pull/${number}`, prRepo: 'acme/app', prCheckedAt: clock.now() }).where(eq(sessions.id, made[name]!.id)).run();
        if (archive.includes(name)) await s.archive({ sessionId: made[name]!.id, archived: true });
      }
      const stateOf = (name: string) => sessionsDb.select().from(sessions).where(eq(sessions.id, made[name]!.id)).get()!.prState;
      return { sessionsDb, pulls, s, base, made, stateOf };
    };
    beforeEach(() => void (logged.length = 0));

    test('an archived session saved as open whose pull request is merged is listed as merged, saved so, and the open and draft ones are asked in one request whatever the age of their state', async () => {
      const { pulls, s, base, made, stateOf } = await savedProject({ gone: 'open', drafty: 'draft', still: 'open', done: 'merged', shut: 'closed', bare: null }, ['gone']);
      pulls.answers['acme/app#41'] = merged(41);
      const integrations = async () => Object.fromEntries((await worktreesOf(s, base)).worktrees.map((entry) => [entry.session?.id, [entry.integration, entry.pullRequest?.number ?? null]]));
      expect(await integrations()).toEqual({
        [made['gone']!.id]: ['merged', 41],
        [made['drafty']!.id]: ['prOpen', 42],
        [made['still']!.id]: ['prOpen', 43],
        [made['done']!.id]: ['merged', 44],
        [made['shut']!.id]: ['prClosed', 45],
        [made['bare']!.id]: ['pushed', null],
      });
      expect(pulls.asked).toEqual([['acme/app#41', 'acme/app#42', 'acme/app#43']]);
      expect(stateOf('gone')).toBe('merged');
      // asked again, so a state that changed later is seen when the page opens again, and the merged one is final and not asked
      expect(await s.previewProjectCleanup({ folder: base })).toMatchObject({ removed: expect.arrayContaining([expect.objectContaining({ path: made['gone']!.path })]) });
      expect(pulls.asked).toEqual([['acme/app#41', 'acme/app#42', 'acme/app#43'], ['acme/app#42', 'acme/app#43']]);
    });

    test('clean-up with and without run asks the open ones too, and takes the worktree whose pull request merged since it was saved', async () => {
      const { pulls, s, base, made, stateOf } = await savedProject({ gone: 'open', kept: 'open' }, ['gone']);
      pulls.answers['acme/app#41'] = merged(41);
      expect((await s.previewProjectCleanup({ folder: base })).removed.map((entry) => entry.path)).toEqual([made['gone']!.path]);
      expect(existsSync(made['gone']!.path)).toBe(true);
      expect((await s.cleanProjectWorktrees({ folder: base })).removed.map((entry) => entry.path)).toEqual([made['gone']!.path]);
      expect(existsSync(made['gone']!.path)).toBe(false);
      expect(pulls.asked).toEqual([['acme/app#41', 'acme/app#42'], ['acme/app#42']]); // the merged one is final: the run asks only for what is still open
      expect(stateOf('gone')).toBe('merged');
    });

    test('when GitHub cannot answer the saved state is shown, the listing succeeds and the failure is logged', async () => {
      const { pulls, s, base, made, stateOf } = await savedProject({ gone: 'open' }, ['gone']);
      pulls.failure = new Error('gh is not logged in');
      const { worktrees } = await worktreesOf(s, base);
      expect(worktrees.map((entry) => [entry.session?.id, entry.integration])).toEqual([[made['gone']!.id, 'prOpen']]);
      expect(stateOf('gone')).toBe('open');
      expect(logged.filter(({ level }) => level === 'warn').map(({ args }) => JSON.stringify(args))).toEqual([expect.stringContaining('gh is not logged in')]);
      expect(await s.previewProjectCleanup({ folder: base })).toEqual({ removed: [], skipped: [] });
    });

    test('a project with no session holding an open pull request makes no request', async () => {
      const { pulls, s, base } = await savedProject({ done: 'merged', shut: 'closed', bare: null }, ['done']);
      await worktreesOf(s, base);
      await s.previewProjectCleanup({ folder: base });
      expect(pulls.asked).toEqual([]);
      expect(logged.filter(({ level }) => level === 'warn')).toEqual([]);
    });
  });

  test('a folder that is not a repository is refused in words', async () => {
    const plain = join(dir, 'plain-pw');
    mkdirSync(plain);
    await expect(worktreesOf(sessionsOf(), plain)).rejects.toThrow('Git could not list the worktrees of this folder');
  });

  test('a folder that was not a repository and becomes one answers the repository\'s page from then on', async () => {
    const folder = join(dir, 'becomes-pw');
    mkdirSync(folder);
    const s = sessionsOf();
    await expect(worktreesOf(s, folder)).rejects.toThrow('Git could not list the worktrees of this folder');
    git(folder, 'init', '-q', '-b', 'main');
    writeFileSync(join(folder, 'a.txt'), 'a\n');
    git(folder, 'add', '.');
    git(folder, 'commit', '-q', '-m', 'one');
    expect(await worktreesOf(s, folder)).toEqual({ main: { path: realpathSync(folder), branch: 'main', state: 'notPushed' }, worktrees: [] });
  });

  describe('deleteProjectFolder', () => {
    /** A project of origin `cloned` in the projects folder (`dir`, by sessions.json) with two session worktrees, one of them with a commit nothing else holds. */
    async function project() {
      writeFileSync(join(home, 'sessions.json'), JSON.stringify({ projectsFolder: dir }));
      const sessionsDb = db();
      const s = sessionsOf(sessionsDb);
      const base = repoAt(`deletable-${Math.random().toString(36).slice(2)}`);
      writeFileSync(join(home, 'projects.json'), JSON.stringify({ projects: [{ path: base, origin: 'cloned', icon: { image: 'x.png' } }] }));
      const made = async (name: string) => {
        const { session } = await s.open({ agent: 'claude', folder: base, worktree: { from: 'main', name } });
        await s.close({ sessionId: session.id });
        return { id: session.id, ...(session.workspace as { path: string; branch: string }) };
      };
      return { s, base, one: await made('one'), two: await made('two') };
    }
    const entries = () => JSON.parse(readFileSync(join(home, 'projects.json'), 'utf8')).projects as unknown[];

    test('a project whose only commit no remote holds is not deleted, and the reasons are told', async () => {
      const { s, base, one } = await project();
      expect(await s.deleteProjectFolder({ path: base })).toEqual({ deleted: false, blockers: [{ path: base, kind: 'main', reason: 'notPushed' }] });
      expect(existsSync(base) && existsSync(one.path)).toBe(true);
      expect(entries()).toHaveLength(1);
    });

    test('a worktree with uncommitted changes or a commit nothing else holds, and a main clone with an untracked file, stop it; nothing is removed', async () => {
      const { s, base, one, two } = await project();
      git(base, 'update-ref', 'refs/remotes/origin/main', git(base, 'rev-parse', 'main').trim());
      writeFileSync(join(one.path, 'a.txt'), 'changed\n');
      git(two.path, 'commit', '-q', '--allow-empty', '-m', 'mine');
      writeFileSync(join(base, 'untracked.txt'), 'x');
      const reply = (await s.deleteProjectFolder({ path: base })) as { deleted: false; blockers: unknown[] };
      expect(reply.blockers).toEqual([
        { path: base, kind: 'main', reason: 'uncommitted' },
        { path: one.path, kind: 'worktree', reason: 'uncommitted' },
        { path: two.path, kind: 'worktree', reason: 'notPushed' },
      ]);
      expect(existsSync(one.path) && existsSync(two.path) && existsSync(base)).toBe(true);
    });

    test('a clean project with the commit on a remote branch is deleted, its session worktrees outside it are removed through git and its entry goes', async () => {
      const { s, base, one, two } = await project();
      git(base, 'update-ref', 'refs/remotes/origin/main', git(base, 'rev-parse', 'main').trim());
      expect(await s.deleteProjectFolder({ path: base })).toEqual({ deleted: true, path: base, removedWorktrees: [one.path, two.path].sort(), leftWorktrees: [] });
      expect(existsSync(base) || existsSync(one.path) || existsSync(two.path)).toBe(false);
      expect(entries()).toEqual([]);
    });

    test('a link to the project in the projects folder is not followed, nor is a project folder reached through a link out of it', async () => {
      const { s, base } = await project();
      const outside = realpathSync(mkdtempSync(join(tmpdir(), 'carrier-out-')));
      try {
        const link = join(dir, `link-${Math.random().toString(36).slice(2)}`);
        symlinkSync(outside, link);
        writeFileSync(join(outside, 'precious.txt'), 'keep');
        writeFileSync(join(home, 'projects.json'), JSON.stringify({ projects: [{ path: base, origin: 'cloned' }, { path: link, origin: 'created' }] }));
        await expect(s.deleteProjectFolder({ path: link })).rejects.toMatchObject({ code: 'project.folderIsLink' });
        expect(readFileSync(join(outside, 'precious.txt'), 'utf8')).toBe('keep');
      } finally {
        rmSync(outside, { recursive: true, force: true });
      }
    });
  });
});

describe.skipIf(!enabled)('turn snapshots, with the real git', () => {
  beforeAll(() => void (dir = realpathSync(mkdtempSync(join(tmpdir(), 'carrier-snap-')))));
  afterAll(() => rmSync(dir, { recursive: true, force: true }));
  // no identity and no ignore file of the person's: the host's own commands must do without them
  beforeEach(() => {
    vi.stubEnv('GIT_CONFIG_GLOBAL', '/dev/null');
    vi.stubEnv('GIT_CONFIG_SYSTEM', '/dev/null');
    vi.stubEnv('CARRIER_HOME', join(dir, 'home'));
  });
  afterEach(() => void vi.unstubAllEnvs());

  const status = (folder: string) => git(folder, 'status', '--porcelain', '-uall');
  const files = (repo: string, ref: string) => git(repo, '-c', 'core.quotePath=false', 'ls-tree', '-r', '--name-only', ref).split('\n').filter(Boolean);
  const write = (repo: string, path: string, content: string | Buffer = `${path}\n`) => writeFileSync(join(repo, path), content);
  /** A repository with a commit, then every kind of change on top of it, one of them staged. */
  const dirtyRepo = (name: string) => {
    const repo = repoAt(name);
    write(repo, '.gitignore', 'ignored.txt\nbuild/\n');
    write(repo, 'gone.txt');
    write(repo, 'run.sh');
    write(repo, 'image.bin', Buffer.from([0, 1, 2, 3]));
    write(repo, 'with space.txt');
    mkdirSync(join(repo, 'sub'));
    write(repo, 'sub/deep.txt');
    git(repo, 'add', '.');
    git(repo, 'commit', '-q', '-m', 'two');
    rmSync(join(repo, 'gone.txt'));
    chmodSync(join(repo, 'run.sh'), 0o755);
    write(repo, 'image.bin', Buffer.from([0, 9, 9, 9]));
    write(repo, 'with space.txt', 'changed\n');
    write(repo, 'a.txt', 'staged\n');
    git(repo, 'add', 'a.txt');
    symlinkSync('a.txt', join(repo, 'link'));
    write(repo, 'new file ñ.txt');
    write(repo, 'sub/new.txt');
    write(repo, 'ignored.txt');
    mkdirSync(join(repo, 'build'));
    write(repo, 'build/out.js');
    return repo;
  };

  test('the commit sits on HEAD with the modified, deleted and untracked files and no ignored one, and the person\'s index and tree are untouched', async () => {
    const repo = dirtyRepo('take');
    // the mtime is read first, and neither read refreshes the index itself
    const state = () => ({ mtime: statSync(join(repo, '.git', 'index')).mtimeMs, staged: git(repo, 'diff', '--cached'), status: git(repo, '--no-optional-locks', 'status', '--porcelain') });
    const before = state();
    // from a folder inside the repository: the whole of it is kept
    const taken = await takeSnapshot(realGit, join(repo, 'sub'), 's1', 1);
    expect(taken).toEqual({ ref: 'refs/carrier/snapshots/s1/1', leftOut: [] });
    expect(state()).toEqual(before);
    expect(git(repo, 'rev-parse', `${taken!.ref}^`)).toBe(git(repo, 'rev-parse', 'HEAD'));
    expect(files(repo, taken!.ref).sort()).toEqual(['.gitignore', 'a.txt', 'image.bin', 'link', 'new file ñ.txt', 'run.sh', 'sub/deep.txt', 'sub/new.txt', 'with space.txt']);
    expect(git(repo, 'show', `${taken!.ref}:a.txt`)).toBe('staged\n');
  });

  test('an untracked file over 10 MB is left out, one an earlier snapshot had too, and so is one ignored since', async () => {
    const repo = repoAt('big');
    write(repo, 'grows [1].bin', 'small');
    write(repo, 'later-ignored.txt');
    const first = await takeSnapshot(realGit, repo, 's1', 1);
    expect(files(repo, first!.ref).sort()).toEqual(['a.txt', 'grows [1].bin', 'later-ignored.txt']);
    truncateSync(join(repo, 'grows [1].bin'), MAX_UNTRACKED_BYTES + 1);
    write(repo, '.gitignore', 'later-ignored.txt\n');
    const second = await takeSnapshot(realGit, repo, 's1', 2);
    expect(second!.leftOut).toEqual(['grows [1].bin']);
    expect(files(repo, second!.ref).sort()).toEqual(['.gitignore', 'a.txt']);
  });

  test('restored on a worktree cut from its HEAD, the status is the source\'s, with nothing staged', async () => {
    const repo = dirtyRepo('restore');
    git(repo, 'reset', '-q'); // what was staged is not staged in a restore
    const taken = await takeSnapshot(realGit, repo, 's1', 1);
    // as a fork cuts it: from the commit under the snapshot, recording the branch the source is on
    const made = await createWorktree(realGit, repo, { name: 'fork', at: `${taken!.ref}^` });
    const worktree = made.path;
    expect(made).toMatchObject({ branch: 'carrier/fork', from: git(repo, 'branch', '--show-current').trim() });
    expect(git(worktree, 'rev-parse', 'HEAD')).toBe(git(repo, 'rev-parse', 'HEAD'));
    await restoreSnapshot(realGit, worktree, taken!.ref);
    expect(status(worktree)).toBe(status(repo));
    expect(status(worktree)).toContain(' D gone.txt');
    expect(readFileSync(join(worktree, 'image.bin'))).toEqual(readFileSync(join(repo, 'image.bin')));
    expect(statSync(join(worktree, 'run.sh')).mode & 0o111).not.toBe(0);
    expect(readlinkSync(join(worktree, 'link'))).toBe('a.txt');
  });

  test('a folder that is not a repository and a repository with no commit have none, and a git failure throws and leaves the next one able to run', async () => {
    const plain = join(dir, 'not-a-repo');
    mkdirSync(plain);
    expect(await takeSnapshot(realGit, plain, 's1', 1)).toBeNull();
    const empty = join(dir, 'empty');
    mkdirSync(empty);
    git(empty, 'init', '-q');
    expect(await takeSnapshot(realGit, empty, 's1', 1)).toBeNull();
    const repo = repoAt('locked');
    write(join(repo, '.git'), 'carrier-index-s1.lock', ''); // what a git killed halfway leaves
    await expect(takeSnapshot(realGit, repo, 's1', 1)).rejects.toThrow('git read-tree failed');
    expect(await takeSnapshot(realGit, repo, 's1', 2)).not.toBeNull();
  });

  test('gc keeps a referenced snapshot and collects it once the ref is gone; deleting takes the refs and the index of that session only', async () => {
    const repo = dirtyRepo('gc');
    const one = await takeSnapshot(realGit, repo, 's1', 1);
    write(repo, 'more.txt');
    const other = await takeSnapshot(realGit, repo, 's2', 2);
    const commit = git(repo, 'rev-parse', one!.ref).trim();
    git(repo, 'gc', '-q', '--prune=now');
    expect(git(repo, 'cat-file', '-t', commit).trim()).toBe('commit');
    await deleteSnapshots(realGit, repo, 's1');
    expect(git(repo, 'for-each-ref', '--format=%(refname)', 'refs/carrier').trim()).toBe(other!.ref);
    expect(existsSync(join(repo, '.git', 'carrier-index-s1'))).toBe(false);
    git(repo, 'gc', '-q', '--prune=now');
    expect(() => git(repo, 'cat-file', '-e', commit)).toThrow();
  });

  test('a session in a worktree: its ok turn keeps a ref in the repository, and deleting the session takes it with the worktree gone', async () => {
    const base = repoAt('session');
    mkdirSync(join(dir, 'home'), { recursive: true });
    const runner = new FakeChatRunner();
    const s = createSessions({ db: openSessionsDatabase(join(dir, 'home', 'sessions.db')), agents: [{ name: 'claude', account: 'claude' }], clock: new FakeClock(), runners: { claude: runner }, env: {}, git: realGit, projects: fakeProjects(realGit), binaryFound: () => true, ages: () => ({ archiveAfterDays: 15, deleteAfterDays: 30 }), onLiveChange: () => {} });
    const { session } = await s.open({ agent: 'claude', folder: base, worktree: { from: 'main', name: 'work' } });
    await s.send({ sessionId: session.id, text: 'go' });
    runner.conversations[0]!.emit({ kind: 'turn_end', outcome: 'ok' });
    await s.closeAll();
    const refs = () => git(base, 'for-each-ref', '--format=%(refname)', 'refs/carrier').trim();
    expect(refs()).toBe(`refs/carrier/snapshots/${session.id}/1`);
    await s.delete({ sessionId: session.id });
    expect(refs()).toBe('');
  });
});

describe.skipIf(!enabled)('sshHost, with the real ssh', () => {
  test('a host answers with what ssh -G resolves it to, and a name ssh does not know or takes for an option answers with itself', async () => {
    expect(await realGit.sshHost('github.com')).toBe('github.com');
    expect(await realGit.sshHost('no-such-alias.invalid')).toBe('no-such-alias.invalid');
    expect(await realGit.sshHost('-oProxyCommand=x')).toBe('-oProxyCommand=x');
  });
});

describe.skipIf(!enabled)('cloneRepo, with the real git', () => {
  let work: string;
  let previousGlobal: string | undefined;
  beforeAll(() => {
    work = dir = realpathSync(mkdtempSync(join(tmpdir(), 'carrier-clone-'))); // `repoAt` makes its repository in `dir`
    // the "remote" is a bare repository here; git rewrites the GitHub URL the host asks for to it. `ext::` is a transport that never answers, for the abort.
    const source = repoAt('source');
    git(source, 'clone', '-q', '--bare', source, join(work, 'remote.git'));
    writeFileSync(join(work, 'gitconfig'), `[url "${join(work, 'remote.git')}"]\n\tinsteadOf = https://github.com/acme/app.git\n[url "ext::sleep 5"]\n\tinsteadOf = https://github.com/acme/hang.git\n[protocol "ext"]\n\tallow = always\n`);
    previousGlobal = process.env.GIT_CONFIG_GLOBAL;
    process.env.GIT_CONFIG_GLOBAL = join(work, 'gitconfig');
    // the projects folder is read from the sessions service's own config in the Carrier folder
    vi.stubEnv('CARRIER_HOME', join(work, 'home'));
    mkdirSync(join(work, 'home', 'sessions'), { recursive: true });
    writeFileSync(join(work, 'home', 'sessions.json'), JSON.stringify({ projectsFolder: join(work, 'projects') }));
  });
  afterAll(() => {
    vi.unstubAllEnvs();
    if (previousGlobal === undefined) delete process.env.GIT_CONFIG_GLOBAL;
    else process.env.GIT_CONFIG_GLOBAL = previousGlobal;
    rmSync(work, { recursive: true, force: true });
  });
  const projects = () => createProjects({ git: realGit, token: async () => 'unused', github: { repos: async () => ({ repos: [], hasMore: false }), login: async () => 'unused', branches: async () => ({ default: 'main', branches: [], hasMore: false }) }, clock: new FakeClock() });

  test('a real clone lands in <projects>/<owner>/<repo>, and asking again fetches it', async () => {
    const dest = join(work, 'projects', 'acme', 'app');
    expect(await projects().cloneRepo({ repo: 'acme/app' }, new AbortController().signal)).toEqual({ folder: dest, repo: 'acme/app', fetched: false });
    expect(existsSync(join(dest, 'a.txt'))).toBe(true);
    expect(git(dest, 'config', '--get', 'remote.origin.url').trim()).toBe('https://github.com/acme/app.git');
    expect(await projects().cloneRepo({ repo: 'acme/app' }, new AbortController().signal)).toEqual({ folder: dest, repo: 'acme/app', fetched: true });
  });

  test('a real abort stops git and removes the destination this request made', async () => {
    const abort = new AbortController();
    const started = Date.now();
    const cloning = projects().cloneRepo({ repo: 'acme/hang' }, abort.signal);
    await new Promise((resolve) => setTimeout(resolve, 500));
    expect(existsSync(join(work, 'projects', 'acme', 'hang'))).toBe(true);
    abort.abort();
    await expect(cloning).rejects.toThrow(new ChatRefused('project.cancelled', 'The clone was cancelled', { step: 'clone' }));
    await vi.waitFor(() => expect(existsSync(join(work, 'projects', 'acme', 'hang'))).toBe(false), { timeout: 3000 });
    expect(Date.now() - started).toBeLessThan(4000);
  });

  test('a real createProject makes a repository on main with no commit, and a second one of the same name is refused', async () => {
    const dest = join(work, 'projects', 'local', 'fresh');
    expect(await createProject(realGit, 'fresh')).toEqual({ folder: dest });
    expect(git(dest, 'symbolic-ref', '--short', 'HEAD').trim()).toBe('main');
    expect(git(dest, 'rev-list', '--all').trim()).toBe('');
    await expect(createProject(realGit, 'fresh')).rejects.toThrow(ChatRefused);
    expect(existsSync(join(dest, '.git'))).toBe(true);
  });
});
