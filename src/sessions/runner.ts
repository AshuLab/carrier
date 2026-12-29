import type { Reference } from './references.ts';
import type { Account } from '../config/providers.ts';
import type { TextParams } from '../orchestration/text-params.ts';

// The chat runner: the port through which the host drives one provider (docs/specs/sessions-host.md, Decisions). It speaks
// Carrier's own chat events whatever the provider speaks, and it is not the engine's `AgentRunner`: nothing in it is
// epic-shaped, there is no result file and the process is not done after one answer.

/**
 * A value of an option: `detail` says what it is in a line, `version` which exact thing it stands for (a model's alias is not its number).
 * A model also says its reasoning levels (`efforts`, and `defaultEffort` when the provider names one), so a client that has not opened the session can draw them.
 * `local`: a model of a server on this machine (LM Studio, Ollama), which `detail` names.
 */
export type ChatOptionValue = { id: string; label: string; detail?: string; version?: string; efforts?: string[]; defaultEffort?: string; local?: true };
export type ChatOption = { id: string; label: string; values: ChatOptionValue[]; current: string };
/**
 * Something the person can invoke from the message box, whatever the provider calls it (Claude's slash commands and skills, Codex's
 * skills). The host and the clients speak of this and never of a provider's own way: each adapter lists its own as `ChatCommand`s and
 * turns an invocation into what its provider takes.
 */
export type ChatCommand = {
  /** The provider's own identity for it, opaque to a client: what `send` names it by. */
  id: string;
  /** What the person types after the slash. */
  name: string;
  description: string;
  /** What it takes after its name, when the provider says (`<file>`). */
  argumentHint?: string;
  /** A skill is the person's or a plugin's; a command is the provider's own (`/compact`). */
  kind: 'skill' | 'command';
};
/** `lasts`: it allows more than the call it answers. */
export type ChatChoice = { id: string; label: string; allow: boolean; lasts?: true };
/** A question the agent asks the person with options to pick from; the person may also write an answer of their own. */
export type ChatQuestion = { question: string; header: string; options: { label: string; description: string; preview?: string }[]; multiSelect: boolean };
/** As the provider reports it. */
export type ChatUsage = Record<string, number>;

/** One thing the agent started and is waiting on after its turn ended. `agentWork`: the model goes on working while it runs (a subagent, a workflow), as the adapter decides; false is a background process (a command, a monitor). `parentTaskId`: the `taskId` of the subagent that launched it; absent for one the main agent launched. */
export type BackgroundTask = { id: string; kind: string; description: string; agentWork: boolean; parentTaskId?: string };

/** What names the session an event is about when it lives on another host: that server's id and the name this one has for it. An event without them is of this host. */
export type OnHost = { serverId?: string; host?: string };

export type ChatEvent =
  | { kind: 'user'; text: string; /** The name of the command invoked, when the message invoked one. */ command?: string; /** What the text names, for the app to draw (`references.ts`). */ references?: Reference[]; /** Set for a message another session sent: who, with the title it had. */ from?: { sessionId: string; title: string } & Pick<OnHost, 'serverId'>; /** The `requestId` of the `session_send` that sent it. */ requestId?: string; /** Set when it steered a turn that was open, which goes on: it does not begin one. */ steered?: true }
  // `parentCallId` is the call that launched the subagent the event was made in; absent for the main agent's own
  | { kind: 'assistant'; text: string; parentCallId?: string } // a finished message
  | { kind: 'reasoning'; text: string; parentCallId?: string } // one finished thinking block, before the answer of its turn; never streamed
  | { kind: 'delta'; text: string } // streaming, never stored
  | { kind: 'tool_start' | 'tool_end'; callId: string; tool: string; arg?: string; output?: string[]; status?: 'ok' | 'err'; parentCallId?: string }
  // A subagent's life (a `local_agent` task of the provider), joined to its launching call by `callId`; `taskId` is what stopping it takes.
  | {
      kind: 'task';
      callId: string;
      taskId: string;
      state: 'started' | 'progress' | 'completed' | 'failed' | 'stopped';
      agentType?: string;
      /** What the subagent was launched with (its title) or, in a progress event, what it is doing. */
      text?: string;
      lastTool?: string;
      tools?: number;
      tokens?: number;
      ms?: number;
      background?: boolean;
      /** The call of the subagent that launched this one; absent for one the main agent launched. */
      parentCallId?: string;
      /** What the subagent returned (or why it failed), on completed, failed or stopped events when the provider sent a string. */
      summary?: string;
    }
  // A background process that ended (a command, a monitor, a dev server: not agent work), stored once when it ends so it stays visible after it leaves `background`. The provider says no exit code: `failed` is all it says of a bad end.
  | {
      kind: 'process';
      taskId: string;
      state: 'completed' | 'failed' | 'stopped';
      /** The provider's type of task (`local_bash`, `monitor_mcp`...). */
      taskType: string;
      /** What it was started with (its command or description). */
      text: string;
      /** The `taskId` of the subagent that launched it; absent for one the main agent launched. */
      parentTaskId?: string;
      /** How long it ran, in ms. */
      ms: number;
    }
  | { kind: 'approval'; approvalId: string; tool: string; arg?: string; choices: ChatChoice[]; /** Set when the approval is the agent asking questions: the person answers them with `answers`. */ questions?: ChatQuestion[] }
  | { kind: 'approval_answered'; approvalId: string; choiceId: string; /** Question text to the answer; a multiple choice joins its picks with a comma. */ answers?: Record<string, string> }
  | { kind: 'option'; id: string; value: string }
  /** A turn the provider opened itself, with no message from the person (a background subagent ended and the SDK answers it). The host's own: never stored, never shown. */
  | { kind: 'turn_start' }
  /** The title the provider gave the conversation (Claude's, Antigravity's): the host's own, to name the session with; never stored, never shown as an event. */
  | { kind: 'title'; title: string }
  | { kind: 'turn_end'; outcome: 'ok' | 'interrupted' | 'error'; model?: string; usage?: ChatUsage; /** The provider's own id of the turn, what a fork is cut at; absent when it gave none. */ providerTurnId?: string }
  /** The provider summarized the conversation to free context: the person's `/compact` or its own auto-compact (`trigger`; absent when the provider does not say). `before` and `after` are the context in tokens, `ms` how long it took. A failure sets `error` and nothing else: the context is as it was. */
  | { kind: 'compact'; trigger?: 'manual' | 'auto'; before?: number; after?: number; ms?: number; error?: string }
  | { kind: 'background'; /** Every task the agent has running in the background (a command, a monitor, a subagent) after the change; the whole set each time, never stored. */ tasks: BackgroundTask[] }
  | { kind: 'error'; text: string; /** Set when the provider says the account ran out, which a retried rate limit never is. */ reason?: 'usage_limit'; /** When it resets, in ms since the epoch, when the provider gives a timestamp. */ resetsAt?: number; /** When it resets, in the provider's own words, when it gives only those. Never set with `resetsAt`. */ resetText?: string }
  /** The end of a session this one created or started, as the turn it opened here: `text` is the line the app draws, `answer` what that session's agent said, cut. Said by the host, never an adapter, and stored as a wake, not as a message of the person. */
  | { kind: 'wake'; text: string; /** The code and parameters of `text`, as a notice's. */ code: string; params: TextParams; session: string; title: string; outcome: 'ok' | 'failed' | 'needs_you'; answer: string } & OnHost
  /** What came back to the session that created another or started a provider run, at the moment it happened: the end of that session's first task, or an approval it starts waiting for (`answer` is what it asks). Said by the host, never an adapter; the app draws it as the answer row. */
  | { kind: 'handback'; session: string; title: string; /** A provider run, not a created session. */ run: boolean; outcome: 'ok' | 'failed' | 'needs_you'; answer: string } & OnHost
  /** An HTML page the agent shows with `html_show`: `page` names the copy the host keeps (`pages.ts`). Said by the host, never an adapter. */
  | { kind: 'page'; page: string; title: string }
  | { kind: 'notice'; text: string; /** The code and parameters of `text`; a notice stored before they existed has neither. */ code?: string; params?: TextParams; /** The id the provider no longer had, kept so the cause can be looked for. */ lostNativeId?: string; /** Set when the notice is a switch of agent, naming the agents as the config does and the models they run: the old agent's last turn (else its option) and the new conversation's own. */ switched?: { from: string; to: string; fromModel?: string; toModel?: string }; /** The other session the notice is about. */ session?: string; /** Set on the notice of a session's end that a `session_wait` or `provider_run_wait` answered: the creator got the answer there. */ waited?: boolean } & OnHost; // said by the host, never by an adapter: a plain line, not a failure

export interface ChatConversation {
  readonly options: ChatOption[];
  /** What the provider lets the person invoke in this conversation; empty when it has none or does not say. */
  readonly commands: ChatCommand[];
  /** The provider's id for this conversation, once it has one. */
  readonly nativeId: string | undefined;
  /** Set when a resume found nothing to resume and the provider began a new conversation instead: the agent remembers nothing of the earlier ones. */
  readonly startedOver?: boolean;
  /** Set when the sessions MCP was handed over and the provider could not start or reach it: the conversation works without it, and the host says so. */
  readonly mcpProblem?: string;
  /** The version of the Codex app-server behind this conversation, as `1.2.3`; none for another provider or when it did not say. */
  readonly appServerVersion?: string;
  /** The agent's process, when it leads a group of its own: what the next host needs to sweep it if this one dies. `command` is what it was started with. */
  readonly process?: { pid: number; pgid: number; command: string };
  /** `text` is the message, or what follows the command's name when one is invoked (the provider's own way of invoking it is the adapter's). */
  send(text: string, command?: ChatCommand): void;
  /** Steers the active turn with a follow-up message from the person without cancelling in-flight work. Absent when the provider cannot steer; rejects with `session.notSteerable` when the active turn cannot be steered. */
  steer?(text: string): Promise<void>;
  answer(approvalId: string, choiceId: string, answers?: Record<string, string>): void;
  interrupt(): Promise<void>;
  /** Ends one running subagent by the task id its `task` event carried; the end itself arrives as that task's `stopped` event. Absent when the provider has no subagents to stop. */
  stopTask?(taskId: string): Promise<void>;
  setOption(id: string, value: string): Promise<void>;
  close(): Promise<void>;
  onEvent(listener: (event: ChatEvent) => void): void;
  /** Called once when the agent's process ends on its own, after the events that say so; never for a `close()`. */
  onEnd(listener: () => void): void;
}

/** What an account sets of how its CLI starts, besides its binary and login (`providers.json`): the adapter turns it into the arguments its CLI takes. */
export type ChatLaunch = Pick<Account, 'autoCompact' | 'idleCompaction' | 'launchArgs'>;

export interface ChatRunner {
  /** Rejects with a `ChatRefused` when the provider is not installed, not logged in, or does not know the id to resume. */
  open(args: { folder: string; resume?: string; /** Taken instead of `resume`: a new conversation that holds the one of `nativeId` up to the end of its turn `turnId`. Rejects with `agent.forkFailed` when the provider cannot. */ fork?: { nativeId: string; turnId: string }; options?: Record<string, string>; /** The agent's `command` from the config: the binary to run, else the one on the path. */ command?: string; /** The account's compaction and launch arguments; none when it sets none. */ launch?: ChatLaunch; env: NodeJS.ProcessEnv; /** The sessions MCP of this one conversation, by the key it is registered under, its URL and its bearer token (never logged, never in `argv`); none for a probe. */ mcp?: { serverName: string; url: string; token: string; /** Every tool of the sessions MCP, by name: the adapter lets them run without asking. */ tools?: string[] }; /** What the conversation opens with as its instructions (`instructions.ts`, with the handoff of a switched session at the end, ADR 0032): Claude's appended system prompt, Codex's developer instructions, each after the person's own. Never in front of a message. */ instructions?: string; /** Set for a child session (ADR 0033): its approvals offer Allow and Deny and none of the provider's suggestions, which would raise what it may do. */ child?: boolean; /** Set when the conversation only lists what the agent offers and ends: an adapter whose provider keeps a record of every conversation it opens removes this one. */ probe?: boolean }): Promise<ChatConversation>;
}

export type { TextParams };

/** A code is `<area>.<what>`, named by what happened ([ADR 0055](../../docs/adr/design/0055-a-refusal-carries-a-code-and-its-parameters-and-its-english-words-are-the-fallback.md)). */
export const textCode = /^[a-z][a-zA-Z]*(\.[a-z][a-zA-Z]*)+$/;

/** A reason computed apart from the throw: a code, its English words and its parameters. */
export type Reason = { code: string; words: string; params?: TextParams };

/**
 * A failure whose message is for the person, in words: it travels to the client as it is, with its code and parameters beside it. Any other error is logged and reaches the client as "internal error".
 * Node strips types, so `pnpm typecheck` is what refuses a `ChatRefused` without its code.
 */
export class ChatRefused extends Error {
  code: string;
  params: TextParams;
  constructor(code: string, message: string, params: TextParams = {}) {
    super(message);
    this.code = code;
    this.params = params;
  }
}

/** A `ChatRefused` for a reason a helper computed. */
export const refusedFor = (reason: Reason) => new ChatRefused(reason.code, reason.words, reason.params);
