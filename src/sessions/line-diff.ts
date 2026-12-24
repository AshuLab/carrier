const CONTEXT = 3;
/** Above this many comparisons the changed part is said as all removed, then all added. */
const MAX_CELLS = 1_000_000;

const linesOf = (text: string) => (text === '' ? [] : text.replace(/\n$/, '').split('\n'));

/** Two texts as the lines of a unified diff, hunk headers included and no file header; a text that was not there before is all added, with no header. */
export function lineDiff(before: string | undefined, after: string): string[] {
  const a = linesOf(before ?? '');
  const b = linesOf(after);
  if (before === undefined) return b.map((line) => `+${line}`);
  let start = 0;
  while (start < a.length && start < b.length && a[start] === b[start]) start++;
  let tail = 0;
  while (tail < a.length - start && tail < b.length - start && a[a.length - 1 - tail] === b[b.length - 1 - tail]) tail++;
  const rows = a.length - start - tail;
  const cols = b.length - start - tail;
  const ops: string[] = a.slice(0, start).map((line) => ` ${line}`);
  if (rows * cols > MAX_CELLS) {
    ops.push(...a.slice(start, start + rows).map((line) => `-${line}`), ...b.slice(start, start + cols).map((line) => `+${line}`));
  } else {
    // the longest common subsequence of what is left from each pair of lines on
    const width = cols + 1;
    const common = new Uint32Array((rows + 1) * width);
    for (let i = rows - 1; i >= 0; i--)
      for (let j = cols - 1; j >= 0; j--)
        common[i * width + j] = a[start + i] === b[start + j] ? common[(i + 1) * width + j + 1]! + 1 : Math.max(common[(i + 1) * width + j]!, common[i * width + j + 1]!);
    for (let i = 0, j = 0; i < rows || j < cols; ) {
      if (i < rows && j < cols && a[start + i] === b[start + j]) {
        ops.push(` ${a[start + i]}`);
        i++;
        j++;
      } else if (j >= cols || (i < rows && common[(i + 1) * width + j]! >= common[i * width + j + 1]!)) ops.push(`-${a[start + i++]}`);
      else ops.push(`+${b[start + j++]}`);
    }
  }
  ops.push(...a.slice(a.length - tail).map((line) => ` ${line}`));

  const changed = ops.flatMap((op, at) => (op.startsWith(' ') ? [] : [at]));
  const out: string[] = [];
  let oldLine = 1;
  let newLine = 1;
  let at = 0;
  for (let k = 0; k < changed.length; k++) {
    const from = Math.max(at, changed[k]! - CONTEXT);
    while (k + 1 < changed.length && changed[k + 1]! - changed[k]! <= CONTEXT * 2) k++;
    const hunk = ops.slice(from, changed[k]! + CONTEXT + 1);
    // everything between two hunks is context, a line on both sides
    oldLine += from - at;
    newLine += from - at;
    const olds = hunk.filter((op) => !op.startsWith('+')).length;
    const news = hunk.filter((op) => !op.startsWith('-')).length;
    out.push(`@@ -${olds === 0 ? oldLine - 1 : oldLine},${olds} +${news === 0 ? newLine - 1 : newLine},${news} @@`, ...hunk);
    oldLine += olds;
    newLine += news;
    at = from + hunk.length;
  }
  return out;
}
