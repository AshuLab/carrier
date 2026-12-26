import type { Reference, SessionsReplies } from '../../connection/protocol.ts';
import type { HostConnection } from '../host/host.ts';
import type { Chosen } from '../message/agent-options.ts';
import type { AttachedFile } from '../message/attachments.ts';
import type { ConversationStore } from './conversation.ts';

export type MessageBoxState = {
  text: string;
  files: AttachedFile[];
  /** The sessions and agents picked with `@`; only the ones the text still names are sent. */
  references: Reference[];
  /** What the message answers to, sent over it. */
  quote?: string;
  /** The message that goes when the turn ends. */
  queued?: string;
  /** The message on its way, until the conversation has it. */
  sending?: string;
  /** The agent that gets the next message, when it is not the session's. */
  agent?: string;
  /** What the picked agent offers, or the session's own while it sleeps. */
  offered?: SessionsReplies['agentOptions'];
  /** The options chosen over it, set with the next message. */
  chosen: Chosen;
  problem?: Error;
  /** Why an option was not set; the message went all the same. */
  optionProblem?: Error;
};

/** What this client keeps between visits, by key: the browser's own storage. */
export type Memory = Pick<Storage, 'getItem' | 'setItem' | 'removeItem'>;

/** What the parts of a box share. */
export type Box = { host: HostConnection; conversation: ConversationStore; sessionId: string; memory: Memory; state: () => MessageBoxState; set: (next: Partial<MessageBoxState>) => void };
