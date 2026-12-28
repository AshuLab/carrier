import type { Reference } from '../../../../src/client/connection/protocol.ts';
import { Refused } from '../../../../src/client/connection/service.ts';
import type { Memory } from '../base/memory.ts';
import { store } from '../../../../src/client/base/store.ts';
import type { HostConnection } from '../../../../src/client/host/host.ts';
import { attachments, messageWith, splitMessage, uploading } from '../../../../src/client/message/attachments.ts';
import { recall } from '../message/recall.ts';
import { invokedCommand, joined, quoted, referencesIn, sendAction, unquoted, type SendAction, type WhileWorking } from '../../../../src/client/message/composing.ts';
import { sentBefore } from './feed/around.ts';
import { boxDraft } from './box-draft.ts';
import type { MessageBoxState } from './box-state.ts';
import { activityOf } from '../../../../src/client/sessions/activity.ts';
import { unansweredMessage, type ConversationStore } from '../../../../src/client/chat/conversation.ts';
import { nextAgent } from './next-agent.ts';

/** A command waits alone: it cannot be joined to another message. */
export class CommandWaits extends Error {}

/** Where the next message of a session is written, queued, steered and sent from. */
export function messageBox(host: HostConnection, conversation: ConversationStore, sessionId: string, memory: Memory) {
  const { state, set, subscribe } = store<MessageBoxState>({ text: '', files: [], references: [], chosen: {} });
  const files = attachments(host, () => state().files, (next) => set({ files: next }));
  const parts = { host, conversation, sessionId, memory, state, set };
  const agent = nextAgent(parts);
  const walk = recall({
    content: () => ({ text: state().text, files: state().files }),
    put: set,
    sent: () => [state().queued, state().sending].filter((one) => one !== undefined).concat(sentBefore(conversation.state().events)),
    readOlder: async () => {
      const { events } = conversation.state();
      await conversation.loadOlder();
      return conversation.state().events[0]?.id !== events[0]?.id;
    },
  });
  const draft = boxDraft({ ...parts, state: () => ({ ...state(), ...walk.written() }) }); // a message that is only looked at is not what is written
  let unfollow: (() => void) | undefined;

  const session = () => conversation.state().session;
  /** The session of a provider run is only read, since who started it is who speaks to it, and so is an archived one until it is restored. */
  const takesMessages = () => (session()?.parentSessionId ?? null) === null && session()?.archived !== true;
  const asking = () => conversation.state().approvals.length > 0;
  const busy = () => state().sending !== undefined || ['working', 'waiting', 'preparing'].includes(activityOf(session()));
  const invoked = (message: string) => invokedCommand(message, agent.commands());

  /** The box with a message back in it, over what is written. */
  const withBack = (message: string): Partial<MessageBoxState> => {
    const back = splitMessage(message);
    const { text, files: attached, quote } = state();
    const words = quote === undefined ? unquoted(back.text) : { text: back.text, quote }; // one that is there already stays
    return { quote: words.quote, text: [words.text, text].filter(Boolean).join('\n\n'), files: [...back.files, ...attached] };
  };
  /**
   * Sends one message, taken from where `from` leaves it; what it is and that it goes change at once, so that it is never in neither.
   * What is refused waits again in `queued` when it was steered into a turn that cannot be, else goes back to the box.
   */
  const deliver = async (message: string, from: Partial<MessageBoxState>, steer = false): Promise<void> => {
    const references = referencesIn(message, state().references);
    draft.setWaking(message);
    set({ ...from, sending: message, problem: undefined, optionProblem: undefined });
    try {
      const command = steer ? undefined : invoked(message);
      if (steer === false) await agent.apply();
      const words = command?.args ?? message;
      draft.setWaking(undefined);
      await conversation.send(words, { steer, command: command?.command.id, references: command === undefined ? references : referencesIn(words, references) });
      draft.taken();
      const kept = [state().text, state().queued ?? ''].join('\n');
      set({ references: state().references.filter((one) => references.includes(one) === false || referencesIn(kept, [one]).length > 0) });
      await conversation.refresh();
      set({ sending: undefined });
      sendQueued();
    } catch (error) {
      draft.setWaking(undefined);
      if (steer && error instanceof Refused && error.code === 'session.notSteerable') {
        const { queued } = state();
        set({ sending: undefined, queued: queued === undefined ? message : joined(message, queued) });
      } else set({ sending: undefined, problem: error as Error, ...withBack(message) });
    }
  };
  const sendQueued = () => {
    const { queued } = state();
    if (queued === undefined || busy() || conversation.state().loaded === false || host.state().status !== 'connected') return;
    void deliver(queued, { queued: undefined });
  };
  const actionNow = (whileWorking: WhileWorking): SendAction => {
    const { text, files: attached, agent: other, sending } = state();
    return sendAction({
      written: text.trim() !== '' || attached.length > 0,
      busy: busy(),
      background: (session()?.background ?? []).some((task) => task.agentWork),
      approval: asking(),
      command: invoked(text) !== undefined,
      canSteer: other === undefined && sending === undefined && session()?.preparation === null,
    }, whileWorking);
  };
  const interrupt = async () => {
    await conversation.interrupt({ keepBackground: true });
    await conversation.refresh();
  };
  const editQueued = () => {
    const { queued } = state();
    if (queued !== undefined) set({ queued: undefined, ...withBack(queued) });
  };

  subscribe(walk.follow);
  subscribe(draft.saveSoon);
  const onConversation = () => {
    draft.hydrate();
    agent.follow();
    if (conversation.state().gone) {
      draft.forget();
      agent.forget();
    } else sendQueued();
  };

  return {
    state,
    subscribe,
    files,
    start: () => {
      unfollow ??= conversation.subscribe(onConversation);
      onConversation();
    },
    stop: () => {
      unfollow?.();
      unfollow = undefined;
    },
    saveDraft: draft.save,
    /** Whether leaving it now loses nothing: all of it is on the host, and nothing waits to be sent nor came back to be seen. */
    canLeave: () => state().queued === undefined && state().sending === undefined && state().problem === undefined && draft.isSaved(),
    takesMessages,

    setText: (text: string) => set({ text }),
    /** The messages sent before, in the box. The one that waits is not copied but taken back, or it would be sent twice. */
    walk: {
      ...walk,
      older: async () => {
        const { text, quote, files: attached, queued } = state();
        const isEmpty = text === '' && attached.length === 0 && quote === undefined;
        if (queued === undefined || isEmpty === false) return walk.older();
        editQueued();
        return true;
      },
    },
    replace: (content: Pick<MessageBoxState, 'text' | 'references'>) => set({ ...unquoted(content.text), references: content.references, files: [], problem: undefined }),
    setQuote: (quote: string | undefined) => set({ quote }),
    /** Keeps what the words `reference.token` of the text name. */
    pick: (reference: Reference) => set({ references: [...state().references.filter(({ token }) => token !== reference.token), reference] }),
    clearProblem: () => set({ problem: undefined, optionProblem: undefined }),

    commands: agent.commands,
    options: agent.options,
    chooseOption: agent.chooseOption,
    chooseAgent: agent.choose,

    /** What sending does now. */
    action: actionNow,
    /** Sends what is written, steers the turn with it or leaves it for its end, as `action` says. A file that did not arrive stops it, with nothing lost. */
    submit: async (whileWorking: WhileWorking) => {
      if (takesMessages() === false || (state().text.trim() === '' && state().files.length === 0)) return;
      set({ problem: undefined });
      await files.settle();
      const { text, quote, queued, files: attached } = state();
      const failed = attached.find((file) => file.problem !== undefined);
      if (failed !== undefined) return set({ problem: failed.problem });
      if ((text.trim() === '' && attached.length === 0) || attached.some(uploading)) return; // sent already, or one more file came
      const does = actionNow(whileWorking);
      const message = messageWith(invoked(text) === undefined ? quoted(quote, text.trim()) : text.trim(), attached);
      const blank = { text: '', files: [], quote: undefined };
      if (does !== 'queue' && does !== 'interrupt') return deliver(message, blank, does === 'steer');
      if (queued !== undefined && (invoked(queued) ?? invoked(message)) !== undefined) return set({ problem: new CommandWaits('a command cannot join the message that waits') });
      set({ ...blank, queued: queued === undefined ? message : joined(queued, message) });
      if (does === 'interrupt') await interrupt();
    },
    /** Puts the message that waits into the turn that is open; while the agent asks something it goes on waiting. */
    sendQueuedNow: async () => {
      const { queued, sending } = state();
      if (queued === undefined || sending !== undefined || asking()) return;
      await deliver(queued, { queued: undefined }, busy() && invoked(queued) === undefined);
    },
    /** Takes the message that waits back to the box, to change it. */
    editQueued,
    dropQueued: () => set({ queued: undefined }),
    /**
     * Esc: takes the message that waits back; with none, stops the turn and leaves what runs in the background.
     * A message the agent did nothing with comes back to an empty box.
     */
    escape: async () => {
      if (state().queued !== undefined) return editQueued();
      if (busy() === false || takesMessages() === false || asking()) return;
      const { events, streaming } = conversation.state();
      const settled = events.findLast((event) => event.kind === 'turn_end')?.id ?? 0;
      await interrupt();
      const { text, files: attached, quote, queued } = state();
      const empty = text === '' && attached.length === 0 && quote === undefined && queued === undefined;
      const message = streaming === '' && empty ? unansweredMessage(conversation.state().events, settled) : undefined;
      if (message !== undefined) set({ references: [...state().references, ...(message.references ?? [])], ...withBack(message.text) });
    },
  };
}
export type MessageBox = ReturnType<typeof messageBox>;
