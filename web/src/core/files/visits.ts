/** A file or a folder that was shown, and the line it was opened at. */
export type FilePlace = { path: string; folder: boolean; line?: number };
export type Visits = { places: FilePlace[]; at: number };
const MOST = 50;

export const noVisits: Visits = { places: [], at: -1 };
/** Going somewhere drops what was ahead; the same place again is not another visit. */
export function visit({ places, at }: Visits, place: FilePlace): Visits {
  const now = places[at];
  if (now !== undefined && now.path === place.path && now.folder === place.folder && (place.line === undefined || place.line === now.line)) return { places, at };
  const next = [...places.slice(0, at + 1), place].slice(-MOST);
  return { places: next, at: next.length - 1 };
}
/** One back or one ahead; the same when there is none. */
export const step = ({ places, at }: Visits, by: 1 | -1): Visits => ({ places, at: places[at + by] === undefined ? at : at + by });
