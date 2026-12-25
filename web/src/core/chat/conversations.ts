import { conversationStore, type ConversationStore } from './conversation.ts';
import type { HostConnection } from '../host/host.ts';
import { messageBox, type Memory, type MessageBox } from './message-box.ts';

export type OpenConversation = { conversation: ConversationStore; box: MessageBox };

/** The conversations in use. One that leaves the screen is followed until what waits in its box is sent. */
export function conversations(host: HostConnection, memory: Memory) {
  const open = new Map<string, OpenConversation & { shown: boolean }>();

  const letGo = (sessionId: string) => {
    const one = open.get(sessionId);
    if (one === undefined || one.shown || (one.box.pending() && one.conversation.state().gone === false)) return;
    open.delete(sessionId);
    one.box.stop();
    one.conversation.stop();
    void one.box.saveDraft().catch(() => {}); // with no connection, what was typed since the last save is lost
  };

  return {
    /** The conversation of a session, followed from now until `hide`. */
    show: (sessionId: string): OpenConversation => {
      let one = open.get(sessionId);
      if (one === undefined) {
        const conversation = conversationStore(host, sessionId);
        one = { conversation, box: messageBox(host, conversation, sessionId, memory), shown: true };
        open.set(sessionId, one);
        one.box.subscribe(() => letGo(sessionId));
        conversation.start();
        one.box.start();
      }
      one.shown = true;
      return one;
    },
    hide: (sessionId: string) => {
      const one = open.get(sessionId);
      if (one !== undefined) one.shown = false;
      letGo(sessionId);
    },
    /** Saves what is written in every one, before the page goes. */
    saveDrafts: () => Promise.allSettled([...open.values()].map(({ box }) => box.saveDraft())),
  };
}
export type Conversations = ReturnType<typeof conversations>;
