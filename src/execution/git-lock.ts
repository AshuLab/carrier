/**
 * The retry of a git command that fails because another git process holds a `.lock` file, for the two commands that two processes run on one clone:
 * a fetch and a worktree prune (the sessions service and the engine both work on a project's folder, ADR 0062). One more try after a short wait, and a reason in words if it fails again.
 */

/** How long a fetch or a prune waits before its second try. */
export const LOCK_WAIT_MS = 1_000;

/** What is said when the lock was still held at the second try; the caller adds what it was doing. */
export const LOCK_WORDS = 'Another git process was holding a lock on this repository (a .lock file) and still was after a second try';

/** Whether git's own words say that a `.lock` file is held: a ref, the index or the config. */
export const lockHeld = (stderr: string) => /Unable to create '[^']*\.lock': File exists|Another git process seems to be running/.test(stderr);

/** The commands that are tried a second time. */
export const retriesOnLock = (args: string[]) => args[0] === 'fetch' || (args[0] === 'worktree' && args[1] === 'prune');

export type Sleep = (ms: number) => Promise<void>;
export const realSleep: Sleep = (ms) => new Promise((resolve) => setTimeout(resolve, ms));

/**
 * Runs `run`, and when it fails with a lock (`stderrOf` gives git's words of a failure, undefined for a success) waits `LOCK_WAIT_MS` and runs it once more.
 * `locked` says that the last try failed with a lock too.
 */
export async function retryOnLock<T>(run: () => Promise<T>, stderrOf: (result: T) => string | undefined, sleep: Sleep = realSleep): Promise<{ result: T; locked: boolean }> {
  const first = await run();
  if (lockHeld(stderrOf(first) ?? '') === false) return { result: first, locked: false };
  await sleep(LOCK_WAIT_MS);
  const second = await run();
  return { result: second, locked: lockHeld(stderrOf(second) ?? '') };
}
