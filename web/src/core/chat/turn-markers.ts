import type { FeedRow } from './feed/rows.ts';

/** What a turn was: what the person asked and how the answer begins. `rows` are the ids of all of it. */
export type TurnMarker = { id: string; title: string; preview: string; rows: string[] };
/** A shorter conversation needs no way to move around it. */
export const LEAST_TURNS = 6;

const oneLine = (text: string, most: number) => {
  const flat = text.replace(/\s*\n\s*/g, ' ').trim();
  return flat.length > most ? `${flat.slice(0, most)}…` : flat;
};
export function turnMarkers(rows: FeedRow[]): TurnMarker[] {
  const markers: TurnMarker[] = [];
  for (const row of rows) {
    if (row.row === 'user') markers.push({ id: row.id, title: oneLine(row.event.text, 90), preview: '', rows: [] });
    const last = markers.at(-1);
    last?.rows.push(row.id);
    if (last && row.row === 'agent' && last.preview === '') last.preview = oneLine(row.text, 220);
  }
  return markers;
}
