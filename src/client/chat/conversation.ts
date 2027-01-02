import type { EventsReply, Reference, TranscriptEvent } from '../connection/protocol.ts';
import { Refused } from '../connection/service.ts';
import type { HostConnection } from '../host/host.ts';
import type { HostCopies } from '../base/copies.ts';
import { oneAtATime, store } from '../base/store.ts';

/** How many events one read asks for; the service can answer fewer when they are heavy. */
const PAGE = 200;
/** The events at the end of a conversation that are kept for the next time, and how long after the last change. */
const KEPT = 400;
const KEEP_AFTER_MS = 2000;

type Facts = NonNullable<EventsReply['session']>;
type Copy = { dbId: string; events: TranscriptEvent[]; hasOlder: boolean; session?: Facts };

export type ConversationState = {
  /** Whether the host has answered once: before that it is loading, not empty. */
  loaded: boolean;
  /** The session is not there any more: it is not read again, and what was read stays. */
  gone: boolean;
  /** One unbroken stretch of the transcript that ends at the newest event, oldest first. */
  events: TranscriptEvent[];
  hasOlder: boolean;
  readingOlder: boolean;
  /** The message being written; empty when none is. When it ends it becomes an event. */
  streaming: string;
  /** What the host says of the session: its title, its state, whether its agent runs. */
  session?: Facts;
  progress: EventsReply['progress'];
  /** The approvals and questions that wait for the person. */
  approvals: EventsReply['approvals'];
  options: NonNullable<EventsReply['options']>;
  commands: NonNullable<EventsReply['commands']>;
  /** Why the last read was refused. */
  refused?: Refused;
};
const empty = { loaded: false, events: [], hasOlder: false, readingOlder: false, streaming: '' } satisfies Partial<ConversationState>;

/** The message after the event `settled` whose turn was stopped before its agent did anything. */
export function unansweredMessage(events: TranscriptEvent[], settled: number) {
  const at = events.findLastIndex((event) => event.kind === 'user');
  const message = events[at];
  if (message?.kind !== 'user' || message.id <= settled || message.from !== undefined) return undefined;
  const after = events.slice(at + 1);
  const stopped = after.some((event) => event.kind === 'turn_end' && event.outcome === 'interrupted');
  return stopped && after.some(({ kind }) => kind === 'assistant' || kind === 'tool_start' || kind === 'approval') === false ? message : undefined;
}

/** What the agent said last, for the person to copy; not what a subagent of its did. */
export function lastAnswer(events: TranscriptEvent[]): string | undefined {
  const answer = events.findLast((event) => event.kind === 'assistant' && event.parentCallId === undefined);
  return answer?.kind === 'assistant' ? answer.text : undefined;
}

/** The subagents that began and did not end, by the id that stops each. */
export function runningTasks(events: TranscriptEvent[]): string[] {
  const running = new Set<string>();
  for (const event of events) {
    if (event.kind !== 'task') continue;
    if (event.state === 'started') running.add(event.taskId);
    else if (event.state !== 'progress') running.delete(event.taskId);
  }
  return [...running];
}

/**
 * One session's conversation. The host announces a change and this reads what it lacks: the events after the last one it holds, and the letters added to the message being written.
 * It opens at the end of the transcript, or with the copy kept from the last time; `loadOlder` reads backwards.
 */
export function conversationStore(host: HostConnection, sessionId: string, copies?: HostCopies) {
  const { state, set, subscribe } = store<ConversationState>({ ...empty, gone: false, progress: null, approvals: [], options: [], commands: [] });
  let unfollow: (() => void) | undefined;
  // what the next read says it holds already, so the host leaves it out
  let held: { dbId?: string; lists?: string; summary?: string; streamId: number } = { streamId: 0 };
  /** Changes when what was held is dropped: a read of older events that began before is then of no use. */
  let epoch = 0;

  const forget = () => {
    epoch++;
    held = { streamId: 0 };
    set(empty);
  };
  let keeping: ReturnType<typeof setTimeout> | undefined;
  const keep = () => {
    if (keeping === undefined) return;
    clearTimeout(keeping);
    keeping = undefined;
    const { loaded, events, hasOlder, session } = state();
    if (loaded && held.dbId !== undefined) copies?.write(sessionId, { dbId: held.dbId, events: events.slice(-KEPT), hasOlder: hasOlder || events.length > KEPT, session } satisfies Copy);
  };
  const keepSoon = () => void (copies && (keeping ??= setTimeout(keep, KEEP_AFTER_MS)));
  const stop = () => {
    keep();
    unfollow?.();
    unfollow = undefined;
  };
  /** Shows what was kept while the host is asked for what came after it. */
  const putBack = (copy: Copy | undefined) => {
    if (copy === undefined || state().loaded) return;
    held.dbId = copy.dbId;
    set({ loaded: true, events: copy.events, hasOlder: copy.hasOlder, session: copy.session });
  };

  /** One request and what it changes; true when there may be more events after it. */
  const readPage = async (): Promise<boolean> => {
    const { events, streaming, loaded } = state();
    const after = events.at(-1)?.id ?? 0;
    const reply = await host.ask('events', {
      sessionId, limit: PAGE, reasoning: true, lists: held.lists, summary: held.summary, streamed: { id: held.streamId, length: streaming.length },
      ...(loaded ? { after } : { before: 'end' as const }),
    });
    // another database, or one restored from a copy that has less than what is held: none of it can be trusted to follow
    if (loaded && (reply.dbId !== held.dbId || reply.cursor < after)) {
      forget();
      return true;
    }
    held = { dbId: reply.dbId, lists: reply.listsRev, summary: reply.summaryRev, streamId: reply.streaming.id };
    set({
      loaded: true,
      refused: undefined,
      streaming: streaming.slice(0, reply.streaming.from) + reply.streaming.text,
      progress: reply.progress,
      approvals: reply.approvals,
      ...(reply.events.length > 0 && { events: [...events, ...reply.events] }),
      ...(loaded === false && { hasOlder: reply.more }),
      ...(reply.session !== undefined && { session: reply.session }),
      ...(reply.options !== undefined && { options: reply.options }),
      ...(reply.commands !== undefined && { commands: reply.commands }),
    });
    if (reply.events.length > 0 || loaded === false) keepSoon();
    return loaded && reply.events.length > 0; // a page can be cut before `limit`, so only an empty one says that there is no more
  };

  const failed = (error: unknown) => {
    if (error instanceof Refused === false) return; // without a connection the host says it, and reads again when it is back
    if (error.code === 'session.unknown') {
      stop();
      set({ gone: true });
    } else set({ refused: error });
  };

  const read = oneAtATime(async () => {
    try {
      while (unfollow !== undefined && (await readPage()));
    } catch (error) {
      failed(error);
    }
  });

  let last: Promise<unknown> | undefined;
  /** Each of these goes after the one before it was answered: they have connections of their own, where a message could pass the model chosen for it. */
  const inTurn = <Reply>(act: () => Promise<Reply>): Promise<Reply> => {
    const mine = last === undefined ? act() : last.then(act);
    const over: Promise<unknown> = mine.catch(() => {}).then(() => void (last === over && (last = undefined)));
    last = over;
    return mine;
  };
  /** With no turn open, a stop waits for the message on its way: before it there is nothing to stop. */
  const interrupt = async (fields: { keepBackground?: true } = {}) => {
    if (last !== undefined && state().session?.turn !== true) await last;
    return host.ask('interrupt', { sessionId, ...fields });
  };

  let older: Promise<void> | undefined;
  const readOlder = async () => {
    const { hasOlder, events } = state();
    const first = events[0];
    if (hasOlder === false || first === undefined) return;
    const began = epoch;
    set({ readingOlder: true });
    try {
      const reply = await host.ask('events', { sessionId, before: first.id, limit: PAGE, reasoning: true, lists: held.lists, summary: held.summary });
      if (began !== epoch) return;
      // another database: these do not go before what is held, and the next read finds out
      if (reply.dbId === held.dbId) set({ events: [...reply.events, ...state().events], hasOlder: reply.more });
      else read();
    } catch (error) {
      if (began === epoch) failed(error);
    } finally {
      if (began === epoch) set({ readingOlder: false });
    }
  };
  /** Reads the events before the oldest one held; one read at a time. */
  const loadOlder = () => (older ??= readOlder().finally(() => void (older = undefined)));

  return {
    state,
    subscribe,
    start: () => {
      if (unfollow !== undefined || state().gone) return;
      const waiting = () => {}; // `read` runs inside `follow` and asks whether this is followed
      unfollow = waiting;
      const follow = () => void (unfollow === waiting && (unfollow = host.follow(`session:${sessionId}`, read)));
      if (copies === undefined || state().loaded) follow();
      else void copies.read<Copy>(sessionId).then(putBack).then(follow);
    },
    stop,
    /** Reads what changed; it ends when a read that began after this call does. */
    refresh: read,

    loadOlder,
    /** Reads back until an event before `id` is held. */
    loadBefore: async (id: number) => {
      for (let first = state().events[0]?.id; first !== undefined && first >= id && state().hasOlder; first = state().events[0]?.id) {
        await loadOlder();
        if (state().events[0]?.id === first) return;
      }
    },

    // What the person does. Each one rejects with `Refused` when the host says no and `Disconnected` when it did not answer; what it changes comes back as a read.
    /** Sends a message, waking the agent when it sleeps. `steer` puts it into the turn that is open instead of being refused for it; with `command`, the text is what follows its name. */
    send: (text: string, { steer, command, references = [], unheard }: { steer?: boolean; command?: string; references?: Reference[]; /** In a voice call, the sentence the person talked over. */ unheard?: string } = {}) =>
      inTurn(async () => {
        const message = { sessionId, text, ...(command !== undefined && { command }), ...(references.length > 0 && { references }), ...(steer && { steer }), ...(unheard !== undefined && { unheard }) };
        try {
          await host.ask('send', message);
        } catch (error) {
          if (error instanceof Refused === false || error.code !== 'session.closed') throw error;
          await host.ask('resume', { sessionId });
          await host.ask('send', message);
        }
      }),
    resume: () => inTurn(() => host.ask('resume', { sessionId })),
    /** Gives the session to another agent, which gets what was said until now. */
    switchAgent: (agent: string) => inTurn(() => host.ask('switchAgent', { sessionId, agent })),
    /** A new session with the conversation up to the end of a turn, one whose event says `forkable`. */
    fork: (eventId: number) => host.ask('fork', { sessionId, eventId }),
    /** Answers an approval with one of its choices; `answers` goes with the ones that are questions. */
    answer: (approvalId: string, choiceId: string, answers?: Record<string, string>) => host.ask('answer', { sessionId, approvalId, choiceId, ...(answers && { answers }) }),
    /** Stops the turn; with `keepBackground`, never what runs in the background. */
    interrupt: ({ keepBackground }: { keepBackground?: boolean } = {}) => interrupt(keepBackground ? { keepBackground } : {}),
    /** Goes on with a preparation that failed, from the step that did not finish. */
    retryPreparation: () => host.ask('retryPreparation', { sessionId }),
    /** Stops the preparation. The session is deleted and its plan comes back, to put in the draft; no plan means that the session stays. */
    cancelPreparation: async () => (await host.ask('cancelPreparation', { sessionId })).plan,
    stopTask: (taskId: string) => host.ask('stopTask', { sessionId, taskId }),
    /** Stops the turn and every subagent. */
    stopAll: async () => {
      await interrupt();
      await Promise.allSettled(runningTasks(state().events).map((taskId) => host.ask('stopTask', { sessionId, taskId }))); // one that ended meanwhile is refused
    },
    setOption: (option: string, value: string) =>
      inTurn(async () => {
        const { options } = await host.ask('setOption', { sessionId, option, value });
        set({ options });
      }),
  };
}
export type ConversationStore = ReturnType<typeof conversationStore>;
