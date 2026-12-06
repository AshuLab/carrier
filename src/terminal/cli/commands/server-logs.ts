import { closeSync, existsSync, openSync, readSync, statSync } from 'node:fs';
import { setTimeout as sleep } from 'node:timers/promises';
import { serverLogPathOf } from '../../../config/places.ts';
import { CliError } from '../cli-error.ts';
import type { Flags } from '../args.ts';

const DEFAULT_LINES = 50;
const FOLLOW_MS = 500;

/** The last `count` lines of `text`. */
export function tailLines(text: string, count: number): string[] {
  const lines = text.split('\n');
  if (lines.at(-1) === '') lines.pop();
  return count === 0 ? [] : lines.slice(-count);
}

/** A line of the server's log, `[level] {"message":…,"timestamp":…}`, as `2026-12-05 15:04:05 info  message`; any other line as it is. */
export function formatLogLine(line: string): string {
  const match = /^\[(\w+)\] (\{.*\})$/.exec(line);
  if (match === null) return line;
  try {
    const entry = JSON.parse(match[2]!) as { message?: unknown; timestamp?: unknown };
    if (typeof entry.message !== 'string') return line;
    const when = typeof entry.timestamp === 'string' && Number.isNaN(Date.parse(entry.timestamp)) === false ? new Date(entry.timestamp).toLocaleString() : '';
    return `${when} ${match[1]!.padEnd(5)} ${entry.message}`.trim();
  } catch {
    return line;
  }
}

function readFrom(path: string, from: number): { text: string; end: number } {
  const size = statSync(path).size;
  if (size <= from) return { text: '', end: size };
  const fd = openSync(path, 'r');
  try {
    const buffer = Buffer.alloc(size - from);
    readSync(fd, buffer, 0, buffer.length, from);
    return { text: buffer.toString('utf8'), end: size };
  } finally {
    closeSync(fd);
  }
}

/** `carrier server logs [--lines N] [--follow]`: the end of the server's own log (`<folder>/server/logs/server.log`), and with `--follow` what is written after, until Ctrl-C. */
export async function serverLogs(folder: string, flags: Flags): Promise<number> {
  const count = flags.lines === undefined ? DEFAULT_LINES : Number(flags.lines);
  if (Number.isInteger(count) === false || count < 0) throw new CliError(2, `--lines takes a number of lines (0 or more), not "${flags.lines}"`);
  const path = serverLogPathOf(folder);
  if (existsSync(path) === false) throw new CliError(1, `There is no server log yet: ${path}`, 'It is written once `carrier server` has run in this Carrier folder.');
  const { text, end } = readFrom(path, 0);
  for (const line of tailLines(text, count)) process.stdout.write(`${formatLogLine(line)}\n`);
  if (flags.follow !== true) return 0;
  let offset = end;
  let pending = '';
  for (;;) {
    await sleep(FOLLOW_MS);
    if (existsSync(path) === false) continue;
    if (statSync(path).size < offset) offset = 0; // the log was rotated or cleared
    const next = readFrom(path, offset);
    offset = next.end;
    pending += next.text;
    const complete = pending.split('\n');
    pending = complete.pop() ?? '';
    for (const line of complete) process.stdout.write(`${formatLogLine(line)}\n`);
  }
}
