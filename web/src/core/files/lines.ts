// The lines the person picks in a file, and the words found in it. Lines are counted from 1.

export type Lines = { /** Where the pick began. */ anchor: number; head: number };
const firstOf = ({ anchor, head }: Lines) => Math.min(anchor, head);
const lastOf = ({ anchor, head }: Lines) => Math.max(anchor, head);
const within = (line: number, count: number) => Math.min(Math.max(line, 1), count);

/** A click on a line picks it, or drops it when it is the only one picked; `extending` reaches from where the pick began. */
export function clicked(line: number, extending: boolean, current: Lines | undefined): Lines | undefined {
  if (extending && current !== undefined) return { ...current, head: line };
  return current?.anchor === line && current.head === line ? undefined : { anchor: line, head: line };
}
export function moved(by: 1 | -1, extending: boolean, current: Lines | undefined, count: number): Lines | undefined {
  if (count === 0) return undefined;
  const head = current === undefined ? 1 : within(current.head + by, count);
  return { anchor: extending && current !== undefined ? current.anchor : head, head };
}
/** What is left of a pick when the file has other lines now. */
export const fitted = (lines: Lines | undefined, count: number): Lines | undefined => (lines === undefined || firstOf(lines) > count ? undefined : { anchor: within(lines.anchor, count), head: within(lines.head, count) });

/** How a message names it: `src/a.ts:3-8`. */
export function lineReference(path: string, lines?: Lines): string {
  if (lines === undefined) return path;
  return firstOf(lines) === lastOf(lines) ? `${path}:${firstOf(lines)}` : `${path}:${firstOf(lines)}-${lastOf(lines)}`;
}
export const linesText = (text: string, lines: Lines) => text.split('\n').slice(firstOf(lines) - 1, lastOf(lines)).join('\n');

export type Match = { line: number; start: number; length: number };
export const MOST_MATCHES = 10_000;
/** Where the words are, whatever their case. */
export function matchesIn(text: string, words: string): Match[] {
  if (words === '') return [];
  const wanted = new RegExp(RegExp.escape(words), 'gi');
  const found: Match[] = [];
  for (const [at, line] of text.split('\n').entries()) {
    for (const match of line.matchAll(wanted)) {
      found.push({ line: at + 1, start: match.index, length: match[0].length });
      if (found.length === MOST_MATCHES) return found;
    }
  }
  return found;
}
