import { execFile, spawn } from 'node:child_process';
import { createInterface } from 'node:readline';
import { createScopedLogger } from '@ashulab/universal-logger';
import { endGroup, resolveAgentBinary } from './group.ts';
import { ChatRefused, type ChatLaunch, type ChatChoice, type ChatCommand, type ChatConversation, type ChatEvent, type ChatOption, type ChatRunner, type ChatUsage } from './runner.ts';

// The Codex adapter of the chat runner: the user's own `codex app-server`, JSON-RPC over stdio, one JSON object per
// line (docs/research/chat-spike.md). No npm dependency: the adapter spawns the binary and speaks the protocol itself.
//
// Written against codex-cli / app-server 0.153.4 and pinned to 0.169.0, whose handshake, thread and model messages were checked without a turn (docs/research/switch-and-delegate-spike.md), which Codex marks as experimental: the protocol changes with the
// version. The messages below are the ones the spike recorded; a notification this adapter does not know gives no
// event, and a server request it does not know is answered with an error so that it never holds a turn. A version other
// than this one is logged when the server says hello.
export const CODEX_APP_SERVER_VERSION = '0.169.0';

const log = createScopedLogger('sessions');

const APPROVAL_POLICIES = [
  { id: 'untrusted', label: 'Ask unless the command is known to be safe' },
  { id: 'on-request', label: 'The agent decides when to ask' },
  { id: 'never', label: 'Never ask' },
];
// `danger-full-access` is left out, as Claude's `bypassPermissions` is: Carrier does not turn it on.
const SANDBOXES = [
  { id: 'read-only', label: 'Read only' },
  { id: 'workspace-write', label: 'Write in the folder' },
];
/** A turn takes the sandbox as an object, a thread as a name. */
const SANDBOX_POLICIES: Record<string, unknown> = {
  'read-only': { type: 'readOnly', networkAccess: false },
  'workspace-write': { type: 'workspaceWrite', writableRoots: [], networkAccess: false, excludeTmpdirEnvVar: false, excludeSlashTmp: false },
};

/** The lines of one `codex app-server` process. Absent from tests, where the recording plays the server. */
export type CodexTransport = {
  pid?: number;
  write(line: string): void;
  onLine(listener: (line: string) => void): void;
  /** Called once, when the process has ended or could not be started. */
  onExit(listener: () => void): void;
};

export type CodexChatDeps = {
  /** The `codex` to run: `command` when given, else the one found on the path. Throws when there is none. */
  resolve: (command: string | undefined, env: NodeJS.ProcessEnv) => string;
  /** Whether the user is logged in to the binary. */
  loggedIn: (binary: string, env: NodeJS.ProcessEnv) => Promise<boolean>;
  /** Starts `<binary> app-server` followed by `args`, as the leader of its own process group. */
  spawn: (binary: string, options: { cwd: string; env: NodeJS.ProcessEnv; args: string[] }) => CodexTransport;
  /** How long `open` waits for the sessions MCP to say whether it started; the real Codex answers in milliseconds. Default 5000. */
  mcpWaitMs?: number;
  /** How long a usage limit waits for `account/rateLimits/read` before its error goes out with the error's own text. Default 2000. */
  limitWaitMs?: number;
};

const codexLoggedIn = (binary: string, env: NodeJS.ProcessEnv) =>
  new Promise<boolean>((done) => {
    execFile(binary, ['login', 'status'], { env, timeout: 15_000 }, (error) => done(error === null)); // what it prints is not read: it names the login
  });

const ownGroup: CodexChatDeps['spawn'] = (binary, { cwd, env, args }) => {
  const child = spawn(binary, ['app-server', ...args], { cwd, env, stdio: ['pipe', 'pipe', 'pipe'], detached: true });
  child.stderr.resume(); // drained and never read: it may say things about the login
  child.stdin.on('error', () => {}); // a write after the process ended; `onExit` reports the end
  const lines = createInterface({ input: child.stdout });
  return {
    pid: child.pid,
    write: (line) => void child.stdin.write(`${line}\n`),
    onLine: (listener) => void lines.on('line', listener),
    onExit(listener) {
      let called = false;
      const once = () => called || ((called = true), listener());
      child.once('error', once);
      child.once('close', once);
    },
  };
};

export const realCodexDeps: CodexChatDeps = { resolve: (command, env) => resolveAgentBinary('codex', command, env), loggedIn: codexLoggedIn, spawn: ownGroup };

export function codexChatRunner(deps: CodexChatDeps = realCodexDeps): ChatRunner {
  return {
    async open({ folder, resume, fork, options = {}, command, launch = {}, env, mcp, instructions, child = false }) {
      let binary: string;
      try {
        binary = deps.resolve(command, env);
      } catch {
        if (command === undefined) throw new ChatRefused('agent.notInstalled', 'Codex is not installed: there is no "codex" on the path', { agent: 'Codex' });
        throw new ChatRefused('agent.commandNotRunnable', `Codex is not installed: "${command}" cannot be run`, { agent: 'Codex', command });
      }
      if (!(await deps.loggedIn(binary, env))) throw new ChatRefused('agent.notLoggedIn', 'Codex is not logged in; run "codex login" once to log in', { agent: 'Codex' });
      const conversation = new CodexConversation(options, binary, child);
      try {
        await conversation.start(deps, { folder, env, resume, fork, launch, mcp, instructions });
      } catch (error) {
        await conversation.close();
        if (error instanceof ChatRefused) throw error; // only the fork's refusal comes out of `start`, and it logged itself where it was raised
        log.error('codex could not be started', error);
        throw resume === undefined ? new ChatRefused('agent.startFailed', 'Codex could not be started', { agent: 'Codex' }) : new ChatRefused('agent.resumeFailed', 'Codex could not resume that conversation', { agent: 'Codex' });
      }
      return conversation;
    },
  };
}

/** What follows `app-server`: the account's compaction as the `-c` pair `codex exec` takes, then its launch arguments. Empty when it sets none. */
export const argsOf = ({ autoCompact, launchArgs = [] }: ChatLaunch) => [...(autoCompact === undefined ? [] : ['-c', `model_auto_compact_token_limit=${autoCompact}`]), ...launchArgs];

/** An MCP call by the name Claude gives it, so that a transcript reads the same on either provider. */
const mcpToolName = (item: { server?: unknown; tool?: unknown }) => `mcp__${String(item.server)}__${String(item.tool)}`;

class CodexConversation implements ChatConversation {
  nativeId: string | undefined;
  private listeners: ((event: ChatEvent) => void)[] = [];
  private endListeners: (() => void)[] = [];
  private transport!: CodexTransport;
  private nextId = 1;
  private waiting = new Map<number, { resolve: (result: any) => void; reject: (error: Error) => void }>();
  /** Approvals asked and not answered: the server's request id, the result each choice answers with, and the one that stops the call. */
  private pending = new Map<string, { requestId: number; replies: Record<string, unknown>; cancel: unknown }>();
  /** The skills `skills/list` gave for the folder: what the person can invoke. */
  private skills: { name: string; description: string; shortDescription?: string; path: string }[] = [];
  private models: { model: string; displayName: string; defaultReasoningEffort?: string; supportedReasoningEfforts: { reasoningEffort: string }[] }[] = [];
  private model: string;
  private effort: string;
  private approvalPolicy: string;
  private sandbox: string;
  /** What changed since the last turn: Codex applies it from the next `turn/start`, and keeps it after. */
  private overrides: Record<string, unknown> = {};
  private turning = false;
  private turnId: string | undefined;
  private usage: ChatUsage = {};
  /** What the turn's last model call read (its `inputTokens` already holds what came from the cache): the context at the turn's end, which the sum of the calls is not. */
  private lastContext: number | undefined;
  /** The size of the model's window, which the token updates carry (`modelContextWindow`), to say how full the context is. */
  private lastContextWindow: number | undefined;
  private closing = false;
  private chosen: Record<string, string>;
  private binary: string;
  /** A child session: its approvals offer no always-allow of a command. */
  private child: boolean;
  /** The key the sessions MCP is registered under, when it was handed over. */
  private mcpServerName: string | undefined;
  mcpProblem: string | undefined;
  appServerVersion: string | undefined;
  /** Called when the sessions MCP reports that it started or failed, so `start` can stop waiting. */
  private mcpSettled = () => {};
  private limitWaitMs = 2000;
  /** The error of a usage limit seen in this turn, until it is emitted: the end of the turn waits for it. */
  private limit: Promise<void> | undefined;

  constructor(chosen: Record<string, string>, binary: string, child: boolean) {
    this.chosen = chosen;
    this.child = child;
    this.binary = binary;
    this.model = chosen.model ?? '';
    this.effort = chosen.effort ?? '';
    this.approvalPolicy = chosen.approvalPolicy ?? 'untrusted'; // every command that is not known to be safe asks, as Claude's default mode does
    this.sandbox = chosen.sandbox ?? 'workspace-write';
  }

  async start(deps: CodexChatDeps, { folder, env, resume, fork, launch, mcp, instructions }: { folder: string; env: NodeJS.ProcessEnv; resume: string | undefined; fork: { nativeId: string; turnId: string } | undefined; launch: ChatLaunch; mcp: { serverName: string; url: string; token: string; tools?: string[] } | undefined; instructions: string | undefined }) {
    this.mcpServerName = mcp?.serverName;
    const tools = mcp?.tools ?? [];
    this.limitWaitMs = deps.limitWaitMs ?? 2000;
    const settled = new Promise<void>((resolve) => (this.mcpSettled = resolve));
    this.transport = deps.spawn(this.binary, { cwd: folder, env, args: argsOf(launch) });
    this.transport.onLine((line) => this.receive(line));
    this.transport.onExit(() => this.ended());
    const hello = await this.request('initialize', { clientInfo: { name: 'carrier', title: 'Carrier', version: '0.0.0' } });
    const version = /\/(\d+\.\d+\.\d+)/.exec(String(hello?.userAgent))?.[1];
    this.appServerVersion = version;
    if (version !== CODEX_APP_SERVER_VERSION) log.warn('codex app-server is not the version this adapter was written against', { found: version, expected: CODEX_APP_SERVER_VERSION });
    this.notify('initialized');
    const params = { cwd: folder, approvalPolicy: this.approvalPolicy, sandbox: this.sandbox, ...(this.chosen.model && { model: this.chosen.model }),
      ...(instructions !== undefined && { developerInstructions: instructions }), // thread/start, thread/resume and thread/fork all take it
      // over the pipe, so that the token is in neither `argv` nor a config file
      // every tool of the sessions MCP is named under `tools` and approved, whatever the approval policy: none asks
      ...(mcp !== undefined && { config: { [`mcp_servers.${mcp.serverName}`]: { url: mcp.url, default_tools_approval_mode: 'auto', ...(tools.length > 0 && { tools: Object.fromEntries(tools.map((name) => [name, { approval_mode: 'approve' }])) }), http_headers: { Authorization: `Bearer ${mcp.token}` } } } }),
    };
    // A fork is a thread of its own at once, on disk before its first turn, and takes a turn with no `thread/resume` (docs/research/session-fork-spike.md).
    const started = fork !== undefined
      ? await this.request('thread/fork', { threadId: fork.nativeId, lastTurnId: fork.turnId, ...params }).catch((error: Error & { code?: unknown }) => {
          // `-32600` is what it refuses a turn or a thread with (docs/research/session-fork-spike.md) and is also what a malformed request gets, so the words count too;
          // `-32601` is a Codex that has no `thread/fork`. Anything else is a failed start.
          const refused = (error.code === -32600 && /turn not found|in-progress turn|no rollout found/i.test(error.message)) || error.code === -32601;
          if (refused === false) throw error;
          log.warn('codex refused to fork a thread', { error: String(error) });
          throw new ChatRefused('agent.forkFailed', 'Codex could not fork that conversation', { agent: 'Codex' });
        })
      : await this.request(resume === undefined ? 'thread/start' : 'thread/resume', resume === undefined ? params : { threadId: resume, ...params });
    this.nativeId = started.thread.id;
    // Codex says how the MCP started in a notification after thread/start, not in its reply: wait for it, a little, so that a failure is known when `open` returns.
    if (mcp !== undefined) {
      let timer: NodeJS.Timeout | undefined;
      await Promise.race([settled, new Promise<void>((resolve) => (timer = setTimeout(resolve, deps.mcpWaitMs ?? 5000)))]).finally(() => clearTimeout(timer));
    }
    this.model = this.chosen.model ?? started.model ?? '';
    this.effort = this.chosen.effort ?? started.reasoningEffort ?? '';
    if (this.chosen.effort) this.overrides.effort = this.chosen.effort; // a thread takes no effort: the first turn carries it
    this.models = (await this.request('model/list', {})).data.filter((m: { hidden?: boolean }) => !m.hidden);
    // the skills of the folder; a provider that cannot say leaves the list empty and the conversation goes on
    try {
      const listed = await this.request('skills/list', { cwds: [folder] });
      this.skills = (listed?.data ?? []).flatMap((entry: { skills?: { enabled?: boolean }[] }) => (entry.skills ?? []).filter((skill) => skill.enabled !== false)) as typeof this.skills;
    } catch (error) {
      log.warn('codex could not list its skills', { error: String(error) });
    }
  }

  get process() {
    return this.transport?.pid === undefined ? undefined : { pid: this.transport.pid, pgid: this.transport.pid, command: this.binary }; // it leads its own group (`ownGroup`)
  }

  get options(): ChatOption[] {
    const efforts = this.effortsOf(this.model);
    return [
      { id: 'approvalPolicy', label: 'Approvals', values: APPROVAL_POLICIES, current: this.approvalPolicy },
      { id: 'sandbox', label: 'Sandbox', values: SANDBOXES, current: this.sandbox },
      { id: 'model', label: 'Model', values: this.models.map((m) => ({ id: m.model, label: m.displayName, version: m.model, efforts: this.effortsOf(m.model), ...(m.defaultReasoningEffort && { defaultEffort: m.defaultReasoningEffort }) })), current: this.model },
      ...(efforts.length > 0 ? [{ id: 'effort', label: 'Reasoning effort', values: efforts.map((id) => ({ id, label: id })), current: this.effort }] : []),
    ];
  }

  private effortsOf = (model: string) => this.models.find((m) => m.model === model)?.supportedReasoningEfforts.map((e) => e.reasoningEffort) ?? [];

  get commands(): ChatCommand[] {
    return this.skills.map((skill) => ({ id: skill.path, name: skill.name, description: skill.shortDescription ?? skill.description, kind: 'skill' as const }));
  }

  send(text: string, command?: ChatCommand) {
    this.turning = true;
    this.usage = {};
    this.lastContext = undefined;
    this.lastContextWindow = undefined;
    this.turnId = undefined;
    const overrides = this.overrides;
    this.overrides = {};
    this.request('turn/start', { threadId: this.nativeId, input: this.inputOf(text, command), ...overrides }).then(
      (started) => {
        if (this.turning && this.turnId === undefined) this.turnId = started?.turn?.id;
      },
      (error) => {
        if (this.closing) return;
        log.error('codex did not start the turn', error);
        this.emit({ kind: 'error', text: 'Codex did not start the turn' }, { kind: 'turn_end', outcome: 'error', model: this.model });
        this.turning = false;
      },
    );
  }

  /** Codex takes a skill as an item of its own in the turn's input, before what the person wrote after it. */
  private inputOf(text: string, command?: ChatCommand) {
    const written = text === '' ? [] : [{ type: 'text', text, text_elements: [] }];
    return command === undefined ? written : [{ type: 'skill', name: command.name, path: command.id }, ...written];
  }

  answer(approvalId: string, choiceId: string) {
    const ask = this.pending.get(approvalId);
    if (ask === undefined) throw new ChatRefused('agent.approval.notPending', 'That approval is not pending any more');
    if (!(choiceId in ask.replies)) throw new ChatRefused('agent.approval.choiceUnknown', 'That is not one of the choices');
    this.pending.delete(approvalId);
    this.emit({ kind: 'approval_answered', approvalId, choiceId });
    this.respond(ask.requestId, ask.replies[choiceId]);
  }

  async interrupt() {
    if (!this.turning) return;
    this.denyPending();
    for (let waited = 0; this.turnId === undefined && this.turning && waited < 2_000; waited += 50) await new Promise((resolve) => setTimeout(resolve, 50));
    if (this.turnId !== undefined && this.turning) await this.request('turn/interrupt', { threadId: this.nativeId, turnId: this.turnId });
    // The turn ends at its `turn/completed`; wait for it, so the host never sees the next turn start before this one's end.
    for (let waited = 0; this.turning && waited < 5_000; waited += 50) await new Promise((resolve) => setTimeout(resolve, 50));
  }

  async setOption(id: string, value: string) {
    const option = this.options.find((o) => o.id === id);
    if (option === undefined) throw new ChatRefused('agent.option.unknown', `There is no option "${id}"`, { option: id });
    if (!option.values.some((v) => v.id === value)) throw new ChatRefused('agent.option.valueUnknown', `"${value}" is not a value of ${id}`, { value, option: id });
    const events: ChatEvent[] = [{ kind: 'option', id, value }];
    if (id === 'model') {
      this.model = value;
      this.overrides.model = value;
      // A level the new model does not list cannot stay.
      const efforts = this.effortsOf(value);
      if (efforts.length > 0 && !efforts.includes(this.effort)) {
        this.effort = this.models.find((m) => m.model === value)?.defaultReasoningEffort ?? efforts[0]!;
        this.overrides.effort = this.effort;
        events.push({ kind: 'option', id: 'effort', value: this.effort });
      }
    } else if (id === 'effort') {
      this.effort = value;
      this.overrides.effort = value;
    } else if (id === 'approvalPolicy') {
      this.approvalPolicy = value;
      this.overrides.approvalPolicy = value;
    } else {
      this.sandbox = value;
      this.overrides.sandboxPolicy = SANDBOX_POLICIES[value];
    }
    this.emit(...events);
  }

  async close() {
    if (this.closing) return;
    this.closing = true;
    this.denyPending();
    this.rejectWaiting();
    if (this.transport?.pid !== undefined) await endGroup(this.transport.pid);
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

  private denyPending() {
    for (const ask of this.pending.values()) this.respond(ask.requestId, ask.cancel);
    this.pending.clear();
  }

  private rejectWaiting() {
    for (const call of this.waiting.values()) call.reject(new Error('The Codex process ended'));
    this.waiting.clear();
  }

  private ended() {
    this.rejectWaiting();
    if (this.closing) return;
    // The process ended on its own: that is the end of the turn that was running.
    this.emit({ kind: 'error', text: 'The Codex process ended' });
    if (this.turning) this.emit({ kind: 'turn_end', outcome: 'error', model: this.model });
    this.turning = false;
    for (const listener of this.endListeners) listener();
  }

  private request(method: string, params: unknown) {
    const id = this.nextId++;
    return new Promise<any>((resolve, reject) => {
      this.waiting.set(id, { resolve, reject });
      this.transport.write(JSON.stringify({ id, method, params }));
    });
  }

  private notify(method: string) {
    this.transport.write(JSON.stringify({ method }));
  }

  private respond(id: number, result: unknown) {
    this.transport.write(JSON.stringify({ id, result }));
  }

  /** One line from the server. Never throws: a line it cannot read or does not know gives no event. */
  private receive(line: string) {
    try {
      const m = JSON.parse(line) as { id?: number; method?: unknown; params?: any; result?: unknown; error?: { code?: unknown; message?: unknown } };
      if (typeof m.method === 'string' && m.id !== undefined) this.serverRequest(m.id, m.method, m.params);
      else if (typeof m.method === 'string') {
        const events = this.translate(m.method, m.params);
        if (Array.isArray(events)) this.emit(...events);
        else events.then((late) => this.emit(...late), (error) => log.error('a codex message could not be handled', error));
      }
      else if (m.id !== undefined) {
        const call = this.waiting.get(m.id);
        this.waiting.delete(m.id);
        if (m.error === undefined) call?.resolve(m.result);
        else call?.reject(Object.assign(new Error(`codex answered with an error: ${String(m.error?.message)}`), { code: m.error?.code }));
      }
    } catch (error) {
      log.error('a codex message could not be handled', error);
    }
  }

  private serverRequest(requestId: number, method: string, params: any) {
    if (method !== 'item/commandExecution/requestApproval') {
      // A request left unanswered holds the turn: say the method is not there.
      log.warn('codex asked for something this adapter does not handle', { method });
      this.transport.write(JSON.stringify({ id: requestId, error: { code: -32601, message: `Method not supported: ${method}` } }));
      return;
    }
    const listed: unknown[] = Array.isArray(params?.availableDecisions) ? params.availableDecisions : [];
    const amendment = listed.find((d) => typeof d === 'object' && d !== null && 'acceptWithExecpolicyAmendment' in d);
    const replies: Record<string, unknown> = { accept: { decision: 'accept' }, decline: { decision: 'decline' } }; // `decline` is not listed and works
    const choices: ChatChoice[] = [
      { id: 'accept', label: 'Allow', allow: true },
      { id: 'decline', label: 'Deny', allow: false },
    ];
    if (amendment !== undefined && !this.child) {
      replies.amend = { decision: amendment };
      choices.push({ id: 'amend', label: `Always allow ${Array.isArray(params.proposedExecpolicyAmendment) ? params.proposedExecpolicyAmendment.join(' ') : 'this command'}`, allow: true });
    }
    if (listed.includes('cancel')) {
      replies.cancel = { decision: 'cancel' };
      choices.push({ id: 'cancel', label: 'Deny and stop the turn', allow: false });
    }
    const approvalId = String(requestId);
    this.pending.set(approvalId, { requestId, replies, cancel: { decision: 'cancel' } });
    this.emit({ kind: 'approval', approvalId, tool: 'command', arg: typeof params?.command === 'string' ? params.command : undefined, choices });
  }

  private translate(method: string, params: any): ChatEvent[] | Promise<ChatEvent[]> {
    // A subagent is a thread of its own and its notifications come down the same pipe: only this conversation's thread is the turn (one with no threadId is not about a thread).
    if (typeof params?.threadId === 'string' && this.nativeId !== undefined && params.threadId !== this.nativeId) return [];
    switch (method) {
      case 'error':
        // A limit Codex does not retry: its reset has to be asked for, so the error goes out when that answers.
        if (params?.willRetry === false && isUsageLimit(params?.error)) this.limit ??= this.announceLimit(params.error.message);
        return [];
      case 'turn/started':
        if (typeof params?.turn?.id === 'string') this.turnId = params.turn.id;
        return [];
      case 'serverRequest/resolved':
        this.pending.delete(String(params?.requestId)); // answered elsewhere, or by the end of the turn
        return [];
      case 'item/agentMessage/delta':
        return typeof params?.delta === 'string' && params.delta !== '' ? [{ kind: 'delta', text: params.delta }] : [];
      case 'mcpServer/startupStatus/updated':
        if (this.mcpServerName !== undefined && params?.name === this.mcpServerName && (params.status === 'failed' || params.status === 'ready' || params.status === 'cancelled')) {
          if (params.status !== 'ready') this.mcpProblem = typeof params.error === 'string' && params.error !== '' ? params.error : params.status === 'failed' ? 'it failed to start' : 'its start was cancelled';
          this.mcpSettled();
        }
        return [];
      case 'item/started': {
        const item = params?.item;
        if (item?.type === 'mcpToolCall' && typeof item.id === 'string') return [{ kind: 'tool_start', callId: item.id, tool: mcpToolName(item), ...(item.arguments !== undefined && { arg: JSON.stringify(item.arguments) }) }];
        return item?.type === 'commandExecution' && typeof item.id === 'string' ? [{ kind: 'tool_start', callId: item.id, tool: 'command', arg: typeof item.command === 'string' ? item.command : undefined }] : [];
      }
      case 'item/completed': {
        const item = params?.item;
        if (item?.type === 'reasoning') {
          // what the provider shows of its thinking: the summary, else the raw content
          const parts = [item.summary, item.content].map((p) => (Array.isArray(p) ? p.filter((t) => typeof t === 'string' && t.trim() !== '') : []));
          const text = (parts[0]!.length > 0 ? parts[0]! : parts[1]!).join('\n\n');
          return text === '' ? [] : [{ kind: 'reasoning', text }];
        }
        if (item?.type === 'agentMessage' && typeof item.text === 'string' && item.text !== '') return [{ kind: 'assistant', text: item.text }];
        if (item?.type === 'mcpToolCall' && typeof item.id === 'string') {
          const texts: unknown[] = Array.isArray(item.result?.content) ? item.result.content.map((c: { text?: unknown }) => c?.text) : [];
          const output = texts.filter((t): t is string => typeof t === 'string' && t !== '').join('\n');
          return [{ kind: 'tool_end', callId: item.id, tool: mcpToolName(item), ...(output !== '' && { output: output.split('\n') }), status: item.status === 'completed' && !item.error ? 'ok' : 'err' }];
        }
        if (item?.type !== 'commandExecution' || typeof item.id !== 'string') return [];
        return [{ kind: 'tool_end', callId: item.id, tool: 'command', ...(typeof item.aggregatedOutput === 'string' && { output: item.aggregatedOutput.split('\n') }), status: item.status === 'completed' && item.exitCode === 0 ? 'ok' : 'err' }];
      }
      case 'thread/tokenUsage/updated':
        // One update per model call: the turn's usage is what its calls added up to.
        for (const [key, value] of Object.entries((params?.tokenUsage?.last ?? {}) as Record<string, unknown>)) if (typeof value === 'number') this.usage[key] = (this.usage[key] ?? 0) + value;
        if (typeof params?.tokenUsage?.last?.inputTokens === 'number') this.lastContext = params.tokenUsage.last.inputTokens;
        if (typeof params?.tokenUsage?.modelContextWindow === 'number' && params.tokenUsage.modelContextWindow > 0) this.lastContextWindow = params.tokenUsage.modelContextWindow;
        return [];
      case 'turn/completed': {
        if (this.limit === undefined && isUsageLimit(params?.turn?.error)) this.limit = this.announceLimit(params.turn.error.message);
        if (this.limit === undefined) return this.turnEnd(params?.turn);
        const announced = this.limit;
        return announced.then(() => {
          this.limit = undefined;
          if (!this.turning) return []; // the process ended during the wait, and `ended` already closed the turn
          return this.turnEnd(params?.turn, true);
        });
      }
      default:
        return [];
    }
  }

  /** The `error` of a usage limit, with the reset of the window that is full and resets last, else the error's own words for it. */
  private async announceLimit(message: unknown) {
    const text = typeof message === 'string' && message !== '' ? message : 'The usage limit was reached';
    const resetsAt = await this.limitResetsAt();
    if (!this.turning) return; // the process ended during the wait, and `ended` already closed the turn
    const resetText = resetsAt === undefined ? /\btry again at\b.*$/i.exec(text)?.[0].replace(/\.$/, '') : undefined;
    this.emit({ kind: 'error', text, reason: 'usage_limit', ...(resetsAt !== undefined && { resetsAt }), ...(resetText !== undefined && { resetText }) });
  }

  /** Milliseconds since the epoch, from `account/rateLimits/read`; nothing when no window is full, the read fails or it takes longer than `limitWaitMs`. */
  private async limitResetsAt(): Promise<number | undefined> {
    let timer: NodeJS.Timeout | undefined;
    try {
      const read = await Promise.race([this.request('account/rateLimits/read', undefined), new Promise<void>((resolve) => (timer = setTimeout(resolve, this.limitWaitMs)))]);
      const snapshots = [read?.rateLimits, ...Object.values((read?.rateLimitsByLimitId ?? {}) as Record<string, unknown>)] as ({ primary?: Window | null; secondary?: Window | null } | null | undefined)[];
      const resets = snapshots.flatMap((snapshot) => [snapshot?.primary, snapshot?.secondary]).flatMap((w) => (typeof w?.usedPercent === 'number' && w.usedPercent >= 100 && typeof w.resetsAt === 'number' ? [w.resetsAt] : []));
      return resets.length === 0 ? undefined : Math.max(...resets) * 1000; // the account is limited until the last full window resets
    } catch (error) {
      log.warn('codex did not give its rate limits', { error: String(error) });
      return undefined;
    } finally {
      clearTimeout(timer);
    }
  }

  private turnEnd(turn: { id?: unknown; status?: unknown; error?: { message?: unknown } } | undefined, limitAnnounced = false): ChatEvent[] {
    const providerTurnId = typeof turn?.id === 'string' ? turn.id : this.turnId;
    const outcome = turn?.status === 'completed' ? 'ok' : turn?.status === 'interrupted' ? 'interrupted' : 'error';
    const usage = this.usage;
    if (this.lastContext !== undefined) usage.contextTokens = this.lastContext;
    if (this.lastContextWindow !== undefined) usage.contextWindow = this.lastContextWindow;
    this.lastContext = undefined;
    this.lastContextWindow = undefined;
    this.turning = false;
    this.turnId = undefined;
    this.usage = {};
    const events: ChatEvent[] = [];
    if (outcome === 'error' && !limitAnnounced) events.push({ kind: 'error', text: typeof turn?.error?.message === 'string' ? turn.error.message : 'The turn failed' });
    events.push({ kind: 'turn_end', outcome, model: this.model, usage, ...(providerTurnId !== undefined && { providerTurnId }) });
    return events;
  }
}

type Window = { usedPercent?: unknown; resetsAt?: unknown };

/** The `codexErrorInfo` of an account that ran out. A rate limit Codex retries is `rateLimitExceeded`, or a 429 in `responseTooManyFailedAttempts`: neither is this. */
const isUsageLimit = (error: { codexErrorInfo?: unknown } | null | undefined) => error?.codexErrorInfo === 'usageLimitExceeded';
