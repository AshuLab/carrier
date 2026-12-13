import { readdir, realpath, stat } from 'node:fs/promises';
import { join } from 'node:path';
import { createScopedLogger } from '@ashulab/universal-logger';
import { below, GENERATED_FOLDERS, ignoredAmong, isGit, refusedRead, resolveInside } from './explorer.ts';
import type { Git } from './git.ts';

// Finding a file of the session's folder by name (docs/specs/file-explorer.md, "The requests"): it walks what the tree shows and answers paths, never content, so a probable
// secret is found by its name like any other file. No git filter, hook or textconv runs: git is asked only which generated folders it ignores, as the tree asks.

const log = createScopedLogger('sessions');

export const MAX_MATCHES = 50;
export const MAX_QUERY = 256;
/** Files looked at before the walk stops and says the answer is cut (a batch of folders being read is finished first, so a few more are looked at). */
export const MAX_SCANNED = 200_000;
// directories read at once: each holds a file descriptor while it is read
const AT_ONCE = 64;

/** `truncated`: there are more matches than the answer holds, or the walk stopped before the end of the folder. */
export type SessionSearch = { matches: { path: string }[]; truncated: boolean };

// the letters without their accents, lowercase, as the command palette matches
const fold = (text: string) => (/[^\x00-\x7f]/.test(text) ? text.normalize('NFD').replace(/\p{M}/gu, '') : text).toLowerCase();

// the letters of `word` in order and close together (no further apart than twice its length), as the command palette matches: "login" is not in "long-file-name"
const inOrder = (word: string, text: string) => {
  for (let start = text.indexOf(word[0]!); start >= 0; start = text.indexOf(word[0]!, start + 1)) {
    let at = start;
    let matched = 1;
    while (matched < word.length && at + 1 < text.length) if (text[++at] === word[matched]) matched++;
    if (matched === word.length && at - start <= word.length * 2) return true;
  }
  return false;
};

/** How well one word matches a path (already folded), or null: the name equal to it, starting with it, holding it, then the path holding it, then its letters in order. */
function wordScore(word: string, path: string): number | null {
  const name = path.slice(path.lastIndexOf('/') + 1);
  if (name === word) return 1000;
  const inName = name.indexOf(word);
  if (inName === 0) return 600 - Math.min(name.length, 99);
  if (inName > 0) return 400 - Math.min(inName, 99);
  const inPath = path.indexOf(word);
  if (inPath >= 0) return 200 - Math.min(inPath, 99);
  // a short word in order matches nearly anything
  if (word.length < 3) return null;
  return inOrder(word, name) ? 50 : inOrder(word, path) ? 10 : null;
}

/** The paths every word of `query` matches, best first, at most `limit`; a tie goes to the shorter path and then to the first by name. `more` says there were more. */
export function rankFiles(paths: string[], query: string, limit = MAX_MATCHES): { found: string[]; more: boolean } {
  const words = fold(query).split(/\s+/).filter((word) => word !== '');
  if (words.length === 0) return { found: [], more: false };
  const scored: { path: string; score: number }[] = [];
  for (const path of paths) {
    const folded = fold(path);
    let score = 0;
    for (const word of words) {
      const one = wordScore(word, folded);
      if (one === null) {
        score = -1;
        break;
      }
      score += one;
    }
    if (score >= 0) scored.push({ path, score });
  }
  scored.sort((a, b) => b.score - a.score || a.path.length - b.path.length || (a.path < b.path ? -1 : 1));
  return { found: scored.slice(0, limit).map((match) => match.path), more: scored.length > limit };
}

/** The relative paths of the files the tree shows below `root`, and whether the walk stopped at `MAX_SCANNED`. Links are not followed into folders, so a loop ends. */
async function filesOf(git: Git, root: string, limit: number): Promise<{ files: string[]; stopped: boolean }> {
  const files: string[] = [];
  let level = [''];
  const visit = async (dir: string): Promise<string[]> => {
    const at = join(root, dir);
    let dirents;
    try {
      dirents = await readdir(at, { withFileTypes: true });
    } catch (error) {
      // the folder itself must be readable; one inside it that is not is left out
      if (dir === '') throw refusedRead(error);
      return [];
    }
    const named = (name: string) => (dir === '' ? name : `${dir}/${name}`);
    const folders: string[] = [];
    for (const dirent of dirents) {
      if (isGit(dirent.name)) continue;
      if (dirent.isDirectory()) folders.push(dirent.name);
      else if (dirent.isFile()) files.push(named(dirent.name));
      else if (dirent.isSymbolicLink()) {
        // a link to a file inside the folder is a file of it; a link out of the folder, into `.git` or to a folder is not followed
        const to = await realpath(join(at, dirent.name)).catch(() => undefined);
        const inside = to === undefined ? null : below(root, to);
        if (inside !== null && inside.some(isGit) === false && (await stat(to!).catch(() => undefined))?.isFile() === true) files.push(named(dirent.name));
      }
    }
    const generated = folders.filter((name) => GENERATED_FOLDERS.has(name));
    // as the tree: a generated folder is left out when git ignores it, or, with no git, always
    const left = new Set((await ignoredAmong(git, at, generated)) ?? generated);
    return folders.filter((name) => left.has(name) === false).map(named);
  };
  while (level.length > 0) {
    const next: string[] = [];
    for (let from = 0; from < level.length; from += AT_ONCE) {
      if (files.length >= limit) return { files, stopped: true };
      next.push(...(await Promise.all(level.slice(from, from + AT_ONCE).map(visit))).flat());
    }
    level = next;
  }
  return { files, stopped: false };
}

/**
 * The files of the session's folder whose name or path the words of `query` match, at most `MAX_MATCHES`, best first, over what the tree shows: no `.git`, no generated folder
 * and no link followed out of the folder. A probable secret is found by its name, as nothing is read. Walked again each time (ponytail: no index; one in memory is the upgrade
 * when the measures in the spec stop being enough).
 */
export async function sessionSearch(git: Git, folder: string, query: string, limit = MAX_SCANNED): Promise<SessionSearch> {
  const { root } = await resolveInside(folder, '');
  const { files, stopped } = await filesOf(git, root, limit);
  if (stopped) log.warn('a search of a session folder stopped before the end of the folder', { scanned: files.length });
  const { found, more } = rankFiles(files, query);
  return { matches: found.map((path) => ({ path })), truncated: more || stopped };
}
