import type { EpicDetail } from './pipeline.ts';
import type { EpicRow } from './rows.ts';

type Slice = EpicDetail['slices'][number];
export type SliceState = 'merged' | 'inProgress' | 'pending';
export type SliceRow = { slice: Slice; state: SliceState; /** What it waits for, with the title of the ones that are known. */ after: { number: number; title?: string }[] };
export type Slices = {
  rows: SliceRow[];
  counts: Record<SliceState, number>;
  /** Why there are figures and no rows: Fleet has not said them yet, or has not read them from GitHub. */
  missing?: 'notAnswered' | 'notRead';
};

/** The slices of an epic by number, with no skipped one. */
export function epicSlices(row: EpicRow, detail: EpicDetail | undefined): Slices {
  const titles = new Map(detail?.slices.map(({ number, title }) => [number, title]));
  const stateOf = ({ state }: Slice): SliceState => (state === 'closed' ? 'merged' : state === 'in_progress' && row.state !== 'waiting' ? 'inProgress' : 'pending');
  const rows = (detail?.slices ?? [])
    .filter(({ state }) => state !== 'skipped')
    .sort((one, other) => one.number - other.number)
    .map((slice): SliceRow => {
      const state = stateOf(slice);
      return { slice, state, after: state === 'pending' ? slice.blockedBy.map((number) => ({ number, title: titles.get(number) })) : [] };
    });
  const count = (state: SliceState) => rows.filter((slice) => slice.state === state).length;
  const known = row.state === 'needsYou' || row.state === 'running' ? row.epic.slices : null;
  if (rows.length === 0 && known !== null && known.total > 0) {
    return { rows, counts: { merged: known.done, inProgress: 0, pending: Math.max(0, known.total - known.done) }, missing: detail === undefined ? 'notAnswered' : 'notRead' };
  }
  return { rows, counts: { merged: count('merged'), inProgress: count('inProgress'), pending: count('pending') } };
}
