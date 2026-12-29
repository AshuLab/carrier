import type { MachineReplies } from '../../../../src/client/connection/protocol.ts';
import { dayKey } from './statistics.ts';

export type DictationEntry = MachineReplies['dictations']['entries'][number];

/** The ones that match, up to `limit`, by the day they began, the newest first; `matched` counts them all. */
export function dictationHistory(entries: DictationEntry[], { query = '', outcome, limit = 100 }: { query?: string; outcome?: DictationEntry['outcome']; limit?: number }) {
  const wanted = query.trim().toLowerCase();
  const matching = entries.filter((entry) => (outcome === undefined || entry.outcome === outcome) && `${entry.text}\n${entry.cleaned ?? ''}`.toLowerCase().includes(wanted));
  const days: { day: string; entries: DictationEntry[] }[] = [];
  for (const entry of matching.slice(0, limit)) {
    const day = dayKey(new Date(entry.started));
    if (days.at(-1)?.day === day) days.at(-1)!.entries.push(entry);
    else days.push({ day, entries: [entry] });
  }
  return { days, matched: matching.length };
}
