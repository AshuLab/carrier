import { remember, type Memory } from '../base/memory.ts';
import type { Snapshot } from './epics/rows.ts';

/** What is drawn of Fleet, and whether it is what it said before it stopped. */
export type Shown = { snapshot: Snapshot; isOff: boolean };
const KEY = 'carrier.fleetSnapshot';
const WRITE_MS = 60_000;

/** Only what is read back while it does not run: no agent's words, which may hold a secret, and nothing that moves at every read. */
const storable = ({ epics, ...snapshot }: Snapshot) => ({
  ...snapshot, sessions: [], watched: [], problem: null, nextCheckAt: null, stopping: undefined,
  epics: epics.map((epic) => ({ ...epic, lastError: null, blockerTitles: [], positions: undefined, needsHumanOptions: undefined, lastActivityAt: epic.status === 'running' ? null : epic.lastActivityAt })),
});

function readKept(memory: Memory): Snapshot | undefined {
  try {
    const read = JSON.parse(memory.getItem(KEY) ?? 'null') as Snapshot | null;
    return Array.isArray(read?.epics) && Array.isArray(read.queue) && Array.isArray(read.done) && Array.isArray(read.finished) ? read : undefined;
  } catch {
    return undefined;
  }
}

/** The last thing Fleet said, kept so that its epics are there while it does not run, also after the page is loaded again. */
export function keptSnapshot(memory: Memory) {
  let last = readKept(memory);
  let written: { at: number; words: string } | undefined;
  return {
    hear: (snapshot: Snapshot) => {
      last = snapshot;
      const copy = storable(snapshot);
      const words = JSON.stringify({ ...copy, now: 0 });
      if (written !== undefined && copy.now - written.at < WRITE_MS && written.words === words) return; // the clock alone is written once a minute
      written = { at: copy.now, words };
      remember(memory, KEY, JSON.stringify(copy));
    },
    off: (): Shown | undefined => last && { snapshot: { ...last, now: Date.now(), problem: null, nextCheckAt: null, sessions: [], stopping: undefined }, isOff: true },
  };
}
