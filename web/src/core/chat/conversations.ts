import { conversationStore, type ConversationStore } from '../../../../src/client/chat/conversation.ts';
import { endedWork, type EndedWork } from './ended-work.ts';
import type { HostConnection } from '../../../../src/client/host/host.ts';
import { limitWatch } from '../usage/limits.ts';
import type { HostCopies } from '../../../../src/client/base/copies.ts';
import type { Memory } from '../base/memory.ts';
import { fileExplorer, type FileExplorer } from '../files/explorer.ts';
import { fileLinks, type FileLinks } from '../files/links.ts';
import { messageBox, type MessageBox } from './message-box.ts';

export type OpenConversation = { conversation: ConversationStore; box: MessageBox; ended: EndedWork; /** Its folder, which its panel starts and stops. */ files: FileExplorer; /** The files its agent names. */ links: FileLinks };

/** The conversations in use; `limitReached` is told when the turn of one ends for the account's quota. One that leaves the screen is followed until what waits in its box is sent and what is written is saved. */
export function conversations(host: HostConnection, memory: Memory, limitReached: () => void, copies?: HostCopies) {
  const open = new Map<string, OpenConversation & { shown: boolean; leaving: boolean }>();

  /** Lets go of one that is not on screen once all of it is on the host; what cannot be saved is tried again when something changes. */
  const letGo = async (sessionId: string) => {
    const one = open.get(sessionId);
    if (one === undefined || one.shown || one.leaving) return;
    one.leaving = true;
    await one.box.saveDraft().catch(() => {});
    one.leaving = false;
    if (one.shown || (one.box.canLeave() || one.conversation.state().gone) === false) return;
    open.delete(sessionId);
    one.box.stop();
    one.conversation.stop();
    one.files.stop();
  };

  return {
    /** The one of a session that is in use. */
    find: (sessionId: string): OpenConversation | undefined => open.get(sessionId),
    /** The conversation of a session, followed from now until `hide`. */
    show: (sessionId: string): OpenConversation => {
      let one = open.get(sessionId);
      if (one === undefined) {
        const conversation = conversationStore(host, sessionId, copies);
        const files = fileExplorer(host, sessionId, memory);
        const links = fileLinks(files.files);
        one = { conversation, box: messageBox(host, conversation, sessionId, memory), ended: endedWork(host, conversation, sessionId), files, links, shown: true, leaving: false };
        open.set(sessionId, one);
        for (const { subscribe } of [one.box, conversation]) subscribe(() => void letGo(sessionId));
        let endedAt: number | undefined;
        conversation.subscribe(() => {
          const ended = conversation.state().events.findLast(({ kind }) => kind === 'turn_end')?.id;
          if (ended !== endedAt) links.turnEnded();
          endedAt = ended;
        });
        let isPreparing = false;
        conversation.subscribe(() => {
          const was = isPreparing;
          isPreparing = (conversation.state().session?.preparation ?? null) !== null;
          if (was && isPreparing === false) files.refresh();
        });
        const isLimited = limitWatch();
        conversation.subscribe(() => void (isLimited(conversation.state()) && limitReached()));
        conversation.start();
        one.box.start();
      }
      one.shown = true;
      return one;
    },
    hide: (sessionId: string) => {
      const one = open.get(sessionId);
      if (one !== undefined) {
        one.shown = false;
        one.box.walk.cancel();
      }
      void letGo(sessionId);
    },
    /** Saves what is written in every one, before the page goes. */
    saveDrafts: () => Promise.allSettled([...open.values()].map(({ box }) => box.saveDraft())),
  };
}
export type Conversations = ReturnType<typeof conversations>;
