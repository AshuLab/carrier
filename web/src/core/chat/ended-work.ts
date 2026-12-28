import type { TranscriptEvent } from '../../../../src/client/connection/protocol.ts';
import type { HostConnection } from '../../../../src/client/host/host.ts';
import { store } from '../../../../src/client/base/store.ts';
import type { ConversationStore } from '../../../../src/client/chat/conversation.ts';

type State = { /** The processes and subagents of the whole session, read once. */ events: TranscriptEvent[]; /** What Clear hid, by the call of a subagent and the task of a process. */ cleared: string[] };

/** What ended in a session before the stretch of its conversation that is held, and what was cleared from its lists, which the host keeps. A host from before it has neither: then only what is held counts, and what is cleared comes back with the page. */
export function endedWork(host: HostConnection, conversation: ConversationStore, sessionId: string) {
  const { state, set, subscribe } = store<State>({ events: [], cleared: [] });
  const revision = () => (conversation.state().loaded ? conversation.state().session?.clearedWork : undefined);
  let read: number | undefined;
  conversation.subscribe(() => {
    const now = revision();
    if (now === read) return;
    read = now;
    if (now === undefined) return;
    host.ask('endedWork', { sessionId }).then(
      ({ events, cleared }) => set({ events: events as TranscriptEvent[], cleared: [...new Set([...state().cleared, ...cleared])] }),
      () => void (read === now && (read = undefined)), // asked again with the next change of the conversation
    );
  });
  return {
    state,
    subscribe,
    clear: async (ids: string[]) => {
      set({ cleared: [...state().cleared, ...ids] });
      if (revision() !== undefined) await host.ask('clearWork', { sessionId, ids });
    },
  };
}
export type EndedWork = ReturnType<typeof endedWork>;

/** The events of a conversation with the work that ended before the first one held. */
export const withEnded = (ended: TranscriptEvent[], events: TranscriptEvent[]) => {
  const first = events[0]?.id ?? Infinity;
  const before = ended.filter(({ id }) => id < first);
  return before.length === 0 ? events : [...before, ...events];
};
