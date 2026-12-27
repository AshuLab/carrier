import type { ExplorerState } from './explorer.ts';

export type DiffLine = NonNullable<ExplorerState['diff']>['rows'][number];
/** A line of the two columns: what was at the left and what is at the right, one of them missing when the other has no match. */
export type DiffPair = { left?: DiffLine; right?: DiffLine };

/** The lines of a change side by side: in each block, the ones that went with the ones that came, in order. */
export function diffPairs(rows: DiffLine[]): DiffPair[] {
  const pairs: DiffPair[] = [];
  let [gone, come]: [DiffLine[], DiffLine[]] = [[], []];
  const flush = () => {
    for (let at = 0; at < Math.max(gone.length, come.length); at += 1) pairs.push({ left: gone[at], right: come[at] });
    [gone, come] = [[], []];
  };
  for (const row of rows) {
    if (row.sign === '-') gone.push(row);
    else if (row.sign === '+') come.push(row);
    else {
      flush();
      pairs.push({ left: row, right: row });
    }
  }
  flush();
  return pairs;
}
