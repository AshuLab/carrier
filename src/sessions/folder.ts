import { accessSync, constants, existsSync, readFileSync, realpathSync, statSync } from 'node:fs';
import { basename, dirname, isAbsolute, join, relative, resolve, sep } from 'node:path';
import { sessionsPlacesOf, enginePlacesOf } from '../config/places.ts';
import { ChatRefused } from './runner.ts';

// A session never works in the engine's folder (ADR 0034); the projects folder also stays out of the sessions service's own state, logs, worktrees, scratch folders (ADR 0105), pending and sessions.
const engineFolders = (home: string) => [enginePlacesOf(home).dir];
const sessionsOwnFolders = (home: string) => [...engineFolders(home), sessionsPlacesOf(home).state, sessionsPlacesOf(home).logs, sessionsPlacesOf(home).worktrees, sessionsPlacesOf(home).scratch, sessionsPlacesOf(home).calls, sessionsPlacesOf(home).pending, sessionsPlacesOf(home).data];

// The real path of a path that may not exist yet: its nearest existing ancestor, resolved, plus the rest.
export const realOfNearest = (path: string): string => {
  try {
    return realpathSync.native(path); // native: it gives the case the disk has, which `realpathSync` does not on a filesystem that ignores case
  } catch {
    const parent = dirname(path);
    return parent === path ? path : join(realOfNearest(parent), basename(path));
  }
};

/** The real path of the folder a session may work in, or a `ChatRefused` saying why not. A symlink into an engine folder is refused too. */
export function checkFolder(folder: string, home: string): string {
  if (isAbsolute(folder) === false) throw new ChatRefused('folder.notAbsolute', 'The folder must be an absolute path');
  let real: string;
  try {
    real = realpathSync.native(folder);
  } catch {
    throw new ChatRefused('folder.missing', 'That folder does not exist');
  }
  if (statSync(real).isDirectory() === false) throw new ChatRefused('folder.notDirectory', 'That path is not a folder');
  const inside = insideCarrier(real, home, engineFolders);
  if (inside !== undefined) throw new ChatRefused('folder.insideCarrier', `That folder is inside Carrier's own ${inside} folder; a chat never works there`, { folder: inside });
  return real;
}

/** `checkFolder` for a folder a new session is asked to work in: never `sessions/scratch`, `sessions/calls` or what is under them, since a folder there is its session's alone (ADR 0105, 0115). */
export function checkNewSessionFolder(folder: string, home: string): string {
  const real = checkFolder(folder, home);
  const inside = insideCarrier(real, home, (carrier) => [sessionsPlacesOf(carrier).scratch, sessionsPlacesOf(carrier).calls]);
  if (inside !== undefined) throw new ChatRefused('folder.insideCarrier', `That folder is inside Carrier's own ${inside} folder; a chat never works there`, { folder: inside });
  return real;
}

/** The Carrier folder (relative to the home) that `real` lies in, if any. */
function insideCarrier(real: string, home: string, folders: (home: string) => string[]): string | undefined {
  const realHome = realOfNearest(home);
  const refused = folders(realHome).find((folder) => real === folder || real.startsWith(folder + sep));
  return refused === undefined ? undefined : relative(realHome, refused);
}

/** Whether `folder` (an existing, readable real path) is inside a git worktree linked to another repository. */
function isLinkedWorktree(folder: string): boolean {
  let dir = folder;
  for (;;) {
    const dotGit = join(dir, '.git');
    try {
      const stat = statSync(dotGit);
      if (stat.isDirectory()) return false;
      if (stat.isFile() === false) return false;
      const line = readFileSync(dotGit, 'utf8')
        .split(/\r?\n/)
        .find((entry) => entry.startsWith('gitdir:'));
      if (line === undefined) return false;
      const target = line.slice('gitdir:'.length).trim();
      if (target === '') return false;
      const gitDir = resolve(dir, target);
      const commondir = join(gitDir, 'commondir');
      if (existsSync(commondir) === false) return false;
      return resolve(gitDir, readFileSync(commondir, 'utf8').trim()) !== gitDir;
    } catch {
      // `.git` does not exist here or could not be read; keep walking up unless we hit the root.
    }
    const parent = dirname(dir);
    if (parent === dir) return false;
    dir = parent;
  }
}

/**
 * The real path of a folder that can be added as a project, or a `ChatRefused` saying why not.
 * Refuses relative paths, missing paths, files, unreadable folders, Carrier's own folders (symlinks resolved), and worktrees linked to another project.
 */
export function checkProjectFolder(folder: string, home: string): string {
  if (isAbsolute(folder) === false) throw new ChatRefused('folder.notAbsolute', 'The folder must be an absolute path');
  let real: string;
  try {
    real = realpathSync.native(folder);
  } catch (error) {
    const code = (error as NodeJS.ErrnoException).code;
    throw code === 'EACCES' || code === 'EPERM' ? new ChatRefused('folder.unreadable', 'That folder cannot be read') : new ChatRefused('folder.missing', 'That folder does not exist');
  }
  if (statSync(real).isDirectory() === false) throw new ChatRefused('folder.notDirectory', 'That path is not a folder');
  try {
    accessSync(real, constants.R_OK | constants.X_OK);
  } catch {
    throw new ChatRefused('folder.unreadable', 'That folder cannot be read');
  }
  const inside = insideCarrier(real, home, sessionsOwnFolders);
  if (inside !== undefined) throw new ChatRefused('folder.projectInsideCarrier', `That folder is inside Carrier's own ${inside} folder; a project cannot live there`, { folder: inside });
  if (isLinkedWorktree(real)) throw new ChatRefused('folder.linkedWorktree', 'That folder is a worktree linked to another project');
  return real;
}

/** The projects folder as the host will use it (it may not exist yet), or a `ChatRefused` saying why not. The engine-folder rule of `checkFolder` plus the sessions service's own state, logs and worktrees, with symlinks resolved. */
export function checkProjectsFolder(folder: string, home: string): string {
  if (isAbsolute(folder) === false) throw new ChatRefused('folder.projectsNotAbsolute', 'The projects folder must be an absolute path');
  const real = realOfNearest(folder);
  const inside = insideCarrier(real, home, sessionsOwnFolders);
  if (inside !== undefined) throw new ChatRefused('folder.insideCarrier', `That folder is inside Carrier's own ${inside} folder; a chat never works there`, { folder: inside });
  return folder;
}

const repositoryPattern = /^(?:https:\/\/(?:[^@/\s]+@)?github\.com\/|(?:ssh:\/\/)?git@github\.com[:/]|github\.com\/)?([\w-]+)\/([\w.-]+?)(?:\.git)?\/?$/i;

/** `owner/name`, lower case, of a GitHub repository written as `https`, `ssh` or `owner/name` (with or without `.git` and a trailing slash); null for any other host and for what is not an address. */
export function repositoryKey(address: string): string | null {
  const found = repositoryPattern.exec(address.trim());
  if (found === null || found[2] === '.' || found[2] === '..') return null;
  return `${found[1]}/${found[2]}`.toLowerCase();
}

/** Whether two addresses are one repository (ADR 0063). Shared table with the app's `sameRepository`: `apple/Tests/Fixtures/same-repository.json`. */
export function sameRepository(a: string, b: string): boolean {
  const key = repositoryKey(a);
  return key !== null && key === repositoryKey(b);
}

// the URL form `ssh://git@host[:port]/o/n` has a port; the scp form `git@host:o/n` has none, so in `git@host:123/app.git` the `123` is the owner
const ALIASED = /^(?:ssh:\/\/git@([A-Za-z0-9][\w.-]*)(?::\d+)?\/|git@([A-Za-z0-9][\w.-]*):)([\w.-]+\/[\w.-]+)\/?$/;

/** The hosts `ssh -G` names for GitHub itself: an alias that reaches one of them is a GitHub remote. */
export const GITHUB_SSH_HOSTS = ['github.com', 'ssh.github.com'];

/** The host and the `owner/name` path of an ssh remote written `git@host:path` or `ssh://git@host[:port]/path`, whatever the host is (it may be an alias of the person's ssh config); null for any other shape. Shared table with the app's `sshAliasedRemote`: `apple/Tests/Fixtures/ssh-alias.json`. */
export function sshAliasOf(url: string): { host: string; path: string } | null {
  const found = ALIASED.exec(url.trim());
  return found === null ? null : { host: (found[1] ?? found[2])!, path: found[3]! };
}

/** `owner/name` of a GitHub remote in its https or ssh form (with or without `.git`, a trailing slash or credentials); null for any other remote. */
export function parseOrigin(url: string): { owner: string; name: string } | null {
  const found = /^(?:https:\/\/(?:[^@/\s]+@)?github\.com\/|(?:ssh:\/\/)?git@github\.com[:/])([\w.-]+)\/([\w.-]+?)(?:\.git)?\/?$/i.exec(url.trim());
  if (found === null || [found[1], found[2]].some((part) => part === '.' || part === '..')) return null;
  return { owner: found[1]!, name: found[2]! };
}
