import { execFileSync } from 'node:child_process';
import { existsSync, mkdirSync, mkdtempSync, realpathSync, rmSync, writeFileSync } from 'node:fs';
import { tmpdir } from 'node:os';
import { join } from 'node:path';
import { afterAll, beforeAll, describe, expect, test } from 'vitest';
import type { RunningEpics } from './engine-epics.ts';
import { realGit } from './git.ts';
import { createProjectRefs, type CheckedRef, type RefsDeps } from './project-refs.ts';
import type { HeadPullRequest, PullRequests } from './pull-requests.ts';

// What the project page lists, checks and removes, with the real git and a local bare `origin` (no network, no token). CARRIER_IT_GIT=1.
const enabled = process.env.CARRIER_IT_GIT === '1';

let dir: string;
let home: string | undefined;
const git = (cwd: string, ...args: string[]) =>
  execFileSync('git', args, { cwd, encoding: 'utf8', stdio: ['ignore', 'pipe', 'pipe'], env: { ...process.env, GIT_AUTHOR_NAME: 't', GIT_AUTHOR_EMAIL: 't@t', GIT_COMMITTER_NAME: 't', GIT_COMMITTER_EMAIL: 't@t', GIT_CONFIG_GLOBAL: '/dev/null', GIT_CONFIG_SYSTEM: '/dev/null' } }).trim();
const commit = (cwd: string, file: string) => {
  writeFileSync(join(cwd, file), `${file}\n`);
  git(cwd, 'add', file);
  git(cwd, 'commit', '-q', '-m', file);
  return git(cwd, 'rev-parse', 'HEAD');
};

/** A clone of a bare `origin` with `main` pushed; `.env` ignored. */
function project(name: string) {
  const origin = join(dir, `${name}-origin.git`);
  const path = join(dir, name);
  mkdirSync(origin);
  git(origin, 'init', '-q', '--bare', '-b', 'main');
  git(dir, 'clone', '-q', origin, path);
  writeFileSync(join(path, '.gitignore'), '.env\nnode_modules/\n');
  git(path, 'add', '.gitignore');
  git(path, 'commit', '-q', '-m', 'one');
  git(path, 'push', '-q', '-u', 'origin', 'main');
  git(path, 'remote', 'set-head', 'origin', 'main');
  return { origin, path: realpathSync(path) };
}

const worktree = (base: string, branch: string) => {
  const path = join(dir, `wt-${branch.replaceAll('/', '-')}-${Math.random().toString(36).slice(2, 7)}`);
  git(base, 'worktree', 'add', '-q', '-b', branch, path, 'main');
  return realpathSync(path);
};

function refsOf(deps: Partial<RefsDeps> = {}) {
  const heads = new Map<string, HeadPullRequest>();
  let answered = true;
  const pulls: PullRequests = { find: async () => null, states: async () => new Map(), heads: async () => (answered ? heads : null) };
  const epics: { value: RunningEpics } = { value: [] };
  const open: { id: string; folder: string }[] = [];
  const stopped: string[] = [];
  const refs = createProjectRefs({
    git: realGit,
    pulls,
    clock: { now: () => Date.now() } as RefsDeps['clock'],
    worktreeSessions: () => [],
    openSessions: () => open,
    runningEpics: async () => epics.value,
    stop: async (id) => {
      stopped.push(id);
      open.splice(0, open.length, ...open.filter((session) => session.id !== id));
    },
    holding: (_ids, work) => work(),
    ...deps,
  });
  return { refs, heads, epics, open, stopped, githubDown: () => void (answered = false) };
}

const verdicts = (checked: CheckedRef[]) => Object.fromEntries(checked.map((ref) => [ref.id.startsWith('w:') ? `w:${ref.branch}` : ref.id, ref.verdict]));
const idOf = (path: string) => `w:${path}`;

describe.skipIf(!enabled)('the worktrees and branches of a project, with the real git', () => {
  beforeAll(() => {
    dir = realpathSync(mkdtempSync(join(tmpdir(), 'carrier-refs-')));
    home = process.env.CARRIER_HOME;
    process.env.CARRIER_HOME = join(dir, 'home');
  });
  afterAll(() => {
    if (home === undefined) delete process.env.CARRIER_HOME;
    else process.env.CARRIER_HOME = home;
    rmSync(dir, { recursive: true, force: true });
  });

  test('lists by category, pages, searches every name, and checks what each one would lose', async () => {
    const { path: base } = project('listing');
    const mine = worktree(base, 'try/dirty');
    writeFileSync(join(mine, 'new.txt'), 'x');
    writeFileSync(join(mine, '.env'), 'A=1');
    mkdirSync(join(mine, 'node_modules'));
    writeFileSync(join(mine, 'node_modules', 'x'), 'x');
    const session = worktree(base, 'carrier/raven');
    git(base, 'branch', 'fix/done', 'main');
    git(base, 'branch', 'feat/dictation/epic', 'main');
    git(base, 'branch', 'feat/dictation/1-slice', 'main');
    git(base, 'switch', '-q', '-c', 'spike/only-here');
    commit(base, 'spike.txt');
    git(base, 'switch', '-q', '-c', 'feat/pushed', 'main');
    commit(base, 'pushed.txt');
    git(base, 'push', '-q', 'origin', 'feat/pushed');
    git(base, 'push', '-q', 'origin', 'main:refs/heads/fix/remote-only');
    git(base, 'switch', '-q', 'main');

    const { refs, heads, githubDown } = refsOf();
    const all = await refs.list({ folder: base });
    expect(all.defaultBranch).toBe('main');
    expect(all.main).toMatchObject({ id: 'main', branch: 'main', isDefault: true });
    expect(all.refs.map((ref) => ref.path).sort()).toEqual([mine, session].sort());
    expect(all.counts).toEqual({ sessions: { worktrees: [session], branches: 0 }, epics: { worktrees: [], branches: 2 }, other: { worktrees: [mine], branches: 4 } });

    const paged = await refs.list({ folder: base, scope: 'other', limit: 2 });
    expect([paged.refs.length, paged.total, paged.pickable.length]).toEqual([2, 5, 4]); // the origin-only one is removed on its own
    const searched = await refs.list({ folder: base, scope: 'other', query: 'DICTATION' });
    expect([searched.total, searched.matches.epics]).toEqual([0, 2]);

    const ids = (await refs.list({ folder: base, scope: 'other', limit: 50 })).refs.map((ref) => ref.id);
    heads.set('feat/pushed', { number: 7, url: 'https://github.com/a/b/pull/7', state: 'open', head: 'x' });
    // a bare local origin is not GitHub, so no pull request is asked for: the verdicts are git's alone
    const checked = (await refs.check({ folder: base, ids })).refs;
    expect(verdicts(checked)).toEqual({ 'w:try/dirty': 'unsaved', 'b:fix/done': 'safe', 'b:spike/only-here': 'unsaved', 'b:feat/pushed': 'pushed', 'o:fix/remote-only': 'safe' });
    expect(checked.find((ref) => ref.branch === 'try/dirty')).toMatchObject({ dirty: 1, env: ['.env'], onlyHere: 0 });
    expect(checked.find((ref) => ref.branch === 'spike/only-here')).toMatchObject({ onlyHere: 1 });
    githubDown();
    expect((await refs.finished({ folder: base, scope: 'other' })).refs.map((ref) => ref.id)).toEqual(['b:fix/done']);
  });

  test('a squash-merged branch is safe only when its pull request merged at this very commit, and an unanswering GitHub is never safe', async () => {
    const { path: base } = project('squash');
    git(base, 'remote', 'set-url', 'origin', 'git@github.com:acme/app.git');
    git(base, 'switch', '-q', '-c', 'fix/squashed');
    const tip = commit(base, 's.txt');
    git(base, 'switch', '-q', 'main');
    const github = refsOf({ git: { ...realGit, run: (folder, args, options) => (args[0] === 'fetch' ? Promise.resolve({ ok: true, out: '' }) : realGit.run(folder, args, options)) } });
    const check = async () => (await github.refs.check({ folder: base, ids: ['b:fix/squashed'] })).refs[0]!.verdict;
    expect(await check()).toBe('unsaved');
    github.heads.set('fix/squashed', { number: 3, url: 'u', state: 'merged', head: 'older'.padEnd(40, '0') });
    expect(await check()).toBe('unsaved');
    github.heads.set('fix/squashed', { number: 3, url: 'u', state: 'merged', head: tip });
    expect(await check()).toBe('safe');
    expect((await github.refs.finished({ folder: base })).refs.map((ref) => ref.id)).toEqual(['b:fix/squashed']);
    github.githubDown();
    expect(await check()).toBe('unchecked');
  });

  test('a session worktree that switched branch is removed, and only when nothing changed since it was looked at', async () => {
    const { path: base } = project('switched');
    const path = worktree(base, 'carrier/reaver');
    git(path, 'switch', '-q', '-c', 'ci/stable');
    const { refs } = refsOf({ worktreeSessions: () => [{ id: 's1', title: 'Reaver', path, branch: 'carrier/reaver', lastActiveAt: 1 }] });
    const [seen] = (await refs.check({ folder: base, ids: [idOf(path)] })).refs;
    expect(seen).toMatchObject({ branch: 'ci/stable', sessionBranch: false, category: 'sessions', verdict: 'safe' });

    writeFileSync(join(path, 'late.txt'), 'x');
    expect((await refs.remove({ folder: base, items: [{ id: seen!.id, sha: seen!.sha }] })).results[0]!.error?.code).toBe('worktree.changed');
    expect((await refs.remove({ folder: base, items: [{ id: seen!.id, sha: seen!.sha, dirty: 1, safeOnly: true }] })).results[0]!.error?.code).toBe('worktree.changed');
    expect(existsSync(path)).toBe(true);
    expect((await refs.remove({ folder: base, items: [{ id: seen!.id, sha: seen!.sha, dirty: 1, branch: true }] })).results[0]!.error).toBeNull();
    expect(existsSync(path)).toBe(false);
    expect(git(base, 'branch', '--list', 'ci/stable')).toBe('');
    expect(git(base, 'branch', '--list', 'carrier/reaver')).not.toBe('');
  });

  test('an open session is stopped only when asked to, a running epic keeps everything of its feature, and an unknown id removes nothing', async () => {
    const { path: base } = project('guards');
    const path = worktree(base, 'carrier/live');
    const sha = git(base, 'rev-parse', 'main');
    git(base, 'branch', 'feat/x/epic', 'main');
    git(base, 'branch', 'feat/x/1-slice', 'main');
    const { refs, open, stopped, epics } = refsOf();
    open.push({ id: 's9', folder: path });
    epics.value = [{ repo: 'acme/app', issue: 4, branch: 'feat/x/epic' }];
    const refused = await refs.remove({ folder: base, items: [{ id: idOf(path), sha }, { id: 'b:feat/x/1-slice', sha }, { id: 'b:feat/x/epic', sha }, { id: 'b:nope', sha }] });
    expect(refused.results.map((result) => result.error?.code)).toEqual(['worktree.sessionOpen', 'worktree.epicRunning', 'worktree.epicRunning', 'worktree.unknown']);
    expect([existsSync(path), stopped]).toEqual([true, []]);
    expect((await refs.remove({ folder: base, items: [{ id: idOf(path), sha, stop: true }] })).results[0]!.error).toBeNull();
    expect([existsSync(path), stopped]).toEqual([false, ['s9']]);
  });

  test('branches go together and only at the commit seen; origin goes only at the commit seen; the main clone switches to the default first', async () => {
    const { path: base, origin } = project('branches');
    const main = git(base, 'rev-parse', 'main');
    for (const name of ['fix/a', 'fix/b', 'fix/c']) git(base, 'branch', name, 'main');
    const { refs } = refsOf();
    const moved = 'f'.repeat(40);
    const { results } = await refs.remove({ folder: base, items: [{ id: 'b:fix/a', sha: main }, { id: 'b:fix/b', sha: moved }, { id: 'b:fix/c', sha: main }] });
    expect(results.map((result) => result.error?.code ?? null)).toEqual([null, 'worktree.changed', null]);
    expect(git(base, 'branch', '--list', 'fix/*').trim()).toBe('fix/b');

    git(base, 'switch', '-q', '-c', 'feat/both');
    const tip = commit(base, 'both.txt');
    git(base, 'push', '-q', '-u', 'origin', 'feat/both');
    const stale = await refs.remove({ folder: base, items: [{ id: 'main', sha: tip, origin: moved }] });
    expect(stale.results[0]!.error?.code).toBe('worktree.originNotDeleted');
    expect(git(origin, 'rev-parse', 'refs/heads/feat/both')).toBe(tip);
    expect(git(base, 'branch', '--list', 'feat/both')).not.toBe('');
    expect((await refs.remove({ folder: base, items: [{ id: 'main', sha: tip, origin: tip }] })).results[0]!.error).toBeNull();
    expect([git(base, 'branch', '--show-current'), git(base, 'branch', '--list', 'feat/both'), git(origin, 'branch', '--list', 'feat/both')]).toEqual(['main', '', '']);
  });
});
