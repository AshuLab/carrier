import { lstat, readdir, realpath, stat } from 'node:fs/promises';
import { basename, isAbsolute, join, relative, sep } from 'node:path';
import { createScopedLogger } from '@ashulab/universal-logger';
import type { Git } from './git.ts';
import { ChatRefused } from './runner.ts';
import { changesSince, hasStartState, inRepository, type SessionChanges, type StartState } from './snapshot.ts';

// What the file explorer reads of a session's folder (docs/specs/file-explorer.md, ADR 0091 and 0093). Read-only: every path is relative
// to the folder and checked before the disk is touched and again on what it resolves to, and no code of the repository runs.

const log = createScopedLogger('sessions');

export const MAX_ENTRIES = 2000;

/** The names of the folders a program makes (dependencies, build output, caches): one is left out of the tree when git ignores it, or, with no git, always. */
export const GENERATED_FOLDERS: ReadonlySet<string> = new Set([
  'node_modules', 'bower_components', 'Pods', '.build', 'build', 'dist', 'out', 'target', 'DerivedData', '.gradle', '.next', '.nuxt', '.output', '.svelte-kit', '.expo',
  '.turbo', '.parcel-cache', '.cache', 'coverage', '.venv', 'venv', '__pycache__', '.pytest_cache', '.mypy_cache', '.ruff_cache', '.tox', '.terraform',
]);

export type SessionRoot = { name: string; path: string; branch: string | null; git: boolean; tracked: boolean };
/** `folder` is said of a link that leads to a folder inside the session's folder, which is what can be expanded. */
export type Entry = { name: string; kind: 'folder' | 'file' | 'link'; size: number; modifiedAt: number; executable: boolean; ignored: boolean; folder?: true };
/** `hidden` counts the generated folders left out. */
export type SessionFolder = { entries: Entry[]; truncated: boolean; hidden: number };

const isGit = (name: string) => name.toLowerCase() === '.git';
const code = (error: unknown) => (error as NodeJS.ErrnoException).code ?? '';
const refusedRead = (error: unknown) => {
  if (['ENOENT', 'ENOTDIR', 'ELOOP', 'ENAMETOOLONG'].includes(code(error))) return new ChatRefused('folder.missing', 'That folder does not exist');
  if (['EACCES', 'EPERM'].includes(code(error))) return new ChatRefused('folder.unreadable', 'That folder cannot be read');
  return error;
};
const resolved = async (path: string) => {
  try {
    return await realpath(path);
  } catch (error) {
    throw refusedRead(error);
  }
};

/** The segments of `target` below `root` (both resolved), or null when it is not inside it. */
function below(root: string, target: string): string[] | null {
  const path = relative(root, target);
  if (path === '') return [];
  const segments = path.split(sep);
  return isAbsolute(path) || segments[0] === '..' ? null : segments;
}

/**
 * The resolved folder of the session and what `path` (relative to it, with `/`; '' is the folder) resolves to inside it. Refuses an
 * absolute path, any `..` segment and any `.git` segment whatever its case, and a symlink that leads out of the folder or into `.git`.
 */
export async function resolveInside(folder: string, path: string): Promise<{ root: string; target: string }> {
  if (isAbsolute(path)) throw new ChatRefused('files.absolute', "A path in the session's folder cannot be absolute");
  const segments = path.split('/').filter((segment) => segment !== '' && segment !== '.');
  if (segments.includes('..')) throw new ChatRefused('files.climbs', 'A path with ".." is not read');
  if (segments.some(isGit)) throw new ChatRefused('files.git', 'Nothing inside .git is read');
  const root = await resolved(folder);
  const target = await resolved(join(root, ...segments));
  const real = below(root, target);
  if (real === null) throw new ChatRefused('files.outside', "That link leads out of the session's folder and is not followed");
  if (real.some(isGit)) throw new ChatRefused('files.git', 'Nothing inside .git is read');
  return { root, target };
}

/** The root of a session: its name and path, and its branch when it is a repository (null on a detached head). */
export async function sessionRoot(git: Git, folder: string, start: StartState | null = null): Promise<SessionRoot> {
  const { root } = await resolveInside(folder, '');
  const inside = await git.run(root, ['rev-parse', '--is-inside-work-tree']);
  const repository = inside.ok && inside.out.trim() === 'true';
  const head = repository ? await git.run(root, ['symbolic-ref', '--quiet', '--short', 'HEAD']) : undefined;
  const tracked = repository && start !== null && (await hasStartState(git, root, start));
  return { name: basename(folder) || folder, path: folder, branch: head?.ok === true ? head.out.trim() : null, git: repository, tracked };
}

/** What changed under the session's folder since it began; git's own words are logged by nobody and answered to nobody. */
export async function sessionChanges(git: Git, folder: string, sessionId: string, start: StartState | null): Promise<SessionChanges> {
  const { root } = await resolveInside(folder, '');
  if (start === null || inRepository(root) === false) throw new ChatRefused('files.notTracked', 'Changes are not tracked in this folder');
  try {
    return await changesSince(git, root, sessionId, start);
  } catch (error) {
    log.error('what changed in a session folder could not be read', error, { sessionId });
    throw new ChatRefused('files.changesFailed', 'What changed could not be read');
  }
}

/** The names of `folder` that git ignores; null when git cannot say (no repository). */
async function ignoredAmong(git: Git, folder: string, names: string[]): Promise<Set<string> | null> {
  // The patterns alone first: against the index git reads all of it once per name (600 ms for 2,000 names in a repository of 50,000 files),
  // so only what matches is asked again, to leave out what is tracked.
  const matched = await checkIgnore(git, folder, ['--no-index'], names);
  return matched === null ? null : checkIgnore(git, folder, [], [...matched]);
}

async function checkIgnore(git: Git, folder: string, flags: string[], names: string[]): Promise<Set<string> | null> {
  if (names.length === 0) return new Set();
  // `./` keeps a name from being read as pathspec magic; the fsmonitor hook is the repository's code and never runs
  const result = await git.run(folder, ['-c', 'core.fsmonitor=false', 'check-ignore', ...flags, '-z', '--stdin'], { input: names.map((name) => `./${name}\0`).join('') });
  if (result.ok) return new Set(result.out.split('\0').filter(Boolean).map((path) => path.slice(2)));
  if (result.code === 1) return new Set(); // none of them
  // git's own words can hold a URL: they are not logged
  if (/not a git repository/.test(result.stderr) === false) log.warn('git could not say what it ignores in a session folder', { code: result.code, timedOut: result.timedOut === true });
  return null;
}

const byName = (a: string, b: string) => (a.toLowerCase() < b.toLowerCase() ? -1 : a.toLowerCase() > b.toLowerCase() ? 1 : a < b ? -1 : 1);

/**
 * The entries of a folder of the session: folders first, then by name without regard to case, at most `MAX_ENTRIES`. `.git` is never one of
 * them, and a generated folder is left out unless `generated` asks for it.
 */
export async function sessionFolder(git: Git, folder: string, path: string, generated = false): Promise<SessionFolder> {
  const { root, target } = await resolveInside(folder, path);
  let dirents;
  try {
    if ((await stat(target)).isDirectory() === false) throw new ChatRefused('folder.notDirectory', 'That path is not a folder');
    dirents = await readdir(target, { withFileTypes: true });
  } catch (error) {
    throw refusedRead(error);
  }
  const listed = await Promise.all(
    dirents
      .filter((dirent) => isGit(dirent.name) === false && (dirent.isDirectory() || dirent.isFile() || dirent.isSymbolicLink()))
      .map(async (dirent) => {
        const kind = dirent.isDirectory() ? ('folder' as const) : dirent.isFile() ? ('file' as const) : ('link' as const);
        // a link is a folder to the tree only when it can be expanded
        let opens = kind === 'folder';
        if (kind === 'link') {
          const to = await realpath(join(target, dirent.name)).catch(() => undefined);
          const inside = to === undefined ? null : below(root, to);
          opens = inside !== null && inside.some(isGit) === false && (await stat(to!).catch(() => undefined))?.isDirectory() === true;
        }
        return { name: dirent.name, kind, opens };
      }),
  );
  const candidates = generated ? [] : listed.filter((entry) => entry.opens && GENERATED_FOLDERS.has(entry.name)).map((entry) => entry.name);
  const hidden = new Set((await ignoredAmong(git, target, candidates)) ?? candidates);
  const shown = listed.filter((entry) => hidden.has(entry.name) === false).sort((a, b) => Number(b.opens) - Number(a.opens) || byName(a.name, b.name));
  const kept = shown.slice(0, MAX_ENTRIES);
  const ignored = await ignoredAmong(git, target, kept.map((entry) => entry.name));
  const entries = await Promise.all(
    kept.map(async ({ name, kind, opens }): Promise<Entry[]> => {
      const found = await lstat(join(target, name)).catch(() => undefined); // gone since it was listed
      if (found === undefined) return [];
      return [{ name, kind, size: found.size, modifiedAt: Math.round(found.mtimeMs), executable: kind === 'file' && (found.mode & 0o111) !== 0, ignored: ignored?.has(name) === true, ...(kind === 'link' && opens && { folder: true as const }) }];
    }),
  );
  return { entries: entries.flat(), truncated: shown.length > MAX_ENTRIES, hidden: hidden.size };
}
