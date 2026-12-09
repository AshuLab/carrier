import { existsSync, lstatSync, rmSync } from 'node:fs';
import { dirname, join } from 'node:path';
import { createScopedLogger } from '@ashulab/universal-logger';
import type { Git, GitResult } from './git.ts';

// A turn snapshot (docs/specs/session-fork.md, ADR 0068): what a repository held when a turn ended, as a commit on the
// `HEAD` of that moment under a ref of its own. It is built in an index file of the session's own, so the person's index
// and working tree are only read. One at a time per session, which is the caller's to keep.

const log = createScopedLogger('sessions');

const REFS = 'refs/carrier/snapshots';
/** An untracked file larger than this is left out of a snapshot. */
export const MAX_UNTRACKED_BYTES = 10 * 1024 * 1024;
// `commit-tree` needs a name even where the person configured none
const IDENTITY = { GIT_AUTHOR_NAME: 'Carrier', GIT_AUTHOR_EMAIL: 'carrier@localhost', GIT_COMMITTER_NAME: 'Carrier', GIT_COMMITTER_EMAIL: 'carrier@localhost' };

const indexIn = (gitDir: string, sessionId: string) => join(gitDir, `carrier-index-${sessionId}`);
const noRepository = (result: Extract<GitResult, { ok: false }>) => /not a git repository|must be run in a work tree/.test(result.stderr);
// git's own words can hold a URL: only the command and how it ended are said
const failure = (verb: string, { code, timedOut }: Extract<GitResult, { ok: false }>) => new Error(`git ${verb} failed (${timedOut === true ? 'timed out' : `exit ${code}`})`);

/** Whether `folder` is in a git repository, read from the disk: `events` asks and does not wait for git. */
export const inRepository = (folder: string): boolean => existsSync(join(folder, '.git')) || (dirname(folder) !== folder && inRepository(dirname(folder)));

/**
 * Keeps the state of the repository of `folder` in `refs/carrier/snapshots/<session>/<turn>`: modified, deleted and untracked files, no ignored one,
 * and no untracked file over `MAX_UNTRACKED_BYTES` (named in `leftOut`, from the top of the repository). Null when there is nothing to keep it of:
 * not a repository, or one with no commit. Throws when git fails.
 */
export async function takeSnapshot(git: Git, folder: string, sessionId: string, turn: number): Promise<{ ref: string; leftOut: string[] } | null> {
  const found = await git.run(folder, ['rev-parse', '--show-toplevel', '--absolute-git-dir']);
  if (found.ok === false) {
    if (noRepository(found)) return null;
    throw failure('rev-parse', found);
  }
  const [top, gitDir] = found.out.split('\n') as [string, string];
  const head = await git.run(top, ['rev-parse', '--verify', '--quiet', 'HEAD^{commit}']);
  if (head.ok === false) {
    if (head.code === 1) return null; // no commit yet
    throw failure('rev-parse', head);
  }
  const parent = head.out.trim();
  const index = indexIn(gitDir, sessionId);
  const run = async (args: string[], env: NodeJS.ProcessEnv = { GIT_INDEX_FILE: index }) => {
    const result = await git.run(top, args, { env });
    if (result.ok === false) throw failure(args[0]!, result);
    return result.out;
  };
  // untracked as the person's own index says it, so this one is read without ours
  const untracked = await run(['ls-files', '-o', '--exclude-standard', '-z'], {});
  const leftOut = untracked.split('\0').filter((path) => {
    const stats = path === '' ? undefined : lstatSync(join(top, path), { throwIfNoEntry: false });
    return stats?.isFile() === true && stats.size > MAX_UNTRACKED_BYTES;
  });
  try {
    // Back to `HEAD` each time, keeping what git knows of unchanged files: a file of an earlier snapshot that is ignored or too big by now does not stay.
    await run(['read-tree', '--reset', parent]);
    await run(['add', '-A', '--', ':/', ...leftOut.map((path) => `:(exclude,literal)${path}`)]);
    const tree = (await run(['write-tree'])).trim();
    const commit = (await run(['commit-tree', tree, '-p', parent, '-m', 'Carrier turn snapshot'], IDENTITY)).trim();
    const ref = `${REFS}/${sessionId}/${turn}`;
    await run(['update-ref', ref, commit]);
    return { ref, leftOut };
  } catch (error) {
    // a git killed halfway leaves a lock that would fail every later snapshot; the next one builds the index again
    rmSync(index, { force: true });
    rmSync(`${index}.lock`, { force: true });
    throw error;
  }
}

/** Puts a snapshot on a worktree cut from its `HEAD` (`<ref>^`), as uncommitted and unstaged changes. Throws when git fails. */
export async function restoreSnapshot(git: Git, worktree: string, ref: string): Promise<void> {
  for (const args of [['restore', `--source=${ref}`, '--staged', '--worktree', ':/'], ['reset', '-q']]) {
    const result = await git.run(worktree, args, { timeoutMs: 60_000 });
    if (result.ok === false) throw failure(args[0]!, result);
  }
}

/** Takes away a session's snapshot refs, and its index file, from the repository of `folder`. Never throws: what cannot be removed is logged and left. */
export async function deleteSnapshots(git: Git, folder: string, sessionId: string): Promise<void> {
  const warn = (verb: string, result: Extract<GitResult, { ok: false }>) => log.warn('the turn snapshots of a session could not be removed', { sessionId, error: failure(verb, result).message });
  const gitDir = await git.run(folder, ['rev-parse', '--absolute-git-dir']);
  if (gitDir.ok === false) return void (noRepository(gitDir) || warn('rev-parse', gitDir));
  try {
    rmSync(indexIn(gitDir.out.trim(), sessionId), { force: true });
  } catch (error) {
    log.warn('the snapshot index of a session could not be removed', { sessionId, error: error instanceof Error ? error.message : String(error) });
  }
  const listed = await git.run(folder, ['for-each-ref', '--format=%(refname)', `${REFS}/${sessionId}/`]);
  if (listed.ok === false) return warn('for-each-ref', listed);
  for (const ref of listed.out.split('\n').filter(Boolean)) {
    const deleted = await git.run(folder, ['update-ref', '-d', ref]);
    if (deleted.ok === false) warn('update-ref', deleted);
  }
}
