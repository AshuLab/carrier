import { execFileSync } from 'node:child_process';
import { mkdtempSync, realpathSync, rmSync, utimesSync, writeFileSync } from 'node:fs';
import { tmpdir } from 'node:os';
import { join } from 'node:path';
import { afterAll, afterEach, describe, expect, test } from 'vitest';
import { FakeGit } from './fake.ts';
import { LOCK_WORDS } from '../execution/git-lock.ts';
import { realGit, retryingOnLock } from './git.ts';
import { listWorktrees } from './worktree.ts';
import { countPorcelain, FETCH_FRESH_MS, fetchFolder, inspectFolder, parseBranches, parseDefaultBranch, projectOfRepository, resolveOrigin } from './workspace.ts';
import { parseOrigin } from './folder.ts';

describe('parseOrigin', () => {
  test.each([
    ['https://x-access-token:secret@github.com/acme/app.git', 'acme', 'app'],
  ])('%s', (url, owner, name) => expect(parseOrigin(url)).toEqual({ owner, name }));
});

describe('resolveOrigin', () => {
  const git = new FakeGit();
  git.sshHosts = { 'github.com-emu': 'github.com', 'github-personal': 'ssh.github.com', 'gitlab-work': 'gitlab.com' };

  test.each([
    ['ssh://git@github-personal/acme/app/', 'acme', 'app'],
  ])('%s', async (url, owner, name) => expect(await resolveOrigin(git, url)).toEqual({ owner, name }));

  test.each([''])('%s is not GitHub', async (url) => expect(await resolveOrigin(git, url)).toBeNull());
});

test('countPorcelain counts the lines git prints', () => {
  expect(countPorcelain('')).toBe(0);
  expect(countPorcelain(' M a.ts\n?? b.ts\nA  c.ts\n')).toBe(3);
});

describe('parseBranches', () => {
  test('a ref of another remote is not listed, and nothing gives nothing', () => {
    expect(parseBranches('refs/remotes/upstream/main\nrefs/tags/v1\n')).toEqual([]);
    expect(parseBranches('')).toEqual([]);
  });
});

describe('parseDefaultBranch', () => {
  const some = (...names: string[]) => names.map((name) => ({ name }));
  test('origin/HEAD wins, whatever it is called', () => expect(parseDefaultBranch('refs/remotes/origin/trunk\n', some('main'))).toBe('trunk'));
  test('else null', () => {
    expect(parseDefaultBranch(null, some('dev'))).toBeNull();
    expect(parseDefaultBranch('refs/remotes/origin/', some())).toBeNull();
  });
});

describe('inspectFolder with the fake git', () => {
  const folder = '/work/app';
  const withRepo = (repo: Parameters<FakeGit['repos']['set']>[1]) => {
    const git = new FakeGit();
    git.repos.set(folder, repo);
    return git;
  };
  test('a detached HEAD has no branch', async () => expect((await inspectFolder(withRepo({ head: null, branches: ['main'] }), folder)).branch).toBeNull());
  test('a linked worktree and a bare repository are told apart, and a bare one is not asked its status', async () => {
    expect((await inspectFolder(withRepo({ head: 'main', branches: ['main'], linked: true }), folder)).linkedWorktree).toBe(true);
    const git = withRepo({ head: 'main', branches: ['main'], bare: true });
    expect(await inspectFolder(git, folder)).toMatchObject({ git: true, bare: true, dirty: 0 });
    expect(git.calls.some((call) => call.args.includes('status'))).toBe(false);
  });
  test('a folder git does not know is a plain one', async () => expect(await inspectFolder(new FakeGit(), folder)).toMatchObject({ git: false, branches: [], dirty: 0 }));
  test('git failing in any other way refuses in words', async () => {
    const git = withRepo({ head: 'main', branches: ['main'] });
    git.failures.set('for-each-ref --format=%(refname) %(objectname) refs/heads refs/remotes/origin', { ok: false, code: 128, stderr: 'fatal: https://user:secret@host broke' });
    const refused = await inspectFolder(git, folder).catch((error: Error) => error);
    expect(refused).toMatchObject({ message: 'Git could not read that folder' });
  });
});

describe('the counts of a local branch against origin', () => {
  const folder = '/work/app';
  const inspected = async (repo: Parameters<FakeGit['repos']['set']>[1]) => {
    const git = new FakeGit();
    git.repos.set(folder, repo);
    return { git, info: await inspectFolder(git, folder) };
  };
  test('git is asked only for the branches whose two copies differ, each with its own command', async () => {
    const { git } = await inspected({ head: 'main', branches: ['main', 'feat', 'synced'], remoteBranches: ['main', 'feat', 'synced'], behind: { main: 2 }, ahead: { feat: 1 } });
    const counted = git.calls.filter((call) => call.args.includes('--left-right')).map((call) => call.args.at(-1));
    expect(counted.sort()).toEqual(['refs/heads/feat...refs/remotes/origin/feat', 'refs/heads/main...refs/remotes/origin/main']);
  });
  test('a count git could not make leaves the branch without counts and the reply stands', async () => {
    const git = new FakeGit();
    git.repos.set(folder, { head: 'main', branches: ['main'], remoteBranches: ['main'], behind: { main: 2 } });
    git.failures.set('rev-list --left-right --count refs/heads/main...refs/remotes/origin/main', { ok: false, code: 128, stderr: 'fatal: bad' });
    expect((await inspectFolder(git, folder)).branches[0]).toEqual({ name: 'main', remote: false });
  });
});

describe('fetchFolder with the fake git', () => {
  const dir = mkdtempSync(join(tmpdir(), 'carrier-fetch-'));
  afterAll(() => rmSync(dir, { recursive: true, force: true }));
  const folder = '/work/app';
  const fetchHead = join(dir, 'FETCH_HEAD');
  writeFileSync(fetchHead, '');
  const fetchedAt = 1_700_000_000_000;
  utimesSync(fetchHead, fetchedAt / 1000, fetchedAt / 1000);
  const setup = () => {
    const git = new FakeGit();
    git.repos.set(folder, { head: 'main', branches: ['main'], remoteBranches: ['main'], origin: 'git@github.com:acme/app.git', fetchHead });
    return git;
  };
  const fetches = (git: FakeGit) => git.calls.filter((call) => call.args[0] === 'fetch').length;

  test('without now it fetches, and ifStale within the window does not and answers with the folder as it is', async () => {
    const git = setup();
    await fetchFolder(git, folder);
    expect(fetches(git)).toBe(1);
    const answered = await fetchFolder(git, folder, { now: fetchedAt + FETCH_FRESH_MS - 1 });
    expect(fetches(git)).toBe(1);
    expect(answered).toMatchObject({ folder, git: true, fetchedAt, branches: [{ name: 'main', remote: false, ahead: 0, behind: 0 }, { name: 'origin/main', remote: true }] });
  });
  test('ifStale with no fetch on record fetches, and a folder that is not a repository is still refused', async () => {
    const git = setup();
    git.repos.get(folder)!.fetchHead = join(dir, 'never');
    await fetchFolder(git, folder, { now: fetchedAt });
    expect(fetches(git)).toBe(1);
    await expect(fetchFolder(new FakeGit(), folder, { now: fetchedAt })).rejects.toThrow('not a git repository');
  });
  test('a fetch that meets a lock another process holds is tried again, and refuses with the reason in words when it fails again', async () => {
    const git = setup();
    git.failures.set('fetch origin --prune', { ok: false, code: 128, stderr: "error: cannot lock ref 'refs/remotes/origin/main': Unable to create '/work/app/.git/refs/remotes/origin/main.lock': File exists." });
    const waits: number[] = [];
    await expect(fetchFolder(retryingOnLock(git, async (ms) => void waits.push(ms)), folder)).rejects.toMatchObject({ code: 'workspace.fetchLocked', message: `The fetch of origin failed: ${LOCK_WORDS}` });
    expect([fetches(git), waits.length]).toEqual([2, 1]);
  });
});

describe('projectOfRepository', () => {
  const upstream = 'https://github.com/AshuLab/carrier';
  const fork = 'git@github.com:diego/carrier.git';
  const made: string[] = [];
  afterEach(() => {
    for (const folder of made.splice(0)) rmSync(folder, { recursive: true, force: true });
  });
  const repoWith = (remotes: Record<string, string>) => {
    const folder = realpathSync(mkdtempSync(join(tmpdir(), 'po-')));
    made.push(folder);
    execFileSync('git', ['init', '-q', '-b', 'main'], { cwd: folder });
    for (const [name, url] of Object.entries(remotes)) execFileSync('git', ['remote', 'add', name, url], { cwd: folder });
    return folder;
  };

  test('the upstream cloned as origin is the project of its repository in any of its forms, and a folder git cannot read is skipped', async () => {
    const clone = repoWith({ origin: upstream, fork });
    const projects = [{ path: join(tmpdir(), 'po-missing') }, { path: clone }];
    for (const repo of ['AshuLab/carrier', 'ashulab/CARRIER']) expect(await projectOfRepository(realGit, repo, projects)).toBe(clone);
    expect(await projectOfRepository(realGit, 'diego/carrier', projects)).toBeUndefined();
  });

  test('a folder that was not a repository and becomes one is read as a repository the next time, and is matched by its origin like any other', async () => {
    const folder = realpathSync(mkdtempSync(join(tmpdir(), 'po-')));
    made.push(folder);
    const projects = [{ path: folder }];
    expect(await inspectFolder(realGit, folder)).toMatchObject({ git: false, repo: null });
    await expect(listWorktrees(realGit, folder)).rejects.toThrow('could not list the worktrees');
    expect(await projectOfRepository(realGit, 'AshuLab/carrier', projects)).toBeUndefined();
    execFileSync('git', ['init', '-q', '-b', 'main'], { cwd: folder });
    expect(await inspectFolder(realGit, folder)).toMatchObject({ git: true, repo: null });
    expect(await listWorktrees(realGit, folder)).toMatchObject([{ path: folder }]);
    expect(await projectOfRepository(realGit, 'AshuLab/carrier', projects)).toBeUndefined(); // no origin yet
    execFileSync('git', ['remote', 'add', 'origin', 'git@github.com:ashulab/Carrier.git'], { cwd: folder });
    expect(await inspectFolder(realGit, folder)).toMatchObject({ git: true, repo: { owner: 'ashulab', name: 'Carrier' } });
    expect(await projectOfRepository(realGit, 'https://github.com/AshuLab/carrier', projects)).toBe(folder);
  });
});
