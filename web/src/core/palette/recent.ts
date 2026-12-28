import { remember } from '../base/memory.ts';
import type { PaletteEntry } from './entries.ts';

const KEY = 'carrier.palette.recent';
const MOST = 20;
const SHOWN = 5;
type Memory = Pick<Storage, 'getItem' | 'setItem'>;

const kept = (memory: Memory) => (memory.getItem(KEY) ?? '').split('\n').filter(Boolean);
/** Keeps that an entry was picked. */
export const picked = (memory: Memory, id: string) => remember(memory, KEY, [id, ...kept(memory).filter((other) => other !== id)].slice(0, MOST).join('\n'));

const suggested = ['create.newSession', 'command.stopAgent', 'command.focusBox', 'command.copyAnswer'];
/** What an empty box lists: what was picked last and still is there, and what one usually wants. */
export function emptyBox(entries: PaletteEntry[], memory: Memory): { recent: PaletteEntry[]; suggested: PaletteEntry[] } {
  const byId = new Map(entries.map((entry) => [entry.id, entry]));
  const recent = kept(memory).flatMap((id) => byId.get(id) ?? []).slice(0, SHOWN);
  return { recent, suggested: suggested.flatMap((id) => byId.get(id) ?? []).filter((entry) => recent.includes(entry) === false) };
}
