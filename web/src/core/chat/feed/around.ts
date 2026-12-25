import type { TranscriptEvent } from '../../../connection/protocol.ts';
import type { FeedRow, Of, Row } from './rows.ts';

// What a screen shows around a transcript, read from it.

/** The context the conversation takes, after the last turn that said it. */
export function contextUse(rows: FeedRow[]): { tokens: number; window?: number } | undefined {
  const windowBefore = (at: number) => rows.slice(0, at).findLast((row): row is Row<'turnEnd'> => row.row === 'turnEnd' && row.summary.window !== undefined)?.summary.window;
  for (const [at, row] of [...rows.entries()].reverse()) {
    if (row.row === 'cleared') return undefined;
    if (row.row === 'compacted' && row.event.error === undefined) return row.event.after === undefined ? undefined : { tokens: row.event.after, window: windowBefore(at) };
    if (row.row === 'turnEnd' && row.summary.context !== undefined) return { tokens: row.summary.context, window: row.summary.window };
  }
  return undefined;
}

export type EndedProcess = Of<'process'>;
/** The background commands that ended, the last one first. */
export function endedProcesses(events: TranscriptEvent[]): EndedProcess[] {
  const byTask = new Map(events.flatMap((event) => (event.kind === 'process' ? [[event.taskId, event] as const] : [])));
  return [...byTask.values()].sort((a, b) => b.id - a.id);
}

/** What the person sent, newest first, to walk with the arrow keys: no repeats in a row, nothing long and nothing with files. */
export const sentBefore = (events: TranscriptEvent[]): string[] =>
  events
    .flatMap((event) => (event.kind === 'user' && event.from === undefined && event.text.length <= 4000 && event.text.includes('Attached files:\n- /') === false ? [event.text] : []))
    .filter((text, at, all) => text !== all[at - 1])
    .slice(-50)
    .reverse();
