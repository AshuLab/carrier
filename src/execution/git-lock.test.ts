import { expect, test } from 'vitest';
import { LOCK_WAIT_MS, lockHeld, retriesOnLock, retryOnLock } from './git-lock.ts';

const refLock = "error: cannot lock ref 'refs/remotes/origin/main': Unable to create '/p/.git/refs/remotes/origin/main.lock': File exists.";
const indexLock = "fatal: Unable to create '/p/.git/index.lock': File exists.\n\nAnother git process seems to be running in this repository";

test('only git saying that a .lock file is held counts as a lock', () => {
  expect([refLock, indexLock].map(lockHeld)).toEqual([true, true]);
  for (const other of ['fatal: could not read Username', 'fatal: not a git repository', "error: Unable to create '/p/x.txt': File exists", '']) expect(lockHeld(other)).toBe(false);
});

test('only a fetch and a worktree prune are tried again', () => {
  expect([['fetch', 'origin'], ['worktree', 'prune'], ['worktree', 'add', 'x'], ['status'], ['branch', '-D', 'x']].map(retriesOnLock)).toEqual([true, true, false, false, false]);
});

test('a lock that is gone at the second try is a success after one wait, and a failure that is not a lock is not tried again', async () => {
  const waits: number[] = [];
  const sleep = async (ms: number) => void waits.push(ms);
  const tries = ['lock', 'ok'];
  const transient = await retryOnLock(async () => tries.shift()!, (r) => (r === 'lock' ? refLock : undefined), sleep);
  expect(transient).toEqual({ result: 'ok', locked: false });
  expect(waits).toEqual([LOCK_WAIT_MS]);

  let runs = 0;
  const other = await retryOnLock(async () => ++runs, () => 'fatal: could not read Username', sleep);
  expect([other, runs, waits.length]).toEqual([{ result: 1, locked: false }, 1, 1]);
});

test('a lock that is still held at the second try is tried only twice and says it is locked', async () => {
  const waits: number[] = [];
  let runs = 0;
  const persistent = await retryOnLock(async () => ++runs, () => indexLock, async (ms) => void waits.push(ms));
  expect([persistent, runs, waits]).toEqual([{ result: 2, locked: true }, 2, [LOCK_WAIT_MS]]);
});
