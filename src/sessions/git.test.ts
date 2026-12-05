import { expect, test, vi } from 'vitest';
import { LOCK_WAIT_MS, LOCK_WORDS } from '../execution/git-lock.ts';
import { realGit, retryingOnLock, type Git, type GitResult } from './git.ts';

// the binary `withGit` hands over, replaced for the test that checks it is the one started
const handed = vi.hoisted(() => ({ binary: undefined as string | undefined, failedWith: undefined as unknown }));
vi.mock('../execution/git-binary.ts', async (original) => {
  const real = await original<typeof import('../execution/git-binary.ts')>();
  const withGit = <T>(start: (binary: string) => Promise<T>) =>
    real.withGit(async (binary) => {
      try {
        return await start(handed.binary ?? binary);
      } catch (error) {
        handed.failedWith = (error as NodeJS.ErrnoException).code; // what the runner is told, so it can use another git
        throw error;
      }
    });
  return { ...real, withGit };
});

test('git is started with the binary the machine hands over, and one that is not there is a result, not a rejection', async () => {
  expect(await realGit.run('/', ['--version'])).toMatchObject({ ok: true, out: expect.stringMatching(/^git version /) });
  handed.binary = '/no/such/git';
  try {
    expect(await realGit.run('/', ['--version'])).toMatchObject({ ok: false, code: null });
    expect(handed.failedWith).toBe('ENOENT');
  } finally {
    handed.binary = undefined;
  }
});

const lockFailure = (): GitResult => ({ ok: false, code: 128, stderr: "fatal: Unable to create '/p/.git/index.lock': File exists." });

/** A git that answers each command from `answers` in order, and keeps what it was asked. */
function scripted(...answers: GitResult[]) {
  const asked: string[][] = [];
  const git: Git = { sshHost: async (host) => host, run: async (_folder, args) => (asked.push(args), answers.shift() ?? { ok: true, out: '' }) };
  return { git, asked };
}

test('a fetch or a worktree prune that meets a lock is run once more after a short wait, and a lock that went away is a success', async () => {
  const waits: number[] = [];
  const sleep = async (ms: number) => void waits.push(ms);
  const fetch = scripted(lockFailure(), { ok: true, out: 'fetched' });
  expect(await retryingOnLock(fetch.git, sleep).run('/p', ['fetch', 'origin', '--prune'])).toEqual({ ok: true, out: 'fetched' });
  expect(fetch.asked).toHaveLength(2);
  const prune = scripted(lockFailure(), { ok: true, out: '' });
  expect(await retryingOnLock(prune.git, sleep).run('/p', ['worktree', 'prune'])).toEqual({ ok: true, out: '' });
  expect(waits).toEqual([LOCK_WAIT_MS, LOCK_WAIT_MS]);
});

test('a lock that is still held at the second try is a failure that says so in words, never git\'s own', async () => {
  const waits: number[] = [];
  const held = scripted(lockFailure(), lockFailure());
  const result = await retryingOnLock(held.git, async (ms) => void waits.push(ms)).run('/p', ['fetch', 'origin']);
  expect(result).toEqual({ ok: false, code: 128, locked: true, stderr: LOCK_WORDS });
  expect([held.asked.length, waits]).toEqual([2, [LOCK_WAIT_MS]]);
});

test('another failure, and any other command that meets a lock, is not tried again', async () => {
  const waits: number[] = [];
  const sleep = async (ms: number) => void waits.push(ms);
  const denied = scripted({ ok: false, code: 128, stderr: 'fatal: could not read Username' });
  expect(await retryingOnLock(denied.git, sleep).run('/p', ['fetch', 'origin'])).toMatchObject({ ok: false, stderr: 'fatal: could not read Username' });
  const status = scripted(lockFailure());
  expect(await retryingOnLock(status.git, sleep).run('/p', ['worktree', 'add', 'x'])).toMatchObject({ ok: false, code: 128 });
  expect([denied.asked.length, status.asked.length, waits]).toEqual([1, 1, []]);
});
