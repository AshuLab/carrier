import { basename } from 'node:path';
import { createScopedLogger } from '@ashulab/universal-logger';
import { MAX_DIFF_ROWS, MAX_LINE } from '../control/files.ts';
import { resolveInside, SECRET, segmentsOf } from './explorer.ts';
import type { Git } from './git.ts';
import { ChatRefused } from './runner.ts';
import { diffSince, inRepository, type StartState } from './snapshot.ts';

// The diff of one file of a session against the starting state (docs/specs/file-explorer.md, ADR 0092): the rows the engine's `fileDiff` answers, read from
// the session's own snapshot. The same path rules and secret rule as `sessionFile`, and no code of the repository runs.

const log = createScopedLogger('sessions');

/** The rows of a reply weigh at most this much as JSON, far under the 8 MiB a message holds. */
export const MAX_DIFF_BYTES = 4 * 1024 * 1024;

export type SessionDiff = {
  /** '@' is a hunk separator whose text is git's `@@ -a,b +c,d @@` header. */
  rows: { sign: '+' | '-' | ' ' | '@'; text: string }[];
  /** The rows were cut: past `MAX_DIFF_ROWS`, a line past `MAX_LINE` characters, or the bytes of `MAX_DIFF_BYTES`. */
  truncated: boolean;
  /** Set, with no rows, when there is nothing to draw: `secret` is a probable secret whose diff the person has not asked for. */
  note: 'binary' | 'too-big' | 'no-changes' | 'secret' | null;
};

const nothing = (note: NonNullable<SessionDiff['note']>): SessionDiff => ({ rows: [], truncated: false, note });

/**
 * What `path` resolves to inside the folder, or null for a file that is gone (a deleted one has a diff): then the nearest folder that is there must be inside
 * the session's folder, so a path through a link that leads out is refused as it is for a read.
 */
async function resolvedOrGone(folder: string, path: string): Promise<string | null> {
  try {
    return (await resolveInside(folder, path)).target;
  } catch (error) {
    if (error instanceof ChatRefused === false || error.code !== 'folder.missing') throw error;
  }
  const segments = segmentsOf(path);
  for (let kept = segments.length - 1; kept >= 0; kept--) {
    try {
      await resolveInside(folder, segments.slice(0, kept).join('/'));
      return null;
    } catch (error) {
      if (error instanceof ChatRefused === false || error.code !== 'folder.missing') throw error;
    }
  }
  throw new ChatRefused('folder.missing', 'That folder does not exist');
}

/** The rows of git's diff text: the hunks, cut at the caps. */
function rowsOf(text: string): SessionDiff {
  const all = text.split('\n');
  const first = all.findIndex((line) => line.startsWith('@@'));
  if (first < 0) return nothing(/^Binary files /m.test(text) ? 'binary' : 'no-changes');
  const rows: SessionDiff['rows'] = [];
  let truncated = false;
  let bytes = 0;
  for (const line of all.slice(first)) {
    const hunk = /^@@ -\d+(?:,\d+)? \+\d+(?:,\d+)? @@/.exec(line);
    const sign = line[0];
    if (hunk === null && sign !== '+' && sign !== '-' && sign !== ' ') continue; // `\ No newline at end of file`, and the last empty line
    const row: SessionDiff['rows'][number] = hunk === null ? { sign: sign as '+' | '-' | ' ', text: line.slice(1, MAX_LINE + 1) } : { sign: '@', text: hunk[0] };
    bytes += Buffer.byteLength(JSON.stringify(row)) + 1;
    if (rows.length === MAX_DIFF_ROWS || bytes > MAX_DIFF_BYTES) return { rows, truncated: true, note: null };
    truncated ||= hunk === null && line.length - 1 > MAX_LINE;
    rows.push(row);
  }
  return { rows, truncated, note: null };
}

/**
 * How one file of the session differs from the folder before its first message: its rows with three lines of context, a file the person deleted as removed
 * lines and one made as added ones. A probable secret, by the name asked or the name it resolves to, sends nothing until `secret` says the person asked, and
 * git does not run before that. Refused: `files.notTracked` with no starting state or no repository, the path rules of a read, and `files.diffFailed`.
 */
export async function sessionDiff(git: Git, folder: string, sessionId: string, start: StartState | null, path: string, secret = false): Promise<SessionDiff> {
  const target = await resolvedOrGone(folder, path);
  const segments = segmentsOf(path);
  const names = [segments.at(-1) ?? '', ...(target === null ? [] : [basename(target)])];
  if (secret === false && names.some((name) => SECRET.test(name))) return nothing('secret');
  const { root } = await resolveInside(folder, '');
  if (start === null || inRepository(root) === false) throw new ChatRefused('files.notTracked', 'Changes are not tracked in this folder');
  if (segments.length === 0) return nothing('no-changes'); // the folder itself
  try {
    const found = await diffSince(git, root, sessionId, start, segments.join('/'));
    return 'note' in found ? nothing(found.note) : rowsOf(found.text);
  } catch (error) {
    // git's own words can hold a URL: they are not logged
    log.error('the diff of a session file could not be read', error, { sessionId });
    throw new ChatRefused('files.diffFailed', 'The changes of that file could not be read');
  }
}
