import type { EngineReplies, TranscriptEvent } from '../../../../src/client/connection/protocol.ts';

// When a quota ran out, which is when the numbers on screen are old.

/** Tells, at each reading of a conversation, whether a turn just ended for it. What was there at first is not news. */
export function limitWatch() {
  let last: number | undefined;
  return ({ loaded, events }: { loaded: boolean; events: TranscriptEvent[] }): boolean => {
    if (loaded === false) return false;
    const before = last;
    last = events.at(-1)?.id ?? 0;
    return before !== undefined && events.some((event) => event.id > before && event.kind === 'error' && event.reason === 'usage_limit');
  };
}

/** The same of Fleet's epics. */
export function epicLimitWatch() {
  let stopped: Set<string> | undefined;
  return (snapshot: EngineReplies['snapshot']): boolean => {
    const before = stopped;
    stopped = new Set(snapshot.epics.flatMap(({ repo, issue, status, needsHumanKind }) => (status === 'needs_human' && needsHumanKind === 'usage_limit' ? [`${repo}#${issue}`] : [])));
    return before !== undefined && [...stopped].some((epic) => before.has(epic) === false);
  };
}
