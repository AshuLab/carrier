import { randomUUID } from 'node:crypto';
import { existsSync, lstatSync, renameSync, rmSync } from 'node:fs';
import { dirname, join } from 'node:path';
import { createScopedLogger } from '@ashulab/universal-logger';
import { guardFor, lineCount, parseNumstat, readUntracked, SAFE_DIFF } from '../control/files.ts';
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
  // behind the guard of the starting state: a turn ends without the repository's own code running (filter, hook, fsmonitor)
  const guard = await guarded(git, top);
  const run = (args: string[], options: { index?: string; env?: NodeJS.ProcessEnv } = { index }) => guard(top, args, options);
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
    const commit = (await run(['commit-tree', tree, '-p', parent, '-m', 'Carrier turn snapshot'], { env: IDENTITY })).trim();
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
    rmSync(startIndexIn(gitDir.out.trim(), sessionId), { force: true });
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

// The starting state (docs/specs/file-explorer.md, ADR 0092): what the folder of a session held before its first message, which is what
// "changed" is counted from. Kept like a turn snapshot, under the session's refs and with an index of its own, but with or without a commit.
// The person's index and working tree are only read and none of the repository's code runs: no filter, hook or fsmonitor. With the filters
// off both sides are the bytes on disk, so a file a filter rewrote and nobody touched is the same on both.

/** `leftOut`: the untracked files over `MAX_UNTRACKED_BYTES` and the repositories inside the folder, from the session's folder; neither is ever a change. */
export type StartState = { ref: string; leftOut: string[] };
export type Change = { path: string; status: 'M' | 'A' | 'U' | 'D'; added: number; removed: number };
export type SessionChanges = { files: Change[]; total: number; truncated: boolean };

export const MAX_CHANGES = 2000;
/** The first read of every file of a big repository takes a while; the app waits longer than this for the message that asks for it. */
const ADD_TIMEOUT_MS = 30_000;

const startIndexIn = (gitDir: string, sessionId: string) => join(gitDir, `carrier-start-${sessionId}`);
const records = (out: string) => out.split('\0').filter(Boolean);

/** git behind the guard, `index` being the one it works on (the person's when none). Throws when git fails or cannot be run safely. */
async function guarded(git: Git, folder: string) {
  const listed = await git.run(folder, ['config', '--list', '--name-only']);
  if (listed.ok === false) throw failure('config', listed);
  const filters = guardFor(listed.out.split('\n'));
  if (filters === null) throw new Error('a git filter of this repository cannot be switched off');
  // writing our own index and ref would run `post-index-change` and `reference-transaction`; `safecrlf` would refuse to add some files
  const guard = [...filters, '-c', 'core.hooksPath=/dev/null', '-c', 'core.safecrlf=false', '-c', 'diff.autoRefreshIndex=true'];
  return async (cwd: string, args: string[], { index, env, ...options }: { index?: string; env?: NodeJS.ProcessEnv; input?: string; timeoutMs?: number } = {}) => {
    const result = await git.run(cwd, [...guard, ...args], { ...options, env: { ...env, ...(index !== undefined && { GIT_INDEX_FILE: index }) } });
    if (result.ok === false) throw failure(args[0]!, result);
    return result.out;
  };
}

/**
 * Keeps in `refs/carrier/snapshots/<session>/start` what the repository holds under `folder`: tracked and untracked files, no ignored one and
 * none of `leftOut`. Null when `folder` is in no repository. Throws when git fails.
 */
export async function takeStartState(git: Git, folder: string, sessionId: string): Promise<StartState | null> {
  const found = await git.run(folder, ['rev-parse', '--show-toplevel', '--absolute-git-dir', '--show-prefix']);
  if (found.ok === false) {
    if (noRepository(found)) return null;
    throw failure('rev-parse', found);
  }
  const [top, gitDir, prefix = ''] = found.out.split('\n') as [string, string, string?];
  const run = await guarded(git, folder);
  const spec = prefix === '' ? ':/' : `:(literal)${prefix}`;
  const tracked = await run(top, ['ls-files', '-s', '-z', '--', spec]);
  const untracked = records(await run(top, ['ls-files', '-o', '--exclude-standard', '-z', '--', spec]));
  const leftOut = untracked.filter((path) => {
    const stats = lstatSync(join(top, path), { throwIfNoEntry: false });
    return path.endsWith('/') || (stats?.isFile() === true && stats.size > MAX_UNTRACKED_BYTES); // `/`: a repository inside
  });
  const index = startIndexIn(gitDir, sessionId);
  const discard = () => [index, `${index}.lock`].forEach((path) => rmSync(path, { force: true }));
  discard();
  try {
    // The paths the person's index has, without what it knows of their files, so every one is read again as it is on disk.
    await run(top, ['read-tree', '--empty'], { index });
    if (tracked !== '') await run(top, ['update-index', '-z', '--index-info'], { index, input: tracked });
    if (tracked !== '' || untracked.length > leftOut.length) await run(top, ['add', '-A', '--', spec, ...leftOut.map((path) => `:(exclude,literal)${path}`)], { index, timeoutMs: ADD_TIMEOUT_MS });
    const tree = (await run(top, ['write-tree'], { index })).trim();
    const commit = (await run(top, ['commit-tree', tree, '-m', 'Carrier starting state'], { env: IDENTITY })).trim();
    const ref = `${REFS}/${sessionId}/start`;
    await run(top, ['update-ref', ref, commit]);
    return { ref, leftOut: leftOut.map((path) => path.slice(prefix.length)) };
  } catch (error) {
    discard();
    throw error;
  }
}

type Guarded = Awaited<ReturnType<typeof guarded>>;

/** The session's own index of the starting state, made from its ref when it is not there. */
async function startIndex(run: Guarded, folder: string, sessionId: string, start: StartState): Promise<string> {
  const gitDir = (await run(folder, ['rev-parse', '--absolute-git-dir'])).trim();
  const index = startIndexIn(gitDir, sessionId);
  // a worktree that came back has a new git folder, without the index: made aside and moved, so two reads at once do not meet on its lock
  if (existsSync(index) === false) {
    const fresh = `${index}.${randomUUID()}`;
    await run(folder, ['read-tree', start.ref], { index: fresh });
    renameSync(fresh, index);
  }
  return index;
}

/**
 * What differs under `folder` from the starting state: at most `MAX_CHANGES` files by path, relative to `folder`, and how many there are.
 * `U` is one git does not track, `A` one it tracks. Nothing is written but the session's own index. Throws when git fails.
 */
export async function changesSince(git: Git, folder: string, sessionId: string, start: StartState): Promise<SessionChanges> {
  const run = await guarded(git, folder);
  const index = await startIndex(run, folder, sessionId, start);
  // a submodule's own files are not looked at: git would run that repository's filters
  const diff = (format: string) => run(folder, ['diff', format, ...SAFE_DIFF, '--relative', '--ignore-submodules=dirty', '-z', '--', '.'], { index });
  const statuses = records(await diff('--name-status'));
  const numbers = new Map(parseNumstat(await diff('--numstat')).map((row) => [row.path, row]));
  const [before, tracked, others] = (
    await Promise.all([
      run(folder, ['ls-files', '-z', '--', '.'], { index }),
      run(folder, ['ls-files', '-z', '--', '.']),
      run(folder, ['ls-files', '-o', '--exclude-standard', '-z', '--', '.']),
    ])
  ).map(records) as [string[], string[], string[]];

  const known = new Set([...before, ...start.leftOut]);
  const present = (path: string) => {
    const stats = lstatSync(join(folder, path), { throwIfNoEntry: false });
    return stats?.isFile() === true || stats?.isSymbolicLink() === true;
  };
  const changed: Pick<Change, 'path' | 'status'>[] = [];
  for (let i = 0; i < statuses.length; i += 2) changed.push({ path: statuses[i + 1]!, status: statuses[i] === 'D' ? 'D' : 'M' });
  for (const path of new Set(tracked)) if (known.has(path) === false && present(path)) changed.push({ path, status: 'A' });
  for (const path of others) if (known.has(path) === false && path.endsWith('/') === false) changed.push({ path, status: 'U' });
  changed.sort((a, b) => (a.path < b.path ? -1 : a.path > b.path ? 1 : 0));

  const files: Change[] = [];
  // one file at a time, as `files` counts them
  for (const { path, status } of changed.slice(0, MAX_CHANGES)) {
    let { added, removed } = numbers.get(path) ?? { added: 0, removed: 0 };
    if (status === 'A' || status === 'U') {
      const text = await readUntracked(folder, path);
      added = text === 'binary' || text === 'too-big' || text === 'gone' ? 0 : lineCount(text);
    }
    files.push({ path, status, added, removed });
  }
  return { files, total: changed.length, truncated: changed.length > files.length };
}

/** Whether the starting state is still there to count from: a repository made again has lost it. */
export const hasStartState = async (git: Git, folder: string, start: StartState) => (await git.run(folder, ['-c', 'core.fsmonitor=false', 'rev-parse', '--verify', '--quiet', `${start.ref}^{commit}`])).ok;

/** How a file differs from the starting state: git's own diff of it (`-U3`, hunks only), or why there is none to draw. */
export type FileDiffText = { text: string } | { note: 'binary' | 'too-big' | 'no-changes' };
/** A file of that many changed lines is not read: its diff would not fit the reply. */
export const MAX_DIFF_LINES = 20_000;

/**
 * The diff of one file under `folder` (`path` relative to it, a file and not a folder) against the starting state. A file the state has is diffed by git, in
 * the session's own index, so deleted lines come out as removed ones; one it does not have, and git knows or lists as untracked, is all added (as `files`
 * reads an untracked file); the rest, an ignored one included, is not a change. No filter, hook, textconv or external diff runs. Throws when git fails.
 */
export async function diffSince(git: Git, folder: string, sessionId: string, start: StartState, path: string): Promise<FileDiffText> {
  const run = await guarded(git, folder);
  const index = await startIndex(run, folder, sessionId, start);
  const spec = `:(literal)${path}`;
  const listed = async (args: string[], options: { index?: string } = {}) => records(await run(folder, ['ls-files', ...args, '-z', '--', spec], options)).includes(path);
  if (await listed([], { index })) {
    // a submodule's own files are not looked at, as in `changesSince`
    const diff = (...format: string[]) => run(folder, ['diff', ...format, ...SAFE_DIFF, '--relative', '--ignore-submodules=dirty', '-z', '--', spec], { index });
    const numbers = await diff('--numstat');
    if (numbers.startsWith('-\t-\t')) return { note: 'binary' };
    const [row] = parseNumstat(numbers);
    if (row === undefined) return { note: 'no-changes' };
    if (row.added + row.removed > MAX_DIFF_LINES) return { note: 'too-big' };
    const text = await diff('-U3');
    return text === '' ? { note: 'no-changes' } : { text };
  }
  if (start.leftOut.includes(path) || ((await listed([])) || (await listed(['-o', '--exclude-standard']))) === false) return { note: 'no-changes' };
  const content = await readUntracked(folder, path);
  if (content === 'binary' || content === 'too-big') return { note: content };
  const count = content === 'gone' ? 0 : lineCount(content);
  if (count === 0) return { note: 'no-changes' };
  // the diff git would show once the file is added
  return { text: `@@ -0,0 +1${count === 1 ? '' : `,${count}`} @@\n` + content.split('\n').slice(0, count).map((line) => `+${line}`).join('\n') + '\n' };
}
