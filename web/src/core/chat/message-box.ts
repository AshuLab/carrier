import type { Reference, SessionsReplies } from '../../connection/protocol.ts';
import { Refused } from '../../connection/service.ts';
import { choose, chooseAll, shownOptions, type Chosen } from '../message/agent-options.ts';
import { attachments, messageWith, splitMessage, uploading, type AttachedFile } from '../message/attachments.ts';
import { invokedCommand, joined, quoted, referencesIn, sendAction, type SendAction, type WhileWorking } from '../message/composing.ts';
import { activityOf, type ConversationStore } from './conversation.ts';
import { draftReference, referenceOf } from '../message/drafts.ts';
import type { HostConnection } from '../host/host.ts';
import { store } from '../base/store.ts';

const SAVE_WAIT_MS = 500;

type Offered = SessionsReplies['agentOptions'];
/** A command waits alone: it cannot be joined to another message. */
export class CommandWaits extends Error {}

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
  offered?: Offered;
  /** The options chosen over it, set with the next message. */
  chosen: Chosen;
  problem?: Error;
  /** Why an option was not set; the message went all the same. */
  optionProblem?: Error;
};
const blank = { text: '', files: [], references: [], quote: undefined } satisfies Partial<MessageBoxState>;

/** What this client keeps between visits, by key: the browser's own storage. */
export type Memory = Pick<Storage, 'getItem' | 'setItem' | 'removeItem'>;

/** Where the next message of a session is written, queued and sent from. The host keeps what is not sent, for any client to go on with. */
export function messageBox(host: HostConnection, conversation: ConversationStore, sessionId: string, memory: Memory) {
  const { state, set, subscribe } = store<MessageBoxState>({ text: '', files: [], references: [], chosen: {} });
  const files = attachments(host, () => state().files, (next) => set({ files: next }));
  let unfollow: (() => void) | undefined;
  let hydrated = false;
  let saved = '';
  let saveTimer: ReturnType<typeof setTimeout> | undefined;
  let offerAsked: string | undefined;
  // the host does not say what a session that sleeps runs with, so it is the last that was seen
  const memoryKey = `carrier.options.${sessionId}`;
  let remembered = JSON.parse(memory.getItem(memoryKey) ?? '{}') as Chosen;

  const session = () => conversation.state().session;
  const busy = () => state().sending !== undefined || ['working', 'waiting', 'preparing'].includes(activityOf(session()));
  const commands = () => {
    const { offered } = state();
    return conversation.state().commands.length > 0 && state().agent === undefined ? conversation.state().commands : (offered?.commands ?? []);
  };
  const invoked = (message: string) => invokedCommand(message, commands());

  // What is not sent, kept on the host

  /** The queued message goes with the text: a page that closes loses neither. */
  const unsent = () => {
    const { text, quote, queued, files: attached, references } = state();
    const own = messageWith(quoted(quote, text), attached);
    const { text: words, files: ready } = splitMessage(queued === undefined ? own : own === '' ? queued : joined(queued, own));
    const sizes = new Map(attached.map(({ copy, size }) => [copy?.id, size]));
    const kept = ready.flatMap(({ name, copy }) => (copy === undefined ? [] : [{ id: copy.id, name, path: copy.path, size: sizes.get(copy.id) ?? 0 }]));
    return words.trim() === '' && kept.length === 0 ? null : { text: words, files: kept, references: references.map(draftReference) };
  };
  const saveSoon = () => {
    clearTimeout(saveTimer);
    saveTimer = setTimeout(() => void saveDraft().catch(() => {}), SAVE_WAIT_MS); // the text is still here, and the next change saves it again
  };
  const saveDraft = async () => {
    clearTimeout(saveTimer);
    const draft = unsent();
    const now = JSON.stringify(draft);
    if (hydrated === false || state().sending !== undefined || now === saved) return;
    const before = saved;
    saved = now;
    try {
      await host.ask('setDraft', { sessionId, draft: draft && { ...draft, updatedAt: Date.now() } });
    } catch (error) {
      if (saved === now) saved = before;
      throw error;
    }
  };
  const hydrate = () => {
    const draft = session()?.draft;
    if (hydrated || session() === undefined) return;
    hydrated = true;
    saved = 'null';
    if (!draft || state().text.trim() !== '' || state().files.length > 0) return saveSoon();
    const attached = (draft.files ?? []).map(({ id, name, size, path }) => ({ id, name, size, sent: size, copy: { id, path } }));
    set({ text: draft.text, files: attached, references: (draft.references ?? []).flatMap(referenceOf) });
    saved = JSON.stringify(unsent());
  };

  // What the agent offers while it does not run

  const readOffer = async (agent: string) => {
    if (offerAsked === agent) return;
    offerAsked = agent;
    try {
      const offered = await host.ask('agentOptions', { agent });
      if (offerAsked === agent) set({ offered, chosen: chooseAll(offered.options, state().chosen) });
    } catch (error) {
      if (offerAsked !== agent) return;
      offerAsked = undefined;
      set({ optionProblem: error as Error });
    }
  };

  // Sending

  const giveBack = (message: string) => {
    const back = splitMessage(message);
    const { text, files: attached } = state();
    set({ text: [back.text, text].filter(Boolean).join('\n\n'), files: [...back.files, ...attached] });
  };
  const wakeOrSwitch = async () => {
    const { agent, chosen } = state();
    const options = Object.entries(chosen).sort(([a], [b]) => Number(b === 'model') - Number(a === 'model')); // the levels depend on the model
    if (agent !== undefined) await conversation.switchAgent(agent);
    else if (options.length > 0) await conversation.resume();
    else return;
    set({ agent: undefined, chosen: {} });
    for (const [option, value] of options) {
      try {
        await conversation.setOption(option, value);
      } catch (error) {
        set({ optionProblem: error as Error });
      }
    }
  };
  /** Sends one message; true when the host took it. What is refused waits again in `queued` when it was steered into a turn that cannot be, else goes back to the box. */
  const deliver = async (message: string, steer = false): Promise<boolean> => {
    const references = referencesIn(message, state().references);
    set({ sending: message, problem: undefined, optionProblem: undefined });
    try {
      const command = steer ? undefined : invoked(message);
      if (steer === false) await wakeOrSwitch();
      const words = command?.args ?? message;
      await conversation.send(words, { steer, command: command?.command.id, references: command === undefined ? references : referencesIn(words, references) });
      saved = 'null'; // the host drops the draft with the message it takes
      const kept = [state().text, state().queued ?? ''].join('\n');
      set({ references: state().references.filter((one) => references.includes(one) === false || referencesIn(kept, [one]).length > 0) });
      await conversation.refresh();
      set({ sending: undefined });
      sendQueued();
      return true;
    } catch (error) {
      if (steer && error instanceof Refused && error.code === 'session.notSteerable') {
        const { queued } = state();
        set({ sending: undefined, queued: queued === undefined ? message : joined(message, queued) });
      } else {
        set({ sending: undefined, problem: error as Error });
        giveBack(message);
      }
      return false;
    }
  };
  const sendQueued = () => {
    const { queued } = state();
    if (queued === undefined || busy() || conversation.state().loaded === false || host.state().status !== 'connected') return;
    set({ queued: undefined });
    void deliver(queued);
  };
  const enqueue = (message: string) => {
    const { queued } = state();
    if (queued !== undefined && (invoked(queued) ?? invoked(message)) !== undefined) return false;
    set({ queued: queued === undefined ? message : joined(queued, message) });
    return true;
  };

  const actionNow = (whileWorking: WhileWorking): SendAction => {
    const { text, files: attached, agent, sending } = state();
    return sendAction({
      written: text.trim() !== '' || attached.length > 0,
      busy: busy(),
      background: (session()?.background ?? []).some((task) => task.agentWork),
      approval: conversation.state().approvals.length > 0,
      command: invoked(text) !== undefined,
      canSteer: agent === undefined && sending === undefined && session()?.preparation === null,
    }, whileWorking);
  };
  const interrupt = async () => {
    await conversation.interrupt({ keepBackground: true });
    await conversation.refresh();
  };
  /** The message of a turn that was stopped before its agent did anything. */
  const unanswered = (settled: number) => {
    const { events } = conversation.state();
    const at = events.findLastIndex((event) => event.kind === 'user');
    const message = events[at];
    if (message?.kind !== 'user' || message.id <= settled || message.from !== undefined) return undefined;
    const after = events.slice(at + 1);
    const stopped = after.some((event) => event.kind === 'turn_end' && event.outcome === 'interrupted');
    return stopped && after.some(({ kind }) => kind === 'assistant' || kind === 'tool_start' || kind === 'approval') === false ? message : undefined;
  };

  subscribe(saveSoon);
  let seen: unknown;
  const remember = () => {
    const { options } = conversation.state();
    if (options.length === 0 || options === seen) return;
    seen = options;
    remembered = Object.fromEntries(options.map(({ id, current }) => [id, current]));
    memory.setItem(memoryKey, JSON.stringify(remembered));
  };
  const onConversation = () => {
    hydrate();
    remember();
    const now = session();
    if (now !== undefined && now.live === false && now.archived === false && now.preparation === null && state().agent === undefined && host.state().status === 'connected') void readOffer(now.agent);
    if (conversation.state().gone) {
      clearTimeout(saveTimer);
      memory.removeItem(memoryKey);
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
    saveDraft,
    /** Whether something is still to be sent by itself. */
    pending: () => state().queued !== undefined || state().sending !== undefined,

    setText: (text: string) => set({ text }),
    setQuote: (quote: string | undefined) => set({ quote }),
    /** Keeps what the words `reference.token` of the text name. */
    pick: (reference: Reference) => set({ references: [...state().references.filter(({ token }) => token !== reference.token), reference] }),
    clearProblem: () => set({ problem: undefined, optionProblem: undefined }),

    commands,
    /** The options as the next message finds them. */
    options: () => {
      const { offered, chosen, agent } = state();
      const own = conversation.state().options;
      return own.length > 0 && agent === undefined ? own : shownOptions(offered?.options ?? [], agent === undefined ? { ...remembered, ...chosen } : chosen);
    },
    /** Sets an option of the agent that runs; one of an agent that does not goes with the next message. */
    chooseOption: async (option: string, value: string) => {
      const { agent, offered, chosen } = state();
      if (agent === undefined && conversation.state().options.length > 0) return conversation.setOption(option, value);
      const own = agent === undefined ? remembered : {};
      const all = choose(offered?.options ?? [], { ...own, ...chosen }, option, value);
      set({ chosen: Object.fromEntries(Object.entries(all).filter(([id, picked]) => own[id] !== picked)) });
    },
    /** Picks who gets the next message; the session's own agent undoes it. */
    chooseAgent: (agent: string) => {
      offerAsked = undefined;
      set({ agent: agent === session()?.agent ? undefined : agent, offered: undefined, chosen: {}, optionProblem: undefined });
      if (state().agent === undefined) onConversation();
      else void readOffer(agent);
    },

    /** What sending does now. */
    action: (whileWorking: WhileWorking = 'steer') => actionNow(whileWorking),
    /** Sends what is written, steers the turn with it or leaves it for its end, as `action` says. A file that did not arrive stops it, with nothing lost. */
    submit: async (whileWorking: WhileWorking = 'steer') => {
      if (state().text.trim() === '' && state().files.length === 0) return;
      set({ problem: undefined });
      await files.settle();
      const { text, quote, files: attached } = state();
      const failed = attached.find((file) => file.problem !== undefined);
      if (failed !== undefined) return set({ problem: failed.problem });
      if ((text.trim() === '' && attached.length === 0) || attached.some(uploading)) return; // sent already, or one more file came
      const does = actionNow(whileWorking);
      const message = messageWith(invoked(text) === undefined ? quoted(quote, text.trim()) : text.trim(), attached);
      if (does === 'queue' || does === 'interrupt') {
        if (enqueue(message) === false) return set({ problem: new CommandWaits('a command cannot join the message that waits') });
        set({ text: '', files: [], quote: undefined });
        if (does === 'interrupt') await interrupt();
        return;
      }
      set({ text: '', files: [], quote: undefined });
      await deliver(message, does === 'steer');
    },
    /** Puts the message that waits into the turn that is open. */
    sendQueuedNow: async () => {
      const { queued, sending } = state();
      if (queued === undefined || sending !== undefined) return;
      set({ queued: undefined });
      await deliver(queued, busy() && invoked(queued) === undefined);
    },
    /** Takes the message that waits back to the box, to change it. */
    editQueued: () => {
      const { queued } = state();
      set({ queued: undefined });
      if (queued !== undefined) giveBack(queued);
    },
    dropQueued: () => set({ queued: undefined }),
    /** Stops the turn and leaves what runs in the background; a message the agent did nothing with comes back to an empty box. */
    escape: async () => {
      const { events, streaming } = conversation.state();
      const settled = events.findLast((event) => event.kind === 'turn_end')?.id ?? 0;
      await interrupt();
      const { text, files: attached, quote, queued } = state();
      const message = streaming === '' && text === '' && attached.length === 0 && quote === undefined && queued === undefined ? unanswered(settled) : undefined;
      if (message === undefined) return;
      set({ references: [...state().references, ...(message.references ?? [])] });
      giveBack(message.text);
    },
  };
}
export type MessageBox = ReturnType<typeof messageBox>;
