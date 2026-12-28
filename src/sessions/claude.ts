import { randomUUID } from 'node:crypto';
import { execFile, spawn } from 'node:child_process';
import { readFile, stat } from 'node:fs/promises';
import { resolve as resolvePath } from 'node:path';
import { query as sdkQuery, USAGE_LIMIT_ERROR_PREFIXES, type ModelInfo, type PermissionResult, type PermissionUpdate, type Query, type SDKMessage, type SDKUserMessage, type SlashCommand } from '@anthropic-ai/claude-agent-sdk';
import { createScopedLogger } from '@ashulab/universal-logger';
import { z } from 'zod';
import { localUrl } from '../harnesses/local.ts';
import { readClaudeTitle } from './claude-title.ts';
import { endGroup, resolveAgentBinary } from './group.ts';
import { ChatRefused, type ChatLaunch, type ChatChoice, type ChatCommand, type ChatConversation, type ChatEvent, type ChatOption, type ChatQuestion, type ChatRunner, type ChatUsage } from './runner.ts';

// The Claude adapter of the chat runner: the Agent SDK pointed at the user's own `claude` binary, which runs as the
// leader of its own process group (docs/research/chat-spike.md). The SDK is only the transport: everything below the
// `query` seam is Carrier's own parsing of the messages it yields, and a message it does not know gives no event.

const log = createScopedLogger('sessions');

const PERMISSION_MODES = [
  { id: 'default', label: 'Ask before each change' },
  { id: 'acceptEdits', label: 'Accept edits' },
  { id: 'plan', label: 'Plan only' },
  { id: 'auto', label: 'Auto' },
]; // `bypassPermissions` is left out: it needs a flag of its own, which refuses to run as root; `access.ts` answers in its place

/** The variable of the claude process that holds the sessions MCP's token; the header of the injected server names it. */
const MCP_TOKEN_ENV = 'CARRIER_MCP_TOKEN';

// What the model goes on working on while it runs (Carrier's rule, ADR 0056); any other `task_type` is a background process.
const AGENT_WORK = new Set(['local_agent', 'local_workflow', 'in_process_teammate', 'remote_agent']);

/** Limit on `--append-system-prompt-file` so a huge or non-regular file cannot stall the sessions service. */
const MAX_APPEND_PROMPT_BYTES = 256 * 1024;

async function readAppendedPromptFile(folder: string, file: string): Promise<string | undefined> {
  const target = resolvePath(folder, file);
  try {
    const info = await stat(target);
    if (!info.isFile() || info.size > MAX_APPEND_PROMPT_BYTES) {
      log.warn('claude --append-system-prompt-file skipped', { file, size: info.size, isFile: info.isFile() });
      return undefined;
    }
    return await readFile(target, 'utf8');
  } catch (error) {
    log.warn('claude could not read --append-system-prompt-file', { file, error: String(error) });
    return undefined;
  }
}

/** The statuses of an MCP server that cannot be used (`pending` is still connecting, and is not a failure). */
const MCP_DOWN = ['failed', 'needs-auth', 'disabled', 'disconnected'];

export type ClaudeChatDeps = {
  query: typeof sdkQuery;
  /** The `claude` to run: `command` when given, else the one found on the path. Throws when there is none. */
  resolve: (command: string | undefined, env: NodeJS.ProcessEnv) => string;
  /** Whether the user is logged in to the binary. */
  loggedIn: (binary: string, env: NodeJS.ProcessEnv) => Promise<boolean>;
  /** The title Claude gave a conversation, read from the account's own config directory; none when it has not written one. Absent in tests that do not look at titles. */
  title?: (env: NodeJS.ProcessEnv, sessionId: string) => Promise<string | undefined>;
  /** Starts the binary as the leader of its own group. Absent in tests, where the transport is the query itself. */
  spawn?: NonNullable<Parameters<typeof sdkQuery>[0]['options']>['spawnClaudeCodeProcess'];
};

const resolveClaude = (command: string | undefined, env: NodeJS.ProcessEnv) => resolveAgentBinary('claude', command, env);

const claudeLoggedIn = (binary: string, env: NodeJS.ProcessEnv) =>
  new Promise<boolean>((done) => {
    execFile(binary, ['auth', 'status'], { env, timeout: 15_000 }, (_error, stdout) => {
      try {
        done((JSON.parse(stdout) as { loggedIn?: unknown }).loggedIn === true);
      } catch {
        done(false);
      }
    });
  });

const ownGroup: NonNullable<ClaudeChatDeps['spawn']> = (o) => spawn(o.command, o.args, { cwd: o.cwd, env: o.env as NodeJS.ProcessEnv, stdio: ['pipe', 'pipe', 'pipe'], detached: true });

export const realClaudeDeps: ClaudeChatDeps = { query: sdkQuery, resolve: resolveClaude, loggedIn: claudeLoggedIn, title: readClaudeTitle, spawn: ownGroup };

export function claudeChatRunner(deps: ClaudeChatDeps = realClaudeDeps): ChatRunner {
  return {
    async open({ folder, resume, fork, options = {}, command, launch = {}, env, mcp, instructions, child = false }) {
      let binary: string;
      try {
        binary = deps.resolve(command, env);
      } catch {
        if (command === undefined) throw new ChatRefused('agent.notInstalled', 'Claude is not installed: there is no "claude" on the path', { agent: 'Claude' });
        throw new ChatRefused('agent.commandNotRunnable', `Claude is not installed: "${command}" cannot be run`, { agent: 'Claude', command });
      }
      if (!(await deps.loggedIn(binary, env))) throw new ChatRefused('agent.notLoggedIn', 'Claude is not logged in; run "claude" once to log in', { agent: 'Claude' });
      const extraArgs = extraArgsOf(launch); // before anything starts, so a refusal reaches the person in its own words
      const begin = async (from: string | undefined) => {
        const conversation = new ClaudeConversation(options, from, child, fork);
        try {
          await conversation.start(deps, { folder, binary, env, extraArgs, mcp, instructions });
        } catch (error) {
          await conversation.close();
          throw error;
        }
        return conversation;
      };
      try {
        return await begin(resume);
      } catch (error) {
        // `claude --resume <unknown id>` ends with "No conversation found with session ID: <id>" (the SDK prefixes it with "Claude Code returned an error result: ").
        // Claude Code keeps its transcripts in its own config folder; when they are gone (a broken `projects` link, a cleaned folder) it cannot resume and never will. Start over in the same folder instead of failing on every try.
        if (resume !== undefined && /No conversation found/i.test(String(error instanceof Error ? error.message : error))) {
          log.warn(`claude has no transcript for ${resume}; starting a new conversation in its folder`);
          try {
            const conversation = await begin(undefined);
            conversation.startedOver = true;
            return conversation;
          } catch (retry) {
            log.error('claude could not be started', retry);
            throw new ChatRefused('agent.startFailed', 'Claude could not be started', { agent: 'Claude' });
          }
        }
        // a source with no transcript, or a turn it does not hold any more (one from before a compaction): the host goes on by handoff on this code alone
        const forkRefused = fork !== undefined && /No conversation found|No message found/i.test(String(error instanceof Error ? error.message : error));
        if (forkRefused) log.warn('claude refused to fork a conversation', { error: String(error) });
        else log.error('claude could not be started', error);
        if (forkRefused) throw new ChatRefused('agent.forkFailed', 'Claude could not fork that conversation', { agent: 'Claude' });
        throw resume === undefined ? new ChatRefused('agent.startFailed', 'Claude could not be started', { agent: 'Claude' }) : new ChatRefused('agent.resumeFailed', 'Claude could not resume that conversation', { agent: 'Claude' });
      }
    },
  };
}

class ClaudeConversation implements ChatConversation {
  nativeId: string | undefined;
  startedOver = false;
  private listeners: ((event: ChatEvent) => void)[] = [];
  private endListeners: (() => void)[] = [];
  private query!: Query;
  private models: ModelInfo[] = [];
  /** What the SDK lists to invoke (skills of the person, the project and plugins, and Claude Code's own commands). */
  private slash: SlashCommand[] = [];
  /** The ones whose use is the terminal's (`/exit`): a message box has no business listing them. */
  private terminalOnly = new Set<string>();
  private mode: string;
  private model: string;
  private effort: string;
  private input = inputQueue();
  private pending = new Map<string, { input: Record<string, unknown>; suggestions: PermissionUpdate[]; asking: boolean; resolve: (result: PermissionResult) => void }>();
  private tools = new Map<string, string>();
  /** The subagents seen start, by task id, to the call that launched each: a progress or an end of any other task is not a subagent's, and a nested subagent finds its launcher's call here. */
  private agents = new Map<string, string>();
  /** The background processes seen in the set, by task id, until their `task_notification` says how they ended (a foreground command never was in the set and leaves no record). */
  private processes = new Map<string, { taskType: string; description: string; parentTaskId?: string; seenAt: number }>();
  /** The sessions MCP's tools as the harness names them (`mcp__server__tool`). */
  private mcpTools = new Set<string>();
  private turning = false;
  private interrupting = false;
  /** The steers Claude Code has queued and not yet read, by the uuid each was pushed with: its `command_lifecycle` messages say when one is read or cancelled. */
  private steers = new Map<string, { queued: boolean }>();
  /** Whether this Claude Code says what becomes of each message (`msg_lifecycle_v1` of its `system/init`): one that does not leaves nothing to wait for. */
  private saysLifecycle = false;
  /** The end of a turn that a queued steer goes on: Claude Code gives a result and answers the steer in a second one, which the host must see as one turn. */
  private held: { usage: ChatUsage; end: ChatEvent; waiting: boolean } | undefined;
  /** The end of a turn on its way to the host (it waits for the title): a steer that comes meanwhile opens the next turn after it. */
  private settling: Promise<void> | undefined;
  /** Turns that Carrier started itself (an `/effort` change) and the person must not see. */
  private hidden = 0;
  private lastModel: string | undefined;
  /** What the turn's last model call of its own (not a subagent's) read: the context at the turn's end. The result's `usage` adds every call up, which is not it. */
  private lastContext: number | undefined;
  /** LM Studio's `input_tokens` already holds what came from the cache, which Anthropic counts apart. */
  private cacheInInput = false;
  private lastUuid: string | undefined;
  /** The reset the CLI's own message about a usage limit gave, held until the turn's result says whether it was one (epoch ms). */
  private limitResetsAt: number | undefined;
  private closing = false;
  /** What reads the title Claude gave the conversation, with the account's environment, and the title last said, so it is said once. */
  private titleOf: (() => Promise<string | undefined>) | undefined;
  private titleSaid: string | undefined;
  /** Whether the first turn of this process was waited on for its title: the CLI writes it as the turn ends, so only that turn waits for it. */
  private titleWaited = false;
  private pid: number | undefined;
  private command: string | undefined;
  private chosen: Record<string, string>;
  /** A child session: its approvals carry none of the CLI's suggestions. */
  private child: boolean;
  mcpProblem: string | undefined;
  /** What this conversation is forked from, until its `system/init` gives it its own id. */
  private fork: { nativeId: string; turnId: string } | undefined;

  constructor(chosen: Record<string, string>, resume: string | undefined, child: boolean, fork?: { nativeId: string; turnId: string }) {
    this.fork = fork;
    this.chosen = chosen;
    this.child = child;
    this.nativeId = resume;
    this.mode = chosen.permissionMode ?? 'default';
    this.model = chosen.model ?? 'default';
    this.effort = chosen.effort ?? '';
  }

  async start(deps: ClaudeChatDeps, { folder, binary, env, extraArgs, mcp, instructions }: { folder: string; binary: string; env: NodeJS.ProcessEnv; extraArgs: Record<string, string | null>; mcp?: { serverName: string; url: string; token: string; tools?: string[] }; instructions?: string }) {
    this.cacheInInput = env.ANTHROPIC_BASE_URL === localUrl.lmstudio;
    const spawnOwn = deps.spawn && ((o: Parameters<NonNullable<ClaudeChatDeps['spawn']>>[0]) => {
      const child = deps.spawn!(o);
      this.pid = (child as { pid?: number }).pid;
      this.command = o.command;
      return child;
    });
    const readTitle = deps.title;
    if (readTitle !== undefined && this.child === false) this.titleOf = () => (this.nativeId === undefined ? Promise.resolve(undefined) : readTitle(env, this.nativeId));
    // Claude Code drops its own `--append-system-prompt` flags when the SDK sends an `append`, so what the account appends goes first in that value, before Carrier's instructions (and any handoff).
    const { 'append-system-prompt': appended, 'append-system-prompt-file': appendedFile, ...otherArgs } = extraArgs;
    const append = instructions === undefined ? undefined : [appendedFile ? await readAppendedPromptFile(folder, appendedFile) : undefined, appended, instructions].filter(Boolean).join('\n\n');
    this.query = deps.query({
      prompt: this.input.iterable,
      options: {
        cwd: folder,
        env: mcp ? { ...env, [MCP_TOKEN_ENV]: mcp.token } : env,
        pathToClaudeCodeExecutable: binary,
        includePartialMessages: true,
        // without it a foreground subagent's thinking and text never arrive, only its calls (docs/research/chat-subagents.md)
        forwardSubagentText: true,
        // by default Claude Code sends each thinking block with its text left out, so there is nothing to show; this asks for the summary
        extraArgs: { ...(append === undefined ? extraArgs : otherArgs), 'thinking-display': 'summarized' },
        canUseTool: (tool, input, { toolUseID, suggestions = [], title }) => this.ask(toolUseID, tool, input, suggestions, title),
        ...(spawnOwn && { spawnClaudeCodeProcess: spawnOwn }),
        ...(this.chosen.model && { model: this.chosen.model }),
        ...(this.chosen.permissionMode && { permissionMode: this.chosen.permissionMode as never }),
        ...(this.chosen.effort && { effort: this.chosen.effort as never }),
        ...(this.nativeId && { resume: this.nativeId }),
        // the one-step fork, not `forkSession()`: it takes this account's `env` (docs/research/session-fork-spike.md)
        ...(this.fork && { resume: this.fork.nativeId, forkSession: true, resumeSessionAt: this.fork.turnId }),
        // the system prompt stays Claude Code's own and the instructions are appended to it: a handoff in front of a command made the model run its skill itself
        ...(append !== undefined && { systemPrompt: { type: 'preset' as const, preset: 'claude_code' as const, append } }),
        // The SDK writes `mcpServers` into the `argv` of the claude process, where any user of the machine can read it, so the header names the token and the token itself rides in that process's environment (Claude Code expands `${VAR}` in these headers). Never in `extraArgs`, never in a config file; every tool of it runs without asking, each named, whatever the mode.
        ...(mcp && {
          // the SDK's default, 'initialize', needs a claude binary of 2.1.326 or newer and ours is the person's own: an older one would fail at startup
          mcpServersDelivery: 'argv' as const,
          mcpServers: { [mcp.serverName]: { type: 'http' as const, url: mcp.url, headers: { Authorization: `Bearer \${${MCP_TOKEN_ENV}}` } } },
          allowedTools: (mcp.tools ?? []).map((tool) => `mcp__${mcp.serverName}__${tool}`),
        }),
      },
    });
    const ready = await this.query.initializationResult();
    this.models = ready.models;
    this.mcpTools = new Set((mcp?.tools ?? []).map((tool) => `mcp__${mcp!.serverName}__${tool}`));
    this.slash = ready.commands ?? [];
    // The reply of `initializationResult` carries no MCP verdict; `mcpServerStatus` does, and at once for a server that is down (checked against the real Claude Code). A status that cannot be read is no verdict: a broken MCP never blocks a chat.
    if (mcp) {
      try {
        const injected = (await this.query.mcpServerStatus()).find((s) => s.name === mcp.serverName);
        if (injected && MCP_DOWN.includes(injected.status)) this.mcpProblem = injected.error ? `${injected.status}: ${injected.error}` : injected.status;
      } catch (error) {
        log.warn('the status of the sessions MCP could not be read', error);
      }
    }
    void this.pump();
  }

  get process() {
    return this.pid === undefined || this.command === undefined ? undefined : { pid: this.pid, pgid: this.pid, command: this.command }; // it leads its own group (`ownGroup`)
  }

  get options(): ChatOption[] {
    const efforts = this.effortsOf(this.model);
    return [
      { id: 'permissionMode', label: 'Permission mode', values: this.mode === 'dontAsk' ? [{ id: 'dontAsk', label: "Don't ask" }, ...PERMISSION_MODES] : PERMISSION_MODES, current: this.mode },
      { id: 'model', label: 'Model', values: this.models.map((m) => ({ id: m.value, label: m.displayName, ...(m.description && { detail: m.description }), ...(m.resolvedModel && { version: m.resolvedModel }), efforts: this.effortsOf(m.value) })), current: this.model },
      ...(efforts.length > 0 ? [{ id: 'effort', label: 'Reasoning effort', values: efforts.map((id) => ({ id, label: id })), current: this.effort }] : []),
    ];
  }

  /** A model that lists no levels of its own has the default model's. */
  private effortsOf = (model: string): string[] => this.models.find((m) => m.value === model)?.supportedEffortLevels ?? this.models.find((m) => m.value === 'default')?.supportedEffortLevels ?? [];

  get commands(): ChatCommand[] {
    return this.slash
      .filter((c) => !this.terminalOnly.has(c.name))
      .map((c) => ({ id: c.name, name: c.name, description: c.description, ...(c.argumentHint && { argumentHint: c.argumentHint }), kind: c.builtin ? ('command' as const) : ('skill' as const) }));
  }

  send(text: string, command?: ChatCommand) {
    this.turning = true;
    this.interrupting = false;
    // Claude Code reads a slash at the start of a message as the command or skill that follows it
    this.input.push(command === undefined ? text : `/${command.name}${text === '' ? '' : ` ${text}`}`);
  }

  async steer(text: string) {
    await this.settling;
    if (this.closing) throw new Error('The Claude conversation is closed');
    if (!this.turning) {
      this.emit({ kind: 'turn_start' });
      this.send(text);
      return;
    }
    // Push without `priority` so Claude folds the steer into the running turn (docs/research/steer-mid-turn.md); the uuid is what a stop cancels it by.
    const uuid = randomUUID();
    this.steers.set(uuid, { queued: false });
    this.input.push(text, uuid);
  }

  answer(approvalId: string, choiceId: string, answers?: Record<string, string>) {
    const ask = this.pending.get(approvalId);
    if (ask === undefined) throw new ChatRefused('agent.approval.notPending', 'That approval is not pending any more');
    const suggestion = choiceId.startsWith('suggestion:') ? ask.suggestions[Number(choiceId.slice('suggestion:'.length))] : undefined;
    if (choiceId === 'deny') ask.resolve({ behavior: 'deny', message: ask.asking ? 'The user skipped the questions.' : 'The user declined this.' });
    else if (choiceId === 'allow' && ask.asking && answers === undefined) throw new ChatRefused('agent.approval.answersNeeded', 'The questions need their answers');
    else if (choiceId === 'allow') ask.resolve({ behavior: 'allow', updatedInput: answers === undefined ? ask.input : { ...ask.input, answers } });
    else if (suggestion) ask.resolve({ behavior: 'allow', updatedInput: ask.input, updatedPermissions: [suggestion] });
    else throw new ChatRefused('agent.approval.choiceUnknown', 'That is not one of the choices');
    this.pending.delete(approvalId);
    this.emit({ kind: 'approval_answered', approvalId, choiceId, ...(answers && { answers }) });
  }

  async interrupt() {
    if (!this.turning) return;
    this.interrupting = true;
    this.denyPending();
    // One still on its way to Claude Code would come after the interrupt and not be cancelled by it, so its `queued` is waited for.
    for (let waited = 0; this.saysLifecycle && this.turning && waited < 1_000 && [...this.steers.values()].some((steer) => !steer.queued); waited += 20) await new Promise((resolve) => setTimeout(resolve, 20));
    if (!this.turning) return;
    // A steer still queued survives a plain interrupt and would start a turn of its own after the stop. The option is in the SDK's runtime and not in its types.
    await (this.query.interrupt as (options?: { cancelQueued: boolean }) => Promise<unknown>).call(this.query, ...(this.steers.size > 0 ? [{ cancelQueued: true }] : []));
    // The turn ends at its `result`; wait for it, so the host never sees the next turn start before this one's end.
    for (let waited = 0; this.turning && waited < 5_000; waited += 50) await new Promise((resolve) => setTimeout(resolve, 50));
  }

  async stopTask(taskId: string) {
    await this.query.stopTask(taskId);
  }

  async setOption(id: string, value: string) {
    const option = this.options.find((o) => o.id === id);
    if (option === undefined) throw new ChatRefused('agent.option.unknown', `There is no option "${id}"`, { option: id });
    if (!option.values.some((v) => v.id === value)) throw new ChatRefused('agent.option.valueUnknown', `"${value}" is not a value of ${id}`, { value, option: id });
    if (id === 'permissionMode') {
      await this.query.setPermissionMode(value as never);
      this.mode = value;
    } else if (id === 'model') {
      await this.query.setModel(value === 'default' ? undefined : value);
      this.model = value;
    } else {
      if (this.turning) throw new ChatRefused('agent.effort.turning', 'The reasoning effort can only change between turns');
      this.hidden++;
      this.input.push(`/effort ${value}`);
      this.effort = value;
    }
    this.emit({ kind: 'option', id, value });
  }

  async close() {
    if (this.closing) return;
    this.closing = true;
    this.denyPending();
    this.input.end();
    this.query?.close();
    if (this.pid !== undefined) await endGroup(this.pid);
  }

  onEvent(listener: (event: ChatEvent) => void) {
    this.listeners.push(listener);
  }

  onEnd(listener: () => void) {
    this.endListeners.push(listener);
  }

  private emit(...events: ChatEvent[]) {
    for (const event of events) for (const listener of this.listeners) listener(event);
  }

  /** The title Claude gave the conversation when it is new: the first turn waits a moment for it (the CLI writes it as the turn ends), the next ones look once. */
  private async providerTitle(): Promise<string | undefined> {
    if (this.titleOf === undefined) return undefined;
    const tries = this.titleWaited ? 1 : 6;
    this.titleWaited = true;
    for (let i = 0; i < tries; i++) {
      if (i > 0) await new Promise((done) => setTimeout(done, 200));
      try {
        const title = await this.titleOf();
        if (title === undefined) continue;
        if (title === this.titleSaid) return undefined;
        this.titleSaid = title;
        return title;
      } catch (error) {
        log.warn('the title of a claude conversation could not be read', { error: String(error) });
        return undefined;
      }
    }
    return undefined;
  }

  private denyPending() {
    for (const ask of this.pending.values()) ask.resolve({ behavior: 'deny', message: 'The turn was interrupted.', interrupt: true });
    this.pending.clear();
  }

  private ask(approvalId: string, tool: string, input: Record<string, unknown>, suggestions: PermissionUpdate[], title?: string): Promise<PermissionResult> {
    // `plan` asks for every tool of a server whatever `allowedTools` says (checked against the real Claude Code), and delegating is not a change to the code
    if (this.mode === 'plan' && this.mcpTools.has(tool)) return Promise.resolve({ behavior: 'allow', updatedInput: input });
    const questions = tool === 'AskUserQuestion' ? questionsOf(input) : undefined;
    // a child's approvals never change its mode, folders or rules: nothing raises it from inside
    if (this.child) suggestions = [];
    const choices: ChatChoice[] = questions
      ? [{ id: 'allow', label: 'Send answers', allow: true }, { id: 'deny', label: 'Skip', allow: false }]
      : [
          { id: 'allow', label: 'Allow', allow: true },
          { id: 'deny', label: 'Deny', allow: false },
          ...suggestions.map((s, i) => ({ id: `suggestion:${i}`, label: labelOf(s), allow: true, lasts: true as const })),
        ];
    return new Promise((resolve) => {
      this.pending.set(approvalId, { input, suggestions, asking: questions !== undefined, resolve });
      this.emit(questions ? { kind: 'approval', approvalId, tool, choices, questions } : { kind: 'approval', approvalId, tool, arg: argOf(tool, input) ?? title, choices });
    });
  }

  private async pump() {
    try {
      for await (const message of this.query) {
        try {
          const events = this.translate(message);
          // the provider's title goes before the end of the turn that earned it, so the session has it when the host looks for a title of its own
          if (events.some((event) => event.kind === 'turn_end' && event.outcome === 'ok')) {
            let settled!: () => void;
            this.settling = new Promise((resolve) => (settled = resolve));
            try {
              const title = await this.providerTitle();
              if (title !== undefined) this.emit({ kind: 'title', title });
              this.emit(...events);
            } finally {
              this.settling = undefined;
              settled();
            }
          } else this.emit(...events);
        } catch (error) {
          log.error('a claude message could not be handled', error);
        }
      }
    } catch (error) {
      if (!this.closing) log.error('the claude stream failed', error);
    }
    if (this.closing) return;
    // The process ended on its own: that is the end of the turn that was running.
    this.emit({ kind: 'error', text: 'The Claude process ended' });
    if (this.turning) this.emit({ kind: 'turn_end', outcome: 'error', model: this.lastModel });
    this.turning = false;
    for (const listener of this.endListeners) listener();
  }

  /** The events of one SDK message. Never throws on a shape it does not know: that message gives none. */
  private translate(message: SDKMessage): ChatEvent[] {
    const m = message as { type: string; subtype?: string; session_id?: string; [key: string]: any };
    // A fork is written to disk with its first turn, and what comes before its `system/init` (a hook's messages) already names it: an id kept from those could not be resumed
    if (m.type === 'system' && m.subtype === 'init') this.fork = undefined;
    if (typeof m.session_id === 'string' && this.fork === undefined) this.nativeId = m.session_id;
    if (m.type === 'result') return this.turnEnd(m);
    if (m.type === 'command_lifecycle') return this.steerMoved(m);
    if (m.type === 'system' && m.subtype === 'init' && Array.isArray(m.capabilities)) this.saysLifecycle = m.capabilities.includes('msg_lifecycle_v1');
    // the whole set of live background tasks each time (the SDK's level signal); the ones that are not activity (watchers) are left out
    if (m.type === 'system' && m.subtype === 'background_tasks_changed' && Array.isArray(m.tasks)) {
      const tasks = (m.tasks as { task_id?: unknown; task_type?: unknown; description?: unknown; ambient?: unknown; parent_task_id?: unknown }[]).filter((task) => task.ambient !== true && typeof task.task_id === 'string');
      // agent work is an allowlist on the exact `task_type` (the SDK types it as a free string): anything else, known or not, is a process
      const listed = tasks.map((task) => {
        const agentWork = typeof task.task_type === 'string' && AGENT_WORK.has(task.task_type);
        const parentTaskId = typeof task.parent_task_id === 'string' && task.parent_task_id !== '' ? { parentTaskId: task.parent_task_id } : {};
        const entry = { id: String(task.task_id), kind: String(task.task_type ?? 'task'), description: String(task.description ?? ''), agentWork, ...parentTaskId };
        if (agentWork === false && this.processes.has(entry.id) === false) this.processes.set(entry.id, { taskType: entry.kind, description: entry.description, ...parentTaskId, seenAt: Date.now() });
        return entry;
      });
      return [{ kind: 'background', tasks: listed }];
    }
    // how a background process ended: its record, once (what ended a subagent is its `task` event, below)
    if (m.type === 'system' && m.subtype === 'task_notification' && typeof m.task_id === 'string' && ['completed', 'failed', 'stopped'].includes(m.status) && this.processes.has(m.task_id)) {
      const process = this.processes.get(m.task_id)!;
      this.processes.delete(m.task_id);
      const ms = typeof m.duration_ms === 'number' && Number.isFinite(m.duration_ms) ? m.duration_ms : Date.now() - process.seenAt;
      return [{ kind: 'process', taskId: m.task_id, state: m.status, taskType: process.taskType, text: process.description, ...(process.parentTaskId !== undefined && { parentTaskId: process.parentTaskId }), ms }];
    }
    if (this.hidden > 0) return [];
    switch (m.type) {
      case 'system':
        if (m.subtype === 'init' && typeof m.permissionMode === 'string') this.mode = m.permissionMode;
        // A `system/init` with no message sent is a turn the SDK opened itself (a background subagent ended): the adapter is in a turn until its `result`.
        if (m.subtype === 'init' && !this.turning) {
          this.turning = true;
          return [{ kind: 'turn_start' }];
        }
        if (m.subtype === 'init' && Array.isArray(m.terminal_slash_commands)) this.terminalOnly = new Set(m.terminal_slash_commands as string[]);
        if (m.subtype === 'compact_boundary') return [compactOf(m)];
        if (m.subtype === 'status' && m.compact_result === 'failed') return [{ kind: 'compact', error: typeof m.compact_error === 'string' && m.compact_error !== '' ? m.compact_error : 'The conversation could not be summarized' }];
        if (m.subtype === 'status' && typeof m.permissionMode === 'string' && m.permissionMode !== this.mode) {
          this.mode = m.permissionMode;
          return [{ kind: 'option', id: 'permissionMode', value: this.mode }];
        }
        return this.task(m);
      case 'stream_event': {
        // a subagent's partial text is dropped, not tagged: deltas are never stored (this SDK version sends none with a parent)
        if (parentOf(m) !== undefined) return [];
        const delta = m.event?.type === 'content_block_delta' && m.event.delta?.type === 'text_delta' ? m.event.delta.text : undefined;
        return typeof delta === 'string' && delta !== '' ? [{ kind: 'delta', text: delta }] : [];
      }
      case 'assistant': {
        const parentCallId = parentOf(m);
        const own = parentCallId === undefined ? {} : { parentCallId };
        // what a fork of this turn is cut at: the last message of the main agent (the `result`'s uuid is not in the transcript)
        if (parentCallId === undefined && typeof m.uuid === 'string') this.lastUuid = m.uuid;
        // "<synthetic>" is the CLI's own message (a usage limit, an API error), not a model the person ran; a subagent's model is not the turn's
        if (parentCallId === undefined && typeof m.message?.model === 'string' && m.message.model !== '<synthetic>') {
          this.lastModel = m.message.model;
          const read = (key: string) => (typeof m.message?.usage?.[key] === 'number' ? (m.message.usage[key] as number) : 0);
          const context = read('input_tokens') + (this.cacheInInput ? 0 : read('cache_read_input_tokens')) + read('cache_creation_input_tokens');
          if (context > 0) this.lastContext = context;
        }
        const events: ChatEvent[] = [];
        // A usage limit comes out once, as the `error` of the result: its words are not an answer
        if (m.message?.model === '<synthetic>' && isUsageLimit(m.api_error, textOf(m.message.content))) {
          const resets = m.api_error_params?.rate_limit_info?.resetsAt;
          if (typeof resets === 'number') this.limitResetsAt = resets * 1000; // seconds in the CLI's record
          return events;
        }
        for (const block of Array.isArray(m.message?.content) ? m.message.content : []) {
          if (block?.type === 'thinking' && typeof block.thinking === 'string' && block.thinking.trim() !== '') events.push({ kind: 'reasoning', text: block.thinking, ...own });
          if (block?.type === 'text' && typeof block.text === 'string' && block.text !== '') events.push({ kind: 'assistant', text: block.text, ...own });
          if (block?.type === 'tool_use' && typeof block.id === 'string') {
            this.tools.set(block.id, String(block.name));
            events.push({ kind: 'tool_start', callId: block.id, tool: String(block.name), arg: argOf(String(block.name), block.input), ...own });
          }
        }
        return events;
      }
      case 'user': {
        const parentCallId = parentOf(m);
        const events: ChatEvent[] = [];
        for (const block of Array.isArray(m.message?.content) ? m.message.content : []) {
          if (block?.type !== 'tool_result' || typeof block.tool_use_id !== 'string') continue;
          events.push({ kind: 'tool_end', callId: block.tool_use_id, tool: this.tools.get(block.tool_use_id) ?? '', output: textOf(block.content).split('\n'), status: block.is_error ? 'err' : 'ok', ...(parentCallId !== undefined && { parentCallId }) });
        }
        return events;
      }
      default:
        return [];
    }
  }

  /** The `task` event of a subagent's `task_started`, `task_progress` or `task_notification`; any other task (a subagent's Bash command is one too) and any other system message gives none. */
  private task(m: { subtype?: string; [key: string]: any }): ChatEvent[] {
    const state = m.subtype === 'task_started' ? 'started' : m.subtype === 'task_progress' ? 'progress' : m.subtype === 'task_notification' && ['completed', 'failed', 'stopped'].includes(m.status) ? m.status : undefined;
    if (state === undefined || typeof m.task_id !== 'string' || typeof m.tool_use_id !== 'string') return [];
    if (state === 'started') {
      if (m.task_type !== 'local_agent') return [];
      this.agents.set(m.task_id, m.tool_use_id);
    } else if (this.agents.get(m.task_id) !== m.tool_use_id) return [];
    const parentCallId = typeof m.parent_task_id === 'string' ? this.agents.get(m.parent_task_id) : undefined;
    const usage = m.usage as { total_tokens?: unknown; tool_uses?: unknown; duration_ms?: unknown } | null | undefined;
    const text = (value: unknown) => (typeof value === 'string' ? value : undefined);
    const count = (value: unknown) => (typeof value === 'number' && Number.isFinite(value) ? value : undefined);
    const ended = state === 'completed' || state === 'failed' || state === 'stopped';
    const fields = {
      agentType: text(m.subagent_type),
      text: text(m.description),
      lastTool: text(m.last_tool_name),
      tools: count(usage?.tool_uses),
      tokens: count(usage?.total_tokens),
      ms: count(usage?.duration_ms),
      background: typeof m.is_backgrounded === 'boolean' ? m.is_backgrounded : undefined,
      parentCallId,
      summary: ended ? text(m.summary) : undefined,
    };
    const present = Object.entries(fields).filter(([, value]) => value !== undefined);
    return [{ kind: 'task', callId: m.tool_use_id, taskId: m.task_id, state, ...Object.fromEntries(present) }];
  }

  private turnEnd(m: { subtype?: string; is_error?: boolean; errors?: unknown; result?: unknown; api_error?: unknown; usage?: unknown; total_cost_usd?: unknown; modelUsage?: unknown }): ChatEvent[] {
    const resetsAt = this.limitResetsAt;
    this.limitResetsAt = undefined;
    const context = this.lastContext;
    this.lastContext = undefined;
    const providerTurnId = this.lastUuid;
    this.lastUuid = undefined;
    if (this.hidden > 0) {
      this.hidden--;
      return [];
    }
    const interrupted = this.interrupting;
    if (interrupted || !this.saysLifecycle) this.steers.clear();
    const events: ChatEvent[] = [];
    if (m.is_error && !interrupted) {
      const text = failureText(m);
      if (isUsageLimit(m.api_error, typeof m.result === 'string' ? m.result : text)) {
        const resetText = resetsAt === undefined ? /\bresets\b.*$/i.exec(text)?.[0].trim() : undefined;
        events.push({ kind: 'error', text, reason: 'usage_limit', ...(resetsAt !== undefined && { resetsAt }), ...(resetText !== undefined && { resetText }) });
      } else events.push({ kind: 'error', text });
    }
    const usage: ChatUsage = {};
    for (const [key, value] of Object.entries((m.usage ?? {}) as Record<string, unknown>)) if (typeof value === 'number') usage[key] = value;
    if (this.cacheInInput && usage.input_tokens !== undefined) usage.input_tokens = Math.max(0, usage.input_tokens - (usage.cache_read_input_tokens ?? 0));
    if (typeof m.total_cost_usd === 'number') usage.total_cost_usd = m.total_cost_usd;
    if (context !== undefined) usage.context_tokens = context;
    const model = this.lastModel ?? Object.keys((m.modelUsage ?? {}) as object)[0];
    // the size of the model's window, to say how full the context is: the result lists it per model
    // (its key may not be the name the assistant messages carried, a window suffix for one: with one model in the result, that one)
    const sizes = (m.modelUsage ?? {}) as Record<string, { contextWindow?: unknown } | undefined>;
    const window = (sizes[model ?? ''] ?? (Object.keys(sizes).length === 1 ? Object.values(sizes)[0] : undefined))?.contextWindow;
    if (typeof window === 'number' && window > 0) usage.context_window = window;
    // what the results before this one of the same turn used; the cost already adds up over the conversation, and the context is the last call's
    for (const [key, value] of Object.entries(this.held?.usage ?? {})) if (['total_cost_usd', 'context_tokens', 'context_window'].includes(key)) usage[key] ??= value;
      else usage[key] = (usage[key] ?? 0) + value;
    const end: ChatEvent = { kind: 'turn_end', outcome: interrupted ? 'interrupted' : m.is_error ? 'error' : 'ok', model, usage, ...(providerTurnId !== undefined && { providerTurnId }) };
    if (this.steers.size > 0) {
      this.held = { usage, end, waiting: true };
      return events;
    }
    this.endTurn();
    return [...events, end];
  }

  private endTurn() {
    this.turning = false;
    this.interrupting = false;
    this.held = undefined;
  }

  /** Claude Code read a queued steer, or dropped it. The last one dropped after the turn's result leaves nothing to go on, so the end that was held goes out. */
  private steerMoved(m: Record<string, unknown>): ChatEvent[] {
    if (typeof m.command_uuid !== 'string') return [];
    if (m.state === 'queued') {
      const steer = this.steers.get(m.command_uuid);
      if (steer !== undefined) steer.queued = true;
      return [];
    }
    if (!this.steers.delete(m.command_uuid)) return [];
    if (this.held === undefined || !this.held.waiting) return [];
    if (m.state === 'started' || m.state === 'completed') this.held.waiting = false;
    else if (this.steers.size === 0) {
      const { end } = this.held;
      const interrupted = this.interrupting;
      this.endTurn();
      return [interrupted && end.kind === 'turn_end' ? { ...end, outcome: 'interrupted' } : end];
    }
    return [];
  }
}

/** The call that launched the subagent a message was made in: the SDK's `parent_tool_use_id` when it is a non-empty string, else none (the main agent's own). */
const parentOf = (m: Record<string, unknown>): string | undefined => (typeof m.parent_tool_use_id === 'string' && m.parent_tool_use_id !== '' ? m.parent_tool_use_id : undefined);

/** The `compact` event of a `compact_boundary`: the SDK's stream names its numbers in snake_case, Claude Code's own transcript in camelCase, and any of them can be missing. */
function compactOf(m: Record<string, any>): ChatEvent {
  const meta: Record<string, unknown> = m.compact_metadata ?? m.compactMetadata ?? {};
  const count = (snake: string, camel: string) => [meta[snake], meta[camel]].find((n): n is number => typeof n === 'number' && n >= 0);
  const [before, after, ms] = [count('pre_tokens', 'preTokens'), count('post_tokens', 'postTokens'), count('duration_ms', 'durationMs')];
  return { kind: 'compact', ...((meta.trigger === 'manual' || meta.trigger === 'auto') && { trigger: meta.trigger }), ...(before !== undefined && { before }), ...(after !== undefined && { after }), ...(ms !== undefined && { ms }) };
}

/**
 * Whether a failure is the account's usage limit and not a rate limit that Claude retries. The CLI's own `api_error` says so and is the key (internal to the CLI, so not in the SDK's types);
 * the SDK's prefixes of the limit's words are the fallback. `rate_limit` on an assistant message and a retried 429 are no signal: limits and throttles share them.
 */
const isUsageLimit = (apiError: unknown, text: string): boolean => apiError === 'usage_limit_reached' || USAGE_LIMIT_ERROR_PREFIXES.some((prefix) => text.trimStart().startsWith(prefix));

/** Why a turn failed: its errors, else the CLI's own words in `result` (a session or weekly limit says when it resets there), else a plain line. */
function failureText(m: { errors?: unknown; result?: unknown }): string {
  if (Array.isArray(m.errors) && m.errors.length > 0) return m.errors.join('\n');
  return typeof m.result === 'string' && m.result.trim() !== '' ? m.result.trim() : 'The turn failed';
}

/**
 * The account's compaction and launch arguments as the SDK's `extraArgs`, which renders `--key value` or `--key`. A launch argument that is not
 * a `--flag` with an optional value cannot be said that way and is refused; the message names its place, never its text.
 */
export function extraArgsOf({ autoCompact, idleCompaction, launchArgs = [] }: ChatLaunch): Record<string, string | null> {
  const extra: Record<string, string | null> = {};
  for (let i = 0; i < launchArgs.length; i++) {
    const token = launchArgs[i]!;
    if (token.startsWith('--') === false || token.length === 2) throw new ChatRefused('agent.launchArg.notFlag', `launchArgs entry ${i + 1} is not a --flag: a chat passes only long flags`, { entry: i + 1 });
    const [key, ...inline] = token.slice(2).split('=');
    const next = launchArgs[i + 1];
    if (inline.length > 0) extra[key!] = inline.join('=');
    else if (next !== undefined && next.startsWith('-') === false) extra[key!] = launchArgs[++i]!;
    else extra[key!] = null;
  }
  if (autoCompact !== undefined) extra.autocompact = String(autoCompact);
  if (idleCompaction !== undefined) extra.settings = JSON.stringify({ idleCompaction });
  return extra;
}

/** Messages the person typed, as the stream the SDK reads; it ends when the conversation closes. */
function inputQueue() {
  const waiting: SDKUserMessage[] = [];
  let wake: (() => void) | undefined;
  let ended = false;
  return {
    push(text: string, uuid?: ReturnType<typeof randomUUID>) {
      waiting.push({ type: 'user', message: { role: 'user', content: text }, parent_tool_use_id: null, ...(uuid !== undefined && { uuid }) });
      wake?.();
    },
    end() {
      ended = true;
      wake?.();
    },
    iterable: (async function* () {
      while (true) {
        const next = waiting.shift();
        if (next !== undefined) yield next;
        else if (ended) return;
        else await new Promise<void>((resolve) => void (wake = resolve));
      }
    })(),
  };
}

const textOf = (content: unknown): string =>
  typeof content === 'string' ? content : Array.isArray(content) ? content.map((c) => (typeof c?.text === 'string' ? c.text : '')).join('\n') : '';

/** What a tool call is about, in one string: the command, the path, the pattern, else its input as JSON. */
const argOf = (tool: string, input: unknown): string | undefined => {
  if (typeof input !== 'object' || input === null) return undefined;
  const fields = input as Record<string, unknown>;
  // by tool and not by field alone: an MCP call's `query` is one argument of many, and the row opens with all of them
  const named = tool === 'Skill' ? fields.skill : tool === 'WebSearch' ? fields.query : undefined;
  const main = [named, fields.command, fields.file_path, fields.path, fields.pattern, fields.url].find((v) => typeof v === 'string');
  return typeof main === 'string' ? main : JSON.stringify(input);
};

const questionSchema = z.object({
  question: z.string().min(1),
  header: z.string(),
  options: z.array(z.object({ label: z.string(), description: z.string(), preview: z.string().optional() })),
  multiSelect: z.boolean().default(false),
});

/** The questions of an `AskUserQuestion` call, or undefined when its input is not what the tool takes (the approval is then the generic one). */
const questionsOf = (input: unknown): ChatQuestion[] | undefined => {
  const parsed = z.array(questionSchema).min(1).safeParse((input as { questions?: unknown } | null)?.questions);
  return parsed.success ? parsed.data : undefined;
};

const labelOf = (update: PermissionUpdate): string => {
  switch (update.type) {
    case 'addRules':
      return `Always allow ${update.rules.map((r) => r.ruleContent ?? r.toolName).join(', ')}`;
    case 'addDirectories':
      return `Allow ${update.directories.join(', ')}`;
    case 'setMode':
      return `Allow and switch to ${update.mode}`;
    default:
      return 'Allow and change the permissions';
  }
};
