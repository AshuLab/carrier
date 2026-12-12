import { realpath, stat } from 'node:fs/promises';
import { homedir } from 'node:os';
import { isAbsolute, relative, resolve, sep } from 'node:path';
import { createScopedLogger } from '@ashulab/universal-logger';
import { resolveInside } from './explorer.ts';

// Whether a name the agent wrote in the conversation is a link (docs/specs/file-explorer.md, ADR 0093). It is the one explorer request that takes a name
// that may be absolute or start with `~`, so it answers nothing but whether the name is there, what it is and where: no content, no listing, no size.

const log = createScopedLogger('sessions');

/** How many names a request may ask at once. */
export const MAX_LINK_NAMES = 200;

/** `inside`: in the session's folder, `path` relative to it with `/` ('' is the folder itself); otherwise `path` is absolute. */
export type SessionLink = { name: string; kind: 'file' | 'folder'; inside: boolean; path: string; line?: number };

// `src/a.ts:42`, `src/a.ts:42:7` and `src/a.ts:42-50` are `src/a.ts`, at its line 42
const WITH_LINE = /^(.+?):(\d{1,9})(?:[:-]\d{1,9})*$/s;
// what the disk says of a name that is no file: not an error of the service
const ABSENT = new Set(['ENOENT', 'ENOTDIR', 'ELOOP', 'ENAMETOOLONG', 'EACCES', 'EPERM']);

const isGit = (segment: string) => segment.toLowerCase() === '.git';

/** The file or folder a name is, or null when it names nothing the host has. `root` is the resolved folder of the session. */
async function linkOf(root: string, folder: string, name: string): Promise<SessionLink | null> {
  const parts = WITH_LINE.exec(name);
  const text = parts?.[1] ?? name;
  const line = parts === null || Number(parts[2]) < 1 ? undefined : Number(parts[2]);
  if (text === '' || text.includes('\0')) return null;
  const expanded = text === '~' || text.startsWith('~/') ? homedir() + text.slice(1) : text;
  const absolute = isAbsolute(expanded) ? resolve(expanded) : resolve(folder, expanded);
  try {
    const real = await realpath(absolute);
    const found = await stat(real);
    const kind = found.isDirectory() ? 'folder' : found.isFile() ? 'file' : null;
    // `src/` names a folder and no file
    if (kind === null || (kind === 'file' && /[\\/]$/.test(text))) return null;
    const path = relative(root, real);
    const segments = path === '' ? [] : path.split(sep);
    const inside = isAbsolute(path) === false && segments[0] !== '..' && segments.some(isGit) === false;
    return { name, kind, inside, path: inside ? segments.join('/') : absolute, ...(line !== undefined && { line }) };
  } catch (error) {
    const code = (error as NodeJS.ErrnoException).code ?? '';
    if (ABSENT.has(code) === false) log.warn('a name in a conversation could not be looked at', { code });
    return null;
  }
}

/**
 * The names that are a file or a folder of the host, in the order they were asked, each once. A name that is not absolute is looked for from the
 * session's folder. A failure of the folder itself is the explorer's (`folder.missing`, `folder.unreadable`).
 */
export async function sessionLinks(folder: string, names: string[]): Promise<{ links: SessionLink[] }> {
  const { root } = await resolveInside(folder, '');
  const found = await Promise.all([...new Set(names)].map((name) => linkOf(root, folder, name)));
  return { links: found.filter((link) => link !== null) };
}
