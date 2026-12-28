import { execFile, spawn } from 'node:child_process';
import { createInterface } from 'node:readline';
import { createScopedLogger } from '@ashulab/universal-logger';
import { staysInside } from './access.ts';
import { endGroup, resolveAgentBinary } from './group.ts';
import { ChatRefused, type ChatLaunch, type ChatChoice, type ChatCommand, type ChatConversation, type ChatEvent, type ChatOption, type ChatRunner, type ChatQuestion, type ChatUsage, type BackgroundTask } from './runner.ts';

// The Codex adapter of the chat runner: the user's own `codex app-server`, JSON-RPC over stdio, one JSON object per
// line (docs/research/chat-spike.md). No npm dependency: the adapter spawns the binary and speaks the protocol itself.
//
// Written against codex-cli / app-server 0.153.4 and pinned to 0.175.0, whose handshake, thread and model messages were checked without a turn (docs/research/switch-and-delegate-spike.md), and whose subagent and background terminal messages
// were read from the schema `codex app-server generate-json-schema --experimental` writes. Codex marks the protocol as experimental: it changes with the
// version. The messages below are the ones the spike recorded; a notification this adapter does not know gives no
// event, and a server request it does not know is answered with an error so that it never holds a turn. A version other
// than this one is logged when the server says hello.
export const CODEX_APP_SERVER_VERSION = '0.175.0';

const log = createScopedLogger('sessions');

/** The steps of the access scale (`access.ts`) as Codex's two settings. `untrusted` asks for every command not known to be safe and every edit; in `acceptEdits` Carrier answers the edits inside the folder. */
const ACCESS_STEPS: Record<string, { label: string; approvalPolicy: string; sandbox: string }> = {
  plan: { label: 'Read only', approvalPolicy: 'untrusted', sandbox: 'read-only' },
  default: { label: 'Ask before each change', approvalPolicy: 'untrusted', sandbox: 'workspace-write' },
  acceptEdits: { label: 'Accept edits', approvalPolicy: 'untrusted', sandbox: 'workspace-write' },
  auto: { label: 'The agent decides when to ask', approvalPolicy: 'on-request', sandbox: 'workspace-write' },
  free: { label: 'Free', approvalPolicy: 'never', sandbox: 'danger-full-access' },
};
/** A turn takes the sandbox as an object, a thread as a name. */
const SANDBOX_POLICIES: Record<string, unknown> = {
  'read-only': { type: 'readOnly', networkAccess: false },
  'workspace-write': { type: 'workspaceWrite', writableRoots: [], networkAccess: false, excludeTmpdirEnvVar: false, excludeSlashTmp: false },
  'danger-full-access': { type: 'dangerFullAccess' },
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

/** A subagent: a thread of its own that the main thread's `spawnAgent` call started. Its id is the task's. */
type Agent = { callId: string; taskId: string; /** The subagent's own call that launched this one, when it is a subagent's. */ parentCallId?: string; parentTaskId?: string; text: string; agentType?: string; turnId?: string; ended: boolean; tools: number; tokens: number; startedAt: number; /** What it last said: what it returned when its turn completes. */ last?: string };
/** A command that holds a terminal after its turn ended, as `thread/backgroundTerminals/list` says. Its id is the task's. */
type Terminal = { processId: string; itemId: string; threadId: string; command: string; startedAt: number };
type OpenCommand = { threadId: string; command: string; startedAt: number };

/** What `thread/started` says of a thread that a `spawnAgent` call may name later. */
type ThreadMeta = { nickname?: string; role?: string };

const text = (value: unknown) => (typeof value === 'string' && value !== '' ? value : undefined);
/** The first line of what a subagent was launched with, short enough to be a title. */
const titleOf = (prompt: unknown) => (text(prompt)?.split('\n').find((line) => line.trim() !== '')?.trim().slice(0, 120) ?? 'Subagent');
/** What a form of an MCP elicitation is filled with to allow what it asks once: the option that says so, a `false` for a field that would make the answer last, a field's default. Nothing when a required field is left empty. */
const elicitedContent = (schema: { properties?: Record<string, any>; required?: unknown } | undefined): Record<string, unknown> | undefined => {
  const content: Record<string, unknown> = {};
  for (const [key, field] of Object.entries(schema?.properties ?? {})) {
    const options: string[] = Array.isArray(field?.enum) ? field.enum : Array.isArray(field?.oneOf) ? field.oneOf.flatMap((o: { const?: unknown }) => (typeof o?.const === 'string' ? [o.const] : [])) : [];
    const once = options.find((option) => /^(once|accept|approve|allow)\b/i.test(option) && !/session|always/i.test(option));
    if (once !== undefined) content[key] = once;
    else if (field?.type === 'boolean' && /persist|always|remember/i.test(key)) content[key] = false;
    else if (field?.default !== undefined && field.default !== null) content[key] = field.default;
  }
  return (Array.isArray(schema?.required) ? schema.required : []).every((key) => key in content) ? content : undefined;
};

/** What a permissions request asks for, in a line: its reason, then what it names. */
const permissionsText = (params: { reason?: unknown; permissions?: { fileSystem?: { read?: unknown; write?: unknown; entries?: unknown } | null; network?: { enabled?: unknown } | null } }) => {
  const asked = [
    ...(params?.permissions?.network?.enabled === true ? ['network access'] : []),
    ...(Array.isArray(params?.permissions?.fileSystem?.write) && params.permissions.fileSystem.write.length > 0 ? [`write ${params.permissions.fileSystem.write.join(', ')}`] : []),
    ...(Array.isArray(params?.permissions?.fileSystem?.read) && params.permissions.fileSystem.read.length > 0 ? [`read ${params.permissions.fileSystem.read.join(', ')}`] : []),
  ];
  return [text(params?.reason), asked.join('; ')].filter((part) => part !== undefined && part !== '').join(': ') || undefined;
};

/** The lines of a change as the app reads an edit: signs and hunk headers. A file added or deleted is all of its text with one sign. */
const diffLines = (change: { kind?: { type?: unknown }; diff?: unknown }) => {
  const diff = typeof change.diff === 'string' ? change.diff.replace(/\n$/, '') : '';
  if (diff === '') return [];
  const sign = change.kind?.type === 'add' ? '+' : change.kind?.type === 'delete' ? '-' : '';
  return diff.split('\n').map((line) => `${sign}${line}`);
};

/** What a web search found, a line for each result: its title and where it is from. */
const searchLines = (item: { results?: unknown }) =>
  (Array.isArray(item.results) ? item.results : []).flatMap((r: { title?: unknown; domain?: unknown }) => (typeof r?.title === 'string' && r.title !== '' ? [typeof r.domain === 'string' && r.domain !== '' ? `${r.title} (${r.domain})` : r.title] : []));

/** The events of a subagent a thread may send before its `spawnAgent` call completes: kept, bounded, until the call names the thread. */
const EARLY_THREADS = 16;
const EARLY_EVENTS = 200;

class CodexConversation implements ChatConversation {
  nativeId: string | undefined;
  private listeners: ((event: ChatEvent) => void)[] = [];
  private endListeners: (() => void)[] = [];
  private transport!: CodexTransport;
  private nextId = 1;
  private waiting = new Map<number, { resolve: (result: any) => void; reject: (error: Error) => void }>();
  /** Approvals asked and not answered: the server's request id, the result each choice answers with, and the one that stops the call. */
  private pending = new Map<string, { requestId: number; replies: Record<string, unknown>; cancel: unknown; /** Set for the agent's questions: the id Codex gave each, by its text, so that the person's answers can be put back under it. */ questions?: { id: string; question: string }[] }>();
  /** The skills `skills/list` gave for the folder: what the person can invoke. */
  private skills: { name: string; description: string; shortDescription?: string; path: string }[] = [];
  private models: { model: string; displayName: string; defaultReasoningEffort?: string; supportedReasoningEfforts: { reasoningEffort: string }[] }[] = [];
  private model: string;
  private effort: string;
  private access: string;
  private folder = '';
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
  private dead = false;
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
  /** The subagents of this conversation by their thread id. A thread that is not the conversation's or one of these is not ours. */
  private agents = new Map<string, Agent>();
  private threads = new Map<string, ThreadMeta>();
  /** What threads not yet known as subagents sent: a child may start its turn before the call that spawned it completes. */
  private early = new Map<string, { method: string; params: any }[]>();
  /** Threads a message reached before this conversation knew them: what launches each as a subagent once it takes a turn. */
  private reached = new Map<string, () => ChatEvent[]>();
  private openCommands = new Map<string, OpenCommand>(); // by the command item's id
  private terminals = new Map<string, Terminal>(); // by process id
  /** The file changes whose `tool_start` went out, by item id: a `fileChange` item has the changes at its start only when Codex knows them by then. */
  private fileCalls = new Set<string>();
  /** The files each `fileChange` item changes, for the approval that names only the item. */
  private filePaths = new Map<string, unknown[]>();
  /** When each compaction item started, by item id. */
  private compactions = new Map<string, number>();
  /** The last `background` event's tasks, as JSON: the same set is not said twice. */
  private lastBackground = '[]';

  constructor(chosen: Record<string, string>, binary: string, child: boolean) {
    this.chosen = chosen;
    this.child = child;
    this.binary = binary;
    this.model = chosen.model ?? '';
    this.effort = chosen.effort ?? '';
    this.access = chosen.permissionMode ?? 'default';
    if (!(this.access in ACCESS_STEPS)) throw new ChatRefused('agent.option.valueUnknown', `"${this.access}" is not a value of permissionMode`, { value: this.access, option: 'permissionMode' });
  }

  async start(deps: CodexChatDeps, { folder, env, resume, fork, launch, mcp, instructions }: { folder: string; env: NodeJS.ProcessEnv; resume: string | undefined; fork: { nativeId: string; turnId: string } | undefined; launch: ChatLaunch; mcp: { serverName: string; url: string; token: string; tools?: string[] } | undefined; instructions: string | undefined }) {
    this.folder = folder;
    this.mcpServerName = mcp?.serverName;
    const { approvalPolicy, sandbox } = ACCESS_STEPS[this.access]!;
    const tools = mcp?.tools ?? [];
    this.limitWaitMs = deps.limitWaitMs ?? 2000;
    const settled = new Promise<void>((resolve) => (this.mcpSettled = resolve));
    this.transport = deps.spawn(this.binary, { cwd: folder, env, args: argsOf(launch) });
    this.transport.onLine((line) => this.receive(line));
    this.transport.onExit(() => this.ended());
    // `experimentalApi`: the `thread/backgroundTerminals/*` requests are experimental, and the stable protocol refuses them.
    const hello = await this.request('initialize', { clientInfo: { name: 'carrier', title: 'Carrier', version: '0.0.0' }, capabilities: { experimentalApi: true } });
    const version = /\/(\d+\.\d+\.\d+)/.exec(String(hello?.userAgent))?.[1];
    this.appServerVersion = version;
    if (version !== CODEX_APP_SERVER_VERSION) log.warn('codex app-server is not the version this adapter was written against', { found: version, expected: CODEX_APP_SERVER_VERSION });
    this.notify('initialized');
    const params = { cwd: folder, approvalPolicy, sandbox, ...(this.chosen.model && { model: this.chosen.model }),
      ...(instructions !== undefined && { developerInstructions: await this.afterOwnInstructions(folder, instructions) }), // thread/start, thread/resume and thread/fork all take it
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

  /** `developerInstructions` replaces the `developer_instructions` of the person's config, so theirs go first in what is sent. */
  private async afterOwnInstructions(folder: string, instructions: string): Promise<string> {
    try {
      const own = (await this.request('config/read', { includeLayers: false, cwd: folder }))?.config?.developer_instructions;
      return typeof own === 'string' && own !== '' ? `${own}\n\n${instructions}` : instructions;
    } catch (error) {
      log.warn('codex could not read its config: developer_instructions of the person, if any, are replaced', { error: String(error) });
      return instructions;
    }
  }

  get process() {
    return this.transport?.pid === undefined ? undefined : { pid: this.transport.pid, pgid: this.transport.pid, command: this.binary }; // it leads its own group (`ownGroup`)
  }

  get options(): ChatOption[] {
    const efforts = this.effortsOf(this.model);
    return [
      { id: 'permissionMode', label: 'Permission mode', values: Object.entries(ACCESS_STEPS).map(([id, { label }]) => ({ id, label })), current: this.access },
      { id: 'model', label: 'Model', values: this.models.map((m) => ({ id: m.model, label: m.displayName, version: m.model, efforts: this.effortsOf(m.model), ...(m.defaultReasoningEffort && { defaultEffort: m.defaultReasoningEffort }) })), current: this.model },
      ...(efforts.length > 0 ? [{ id: 'effort', label: 'Reasoning effort', values: efforts.map((id) => ({ id, label: id })), current: this.effort }] : []),
    ];
  }

  private effortsOf = (model: string) => this.models.find((m) => m.model === model)?.supportedReasoningEfforts.map((e) => e.reasoningEffort) ?? [];

  get commands(): ChatCommand[] {
    return this.skills.map((skill) => ({ id: skill.path, name: skill.name, description: skill.shortDescription ?? skill.description, kind: 'skill' as const }));
  }

  send(text: string, command?: ChatCommand) {
    this.startTurn(this.inputOf(text, command));
  }

  async steer(text: string) {
    const input = this.inputOf(text);
    for (let waited = 0; this.turnId === undefined && this.turning && !this.closing && !this.dead && waited < 2_000; waited += 50) await new Promise((resolve) => setTimeout(resolve, 50));
    if (this.closing || this.dead) throw new Error('The Codex process ended');
    const refused = () => new ChatRefused('session.notSteerable', 'This turn cannot be steered right now');
    let expected = this.turnId;
    for (let tries = 0; this.turning; tries++) {
      if (expected === undefined) throw refused(); // a turn Codex has not named yet: never a second one beside it
      try {
        const steered = await this.request('turn/steer', { threadId: this.nativeId, expectedTurnId: expected, input });
        if (typeof steered?.turnId === 'string' && this.turning) this.turnId = steered.turnId;
        return;
      } catch (error) {
        if (this.closing || this.dead) throw error;
        if (isNotSteerable(error)) throw refused();
        if (!this.turning) break;
        const active = activeTurnOf(error);
        if (active !== undefined && active !== expected && tries === 0) {
          expected = active; // another turn runs than the one this adapter knew: the steer is for that one
          continue;
        }
        if (active === undefined && !isStaleSteer(error)) throw error;
        // Codex has closed the turn and its `turn/completed` is on its way (a usage limit holds it up to `limitWaitMs`): the next turn starts after it, or that end would close the new one
        for (let waited = 0; this.turning && !this.closing && !this.dead && waited < this.limitWaitMs + 1_000; waited += 50) await new Promise((resolve) => setTimeout(resolve, 50));
        if (this.closing || this.dead) throw error;
        if (this.turning) throw refused();
      }
    }
    this.emit({ kind: 'turn_start' });
    this.startTurn(input);
  }

  private startTurn(input: unknown[]) {
    this.turning = true;
    this.usage = {};
    this.lastContext = undefined;
    this.lastContextWindow = undefined;
    this.turnId = undefined;
    const overrides = this.overrides;
    this.overrides = {};
    this.request('turn/start', { threadId: this.nativeId, input, ...overrides }).then(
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

  /**
   * Codex does not wake an agent whose turn ended when what it started in the background ends: the result would sit unread until the person wrote. The adapter opens the turn,
   * as Claude's SDK does, with the result as its input (T3 Code does the same). Never while a turn is running, which Codex tells natively, and never after the person stopped it.
   */
  private wake(text: string) {
    if (this.turning || this.closing || this.nativeId === undefined) return;
    this.emit({ kind: 'turn_start' });
    this.startTurn([{ type: 'text', text, text_elements: [] }]);
  }

  /** Codex takes a skill as an item of its own in the turn's input, before what the person wrote after it. */
  private inputOf(text: string, command?: ChatCommand) {
    const written = text === '' ? [] : [{ type: 'text', text, text_elements: [] }];
    return command === undefined ? written : [{ type: 'skill', name: command.name, path: command.id }, ...written];
  }

  answer(approvalId: string, choiceId: string, answers?: Record<string, string>) {
    const ask = this.pending.get(approvalId);
    if (ask === undefined) throw new ChatRefused('agent.approval.notPending', 'That approval is not pending any more');
    if (!(choiceId in ask.replies)) throw new ChatRefused('agent.approval.choiceUnknown', 'That is not one of the choices');
    // the questions' answers go back under the id each question came with
    if (ask.questions !== undefined && choiceId === 'allow' && answers === undefined) throw new ChatRefused('agent.approval.answersNeeded', 'The questions need their answers');
    const reply = ask.questions !== undefined && choiceId === 'allow' ? { answers: Object.fromEntries(ask.questions.map(({ id, question }) => [id, { answers: [answers?.[question] ?? ''] }])) } : ask.replies[choiceId];
    this.pending.delete(approvalId);
    this.emit({ kind: 'approval_answered', approvalId, choiceId, ...(answers !== undefined && { answers }) });
    this.respond(ask.requestId, reply);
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
    } else {
      const { approvalPolicy, sandbox } = ACCESS_STEPS[value]!;
      this.access = value;
      this.overrides.approvalPolicy = approvalPolicy;
      this.overrides.sandboxPolicy = SANDBOX_POLICIES[sandbox];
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
    this.dead = true;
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
      const m = JSON.parse(line) as { id?: number; method?: unknown; params?: any; result?: unknown; error?: { code?: unknown; message?: unknown; data?: unknown; codexErrorInfo?: unknown } };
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
        else call?.reject(Object.assign(new Error(`codex answered with an error: ${String(m.error?.message)}`), { code: m.error?.code, ...(m.error?.data !== undefined && { data: m.error.data }), ...(m.error?.codexErrorInfo !== undefined && { codexErrorInfo: m.error.codexErrorInfo }) }));
      }
    } catch (error) {
      log.error('a codex message could not be handled', error);
    }
  }

  private serverRequest(requestId: number, method: string, params: any) {
    const approvalId = String(requestId);
    const ask = (reply: Omit<NonNullable<ReturnType<typeof this.pending.get>>, 'requestId'>, event: Omit<Extract<ChatEvent, { kind: 'approval' }>, 'kind' | 'approvalId'>) => {
      this.pending.set(approvalId, { requestId, ...reply });
      this.emit({ kind: 'approval', approvalId, ...event });
    };
    if (method === 'item/commandExecution/requestApproval') {
      const listed: unknown[] = Array.isArray(params?.availableDecisions) ? params.availableDecisions : [];
      const amendment = listed.find((d) => typeof d === 'object' && d !== null && 'acceptWithExecpolicyAmendment' in d);
      const replies: Record<string, unknown> = { accept: { decision: 'accept' }, decline: { decision: 'decline' } }; // `decline` is not listed and works
      const choices: ChatChoice[] = [
        { id: 'accept', label: 'Allow', allow: true },
        { id: 'decline', label: 'Deny', allow: false },
      ];
      if (amendment !== undefined && !this.child) {
        replies.amend = { decision: amendment };
        choices.push({ id: 'amend', label: `Always allow ${Array.isArray(params.proposedExecpolicyAmendment) ? params.proposedExecpolicyAmendment.join(' ') : 'this command'}`, allow: true, lasts: true });
      }
      if (listed.includes('cancel')) {
        replies.cancel = { decision: 'cancel' };
        choices.push({ id: 'cancel', label: 'Deny and stop the turn', allow: false });
      }
      // a command that reaches for the network says where
      const network = text(params?.networkApprovalContext?.host) === undefined ? '' : ` (network: ${[text(params.networkApprovalContext.protocol), params.networkApprovalContext.host].filter((part) => part !== undefined).join(' ')})`;
      ask({ replies, cancel: { decision: 'cancel' } }, { tool: 'command', arg: typeof params?.command === 'string' ? `${params.command}${network}` : undefined, choices });
    } else if (method === 'item/fileChange/requestApproval') {
      const paths = this.filePaths.get(String(params?.itemId)) ?? [];
      // `grantRoot` asks for a whole folder more, not for this change
      if (this.access === 'acceptEdits' && params?.grantRoot == null && staysInside(this.folder, paths)) return this.respond(requestId, { decision: 'accept' });
      // the decisions are the same for every request (no list comes with it); a child is not offered the session-wide one, which raises what it may do
      const replies: Record<string, unknown> = { accept: { decision: 'accept' }, decline: { decision: 'decline' }, cancel: { decision: 'cancel' } };
      const choices: ChatChoice[] = [
        { id: 'accept', label: 'Allow', allow: true },
        { id: 'decline', label: 'Deny', allow: false },
      ];
      if (!this.child) {
        replies.session = { decision: 'acceptForSession' };
        choices.push({ id: 'session', label: 'Allow changes to these files for the session', allow: true, lasts: true });
      }
      choices.push({ id: 'cancel', label: 'Deny and stop the turn', allow: false });
      ask({ replies, cancel: { decision: 'cancel' } }, { tool: 'apply_patch', arg: text(params?.reason) ?? text(paths.join(', ')), choices });
    } else if (method === 'item/permissions/requestApproval') {
      // Codex asks for more than its sandbox gives (a folder to write to, the network): what it names is what is granted, for the turn, or for the session
      const granted = { fileSystem: params?.permissions?.fileSystem ?? null, network: params?.permissions?.network ?? null };
      const replies: Record<string, unknown> = { allow: { permissions: granted, scope: 'turn' }, deny: { permissions: {}, scope: 'turn' } };
      const choices: ChatChoice[] = [
        { id: 'allow', label: 'Allow', allow: true },
        { id: 'deny', label: 'Deny', allow: false },
      ];
      if (!this.child) {
        replies.session = { permissions: granted, scope: 'session' };
        choices.push({ id: 'session', label: 'Allow for the session', allow: true, lasts: true });
      }
      ask({ replies, cancel: replies.deny }, { tool: 'permissions', arg: permissionsText(params), choices });
    } else if (method === 'item/tool/requestUserInput' && Array.isArray(params?.questions) && params.questions.length > 0) {
      const asked = (params.questions as { id?: unknown; header?: unknown; question?: unknown; options?: { label?: unknown; description?: unknown }[] | null }[]).filter((q) => typeof q?.id === 'string' && typeof q.question === 'string');
      // a question with no options is answered in the person's own words; the answers go back as Codex's ids
      const questions: ChatQuestion[] = asked.map((q) => ({ question: q.question as string, header: typeof q.header === 'string' ? q.header : '', options: (q.options ?? []).map((o) => ({ label: String(o.label), description: typeof o.description === 'string' ? o.description : '' })), multiSelect: false }));
      ask({ replies: { allow: {}, deny: { answers: {} } }, cancel: { answers: {} }, questions: asked.map((q) => ({ id: q.id as string, question: q.question as string })) }, { tool: 'AskUserQuestion', choices: [{ id: 'allow', label: 'Send answers', allow: true }, { id: 'deny', label: 'Skip', allow: false }], questions });
    } else if (method === 'mcpServer/elicitation/request' && params?.serverName !== this.mcpServerName) {
      // Another MCP server asking before it does something (Codex puts an MCP call's approval here too): the person allows or denies it, and a form is filled with what it offers
      const accept = params?.mode === 'form' || params?.mode === undefined ? elicitedContent(params?.requestedSchema) : undefined;
      if (accept === undefined) {
        // a link to open, or a field that only the person can fill: `cancel`, not `decline`, which Codex's plugins may keep as the person's refusal
        log.warn('an mcp server asked for input that cannot be answered here', { server: params?.serverName, mode: params?.mode });
        this.respond(requestId, { action: 'cancel' });
        return;
      }
      const replies: Record<string, unknown> = { allow: { action: 'accept', content: accept }, deny: { action: 'decline' } };
      const choices: ChatChoice[] = [
        { id: 'allow', label: 'Allow', allow: true },
        { id: 'deny', label: 'Deny', allow: false },
      ];
      const persist: unknown = params?._meta?.persist;
      if (!this.child && (persist === 'session' || (Array.isArray(persist) && persist.includes('session')))) {
        replies.session = { action: 'accept', content: accept, _meta: { persist: 'session' } };
        choices.push({ id: 'session', label: 'Allow for the session', allow: true, lasts: true });
      }
      ask({ replies, cancel: { action: 'cancel' } }, { tool: `mcp__${String(params?.serverName)}`, arg: text(params?.message), choices });
    } else {
      // A request left unanswered holds the turn: say the method is not there.
      log.warn('codex asked for something this adapter does not handle', { method });
      this.transport.write(JSON.stringify({ id: requestId, error: { code: -32601, message: `Method not supported: ${method}` } }));
    }
  }

  private translate(method: string, params: any): ChatEvent[] | Promise<ChatEvent[]> {
    // A subagent is a thread of its own and its notifications come down the same pipe: only this conversation's thread is the turn (one with no threadId is not about a thread).
    // What a subagent's thread says is its own, tagged with the call that launched it.
    if (typeof params?.threadId === 'string' && this.nativeId !== undefined && params.threadId !== this.nativeId) return this.subagent(params.threadId, method, params);
    switch (method) {
      case 'thread/started':
        this.rememberThread(params?.thread);
        return [];
      case 'thread/closed':
        return typeof params?.threadId === 'string' ? this.threadClosed(params.threadId) : [];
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
      case 'item/started':
      case 'item/completed':
        return this.item(method, params?.item);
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

  /** The events of one item of the conversation's own thread, or of a subagent's (`agent`): tagged with the call that launched it. */
  private item(method: 'item/started' | 'item/completed', item: any, agent?: Agent): ChatEvent[] {
    const own = agent === undefined ? {} : { parentCallId: agent.callId };
    const started = method === 'item/started';
    if (typeof item?.type !== 'string') return [];
    if (!started && item.type === 'reasoning') {
      // what the provider shows of its thinking: the summary, else the raw content
      const parts = [item.summary, item.content].map((p) => (Array.isArray(p) ? p.filter((t) => typeof t === 'string' && t.trim() !== '') : []));
      const text = (parts[0]!.length > 0 ? parts[0]! : parts[1]!).join('\n\n');
      return text === '' ? [] : [{ kind: 'reasoning', text, ...own }];
    }
    if (!started && item.type === 'agentMessage') {
      if (agent !== undefined && typeof item.text === 'string' && item.text !== '') agent.last = item.text;
      return typeof item.text === 'string' && item.text !== '' ? [{ kind: 'assistant', text: item.text, ...own }] : [];
    }
    if (typeof item.id !== 'string') return [];
    if (item.type === 'collabAgentToolCall') return this.collab(started, item, agent);
    if (item.type === 'subAgentActivity') return started ? this.activity(item, agent) : []; // each activity comes as a started and a completed item: the first is enough
    if (item.type === 'mcpToolCall') {
      if (started) return [{ kind: 'tool_start', callId: item.id, tool: mcpToolName(item), ...(item.arguments !== undefined && { arg: JSON.stringify(item.arguments) }), ...own }, ...this.progress(agent, mcpToolName(item))];
      const texts: unknown[] = Array.isArray(item.result?.content) ? item.result.content.map((c: { text?: unknown }) => c?.text) : [];
      const output = texts.filter((t): t is string => typeof t === 'string' && t !== '').join('\n');
      return [{ kind: 'tool_end', callId: item.id, tool: mcpToolName(item), ...(output !== '' && { output: output.split('\n') }), status: item.status === 'completed' && !item.error ? 'ok' : 'err', ...own }];
    }
    if (item.type === 'fileChange') return this.fileChange(started, item, own);
    // what Codex proposes in plan mode: the plan is its answer
    if (item.type === 'plan') return !started && typeof item.text === 'string' && item.text !== '' ? [{ kind: 'assistant', text: item.text, ...own }] : [];
    if (item.type === 'webSearch') return started ? [{ kind: 'tool_start', callId: item.id, tool: 'WebSearch', ...(text(item.query) !== undefined && { arg: item.query }), ...own }] : [{ kind: 'tool_end', callId: item.id, tool: 'WebSearch', output: searchLines(item), status: 'ok', ...own }];
    if (item.type === 'imageView') return started ? [{ kind: 'tool_start', callId: item.id, tool: 'ImageView', ...(text(item.path) !== undefined && { arg: item.path }), ...own }] : [{ kind: 'tool_end', callId: item.id, tool: 'ImageView', status: 'ok', ...own }];
    if (item.type === 'imageGeneration') {
      if (started) return [{ kind: 'tool_start', callId: item.id, tool: 'ImageGeneration', ...(text(item.revisedPrompt) !== undefined && { arg: item.revisedPrompt }), ...own }];
      const failed = text(item.failure) !== undefined || item.status === 'failed';
      return [{ kind: 'tool_end', callId: item.id, tool: 'ImageGeneration', output: [text(item.failure) ?? text(item.savedPath) ?? ''].filter((line) => line !== ''), status: failed ? 'err' : 'ok', ...own }];
    }
    if (item.type === 'dynamicToolCall') {
      const tool = [text(item.namespace), String(item.tool)].filter((part) => part !== undefined).join('__');
      if (started) return [{ kind: 'tool_start', callId: item.id, tool, ...(item.arguments !== undefined && { arg: JSON.stringify(item.arguments) }), ...own }];
      const output = (Array.isArray(item.contentItems) ? item.contentItems : []).flatMap((c: { text?: unknown }) => (typeof c?.text === 'string' && c.text !== '' ? c.text.split('\n') : []));
      return [{ kind: 'tool_end', callId: item.id, tool, ...(output.length > 0 && { output }), status: item.success === false || item.status === 'failed' ? 'err' : 'ok', ...own }];
    }
    if (item.type === 'contextCompaction') {
      if (started) {
        this.compactions.set(item.id, Date.now());
        return [];
      }
      const at = this.compactions.get(item.id);
      this.compactions.delete(item.id);
      return [{ kind: 'compact', ...(at !== undefined && { ms: Date.now() - at }) }];
    }
    if (item.type !== 'commandExecution') return [];
    const threadId = agent?.taskId ?? this.nativeId ?? '';
    if (started) {
      if (item.status === 'inProgress') this.openCommands.set(item.id, { threadId, command: typeof item.command === 'string' ? item.command : '', startedAt: Date.now() });
      return [{ kind: 'tool_start', callId: item.id, tool: 'command', arg: typeof item.command === 'string' ? item.command : undefined, ...own }, ...this.progress(agent, 'command')];
    }
    this.openCommands.delete(item.id);
    const end: ChatEvent = { kind: 'tool_end', callId: item.id, tool: 'command', ...(typeof item.aggregatedOutput === 'string' && { output: item.aggregatedOutput.split('\n') }), status: item.status === 'completed' && item.exitCode === 0 ? 'ok' : 'err', ...own };
    // a terminal that outlived its turn and now ends on its own: its record, once
    const terminal = [...this.terminals.values()].find((t) => t.itemId === item.id);
    if (terminal === undefined) return [end];
    this.terminals.delete(terminal.processId);
    const ms = typeof item.durationMs === 'number' && item.durationMs >= 0 ? item.durationMs : Date.now() - terminal.startedAt;
    if (terminal.threadId === this.nativeId) {
      const tail = typeof item.aggregatedOutput === 'string' ? [...item.aggregatedOutput.trimEnd()].slice(-2000).join('') : '';
      queueMicrotask(() => this.wake(`Background command ${item.exitCode === 0 ? 'finished' : `failed (exit code ${String(item.exitCode ?? 'unknown')})`}: ${[...terminal.command].slice(0, 200).join('')}${tail === '' ? '' : `\n\nOutput:\n${tail}`}`));
    }
    return [end, this.processEnded(terminal, item.status === 'completed' && item.exitCode === 0 ? 'completed' : 'failed', ms), ...this.backgroundChanged()];
  }

  /**
   * A `fileChange` item is one edit call for each file it changes, named `apply_patch` as Codex names its patch tool: the app reads the diff of an edit from the lines of its
   * output, in unified form. Codex gives the whole text of a file it adds or deletes, and a unified diff of one it updates.
   */
  private fileChange(started: boolean, item: { id: string; status?: unknown; changes?: unknown }, own: { parentCallId?: string }): ChatEvent[] {
    const changes = (Array.isArray(item.changes) ? item.changes : []) as { path?: unknown; kind?: { type?: unknown; move_path?: unknown }; diff?: unknown }[];
    const callId = (index: number) => (changes.length === 1 ? item.id : `${item.id}:${index}`);
    const events: ChatEvent[] = [];
    // a file that moves is named by both of its paths
    const nameOf = (change: { path?: unknown; kind?: { type?: unknown; move_path?: unknown } } | undefined) => (text(change?.path) === undefined ? undefined : text(change?.kind?.move_path) === undefined ? (change!.path as string) : `${change!.path as string} → ${change!.kind!.move_path as string}`);
    const open = (index: number) => events.push({ kind: 'tool_start', callId: callId(index), tool: 'apply_patch', ...(nameOf(changes[index]) !== undefined && { arg: nameOf(changes[index]) }), ...own });
    if (started) {
      if (changes.length > 0) this.fileCalls.add(item.id);
      const paths = changes.flatMap((change) => [change.path, ...(change.kind?.move_path == null ? [] : [change.kind.move_path])]);
      if (paths.length > 0) this.filePaths.set(item.id, paths);
      changes.forEach((_, index) => open(index));
      return events;
    }
    this.filePaths.delete(item.id);
    if (changes.length === 0) return [];
    if (!this.fileCalls.delete(item.id)) changes.forEach((_, index) => open(index));
    changes.forEach((change, index) => events.push({ kind: 'tool_end', callId: callId(index), tool: 'apply_patch', output: diffLines(change), status: item.status === 'completed' ? 'ok' : 'err', ...own }));
    return events;
  }

  /** `agent` ran a tool: its `task` progress says which and how many. */
  private progress(agent: Agent | undefined, tool: string): ChatEvent[] {
    if (agent === undefined || agent.ended) return [];
    agent.tools++;
    return [{ kind: 'task', callId: agent.callId, taskId: agent.taskId, state: 'progress', lastTool: tool, tools: agent.tools, ...(agent.tokens > 0 && { tokens: agent.tokens }), ms: Date.now() - agent.startedAt }];
  }

  /** A call of the collab tools: `spawnAgent` starts subagents (named by `receiverThreadIds`), the others talk to or wait on them; `agentsStates` is what each is doing now. */
  private collab(started: boolean, item: any, agent: Agent | undefined): ChatEvent[] {
    const own = agent === undefined ? {} : { parentCallId: agent.callId };
    const spawn = item.tool === 'spawnAgent';
    // the call reads as Claude's `Agent` call does: the Subagent view takes the brief from the `prompt` of its argument
    const tool = spawn ? 'Agent' : String(item.tool);
    if (started) {
      const arg = spawn ? JSON.stringify({ prompt: text(item.prompt) ?? '', ...(text(item.model) !== undefined && { model: item.model }) }) : text(item.prompt);
      return [{ kind: 'tool_start', callId: item.id, tool, ...(arg !== undefined && { arg }), ...own }];
    }
    const events: ChatEvent[] = [];
    const ids: string[] = Array.isArray(item.receiverThreadIds) ? item.receiverThreadIds.filter((id: unknown): id is string => typeof id === 'string') : [];
    if (spawn && item.status !== 'failed') for (const id of ids) events.push(...this.register(item, id));
    events.push({ kind: 'tool_end', callId: item.id, tool, status: item.status === 'completed' ? 'ok' : 'err', ...own });
    for (const [id, state] of Object.entries((item.agentsStates ?? {}) as Record<string, { status?: unknown; message?: unknown }>)) events.push(...this.settle(id, state?.status, state?.message));
    return [...events, ...this.backgroundChanged()];
  }

  /**
   * A `subAgentActivity` item (what Codex 0.175 sends for a spawn, with no `collabAgentToolCall`): a subagent started, was talked to, was interrupted or completed.
   * Its id is the launching call's, and the child's own thread says what it does. What it was asked is not in the item: its title is the name its path ends with.
   */
  private activity(item: { id: string; kind?: unknown; agentThreadId?: unknown; agentPath?: unknown }, from: Agent | undefined): ChatEvent[] {
    // A subagent that reports back names the conversation's own thread: it is no subagent, and a task for it would never end.
    if (typeof item.agentThreadId !== 'string' || item.agentThreadId === this.nativeId) return [];
    const known = this.agents.get(item.agentThreadId);
    if (item.kind === 'interrupted') return [...this.settle(item.agentThreadId, 'interrupted'), ...this.backgroundChanged()];
    if (item.kind === 'completed') return [...this.settle(item.agentThreadId, 'completed', known?.last), ...this.backgroundChanged()];
    if (known !== undefined) return [];
    const threadId = item.agentThreadId;
    const title = text(item.agentPath)?.split('/').filter((part) => part !== '').at(-1)?.replaceAll('_', ' ');
    const own = from === undefined ? {} : { parentCallId: from.callId };
    // the launching call, which the feed hides for the subagent's run line: the call has returned, the subagent goes on
    const launch = (): ChatEvent[] => {
      this.reached.delete(threadId);
      return [{ kind: 'tool_start', callId: item.id, tool: 'Agent', arg: JSON.stringify({ description: title ?? 'Subagent' }), ...own }, { kind: 'tool_end', callId: item.id, tool: 'Agent', status: 'ok', ...own }, ...this.register({ id: item.id, senderThreadId: from?.taskId }, threadId, title), ...this.backgroundChanged()];
    };
    // `interacted` with a thread this conversation has not met (a resumed one) may only queue a message: with no turn it is no task, or the task would never end
    if (item.kind !== 'interacted' || this.early.get(threadId)?.some((said) => said.method === 'turn/started')) return launch();
    this.reached.set(threadId, launch);
    return [];
  }

  /** The subagent that a spawn started in `threadId`: its `task` starts, and what its thread said before this is told now. */
  private register(call: { id: string; senderThreadId?: unknown; prompt?: unknown }, threadId: string, title?: string): ChatEvent[] {
    if (this.agents.has(threadId)) return [];
    const parent = typeof call.senderThreadId === 'string' ? this.agents.get(call.senderThreadId) : undefined;
    const meta = this.threads.get(threadId);
    const agent: Agent = { callId: call.id, taskId: threadId, ...(parent !== undefined && { parentCallId: parent.callId, parentTaskId: parent.taskId }), text: title ?? titleOf(call.prompt), ...((meta?.role ?? meta?.nickname) !== undefined && { agentType: meta?.role ?? meta?.nickname }), ended: false, tools: 0, tokens: 0, startedAt: Date.now() };
    this.agents.set(threadId, agent);
    if (agent.agentType === undefined) this.nameAgent(agent);
    const events: ChatEvent[] = [this.taskEvent(agent, 'started')];
    for (const said of this.early.get(threadId) ?? []) events.push(...this.subagent(threadId, said.method, said.params));
    this.early.delete(threadId);
    return events;
  }

  /** The name Codex gave the subagent (`Popper`), which only `thread/read` of its thread tells: its type, once known. */
  private nameAgent(agent: Agent) {
    this.request('thread/read', { threadId: agent.taskId, includeTurns: false }).then(
      (read) => {
        const name = text(read?.thread?.agentRole) ?? text(read?.thread?.agentNickname);
        if (this.closing || name === undefined || agent.agentType !== undefined) return;
        agent.agentType = name;
        if (!agent.ended) this.emit({ kind: 'task', callId: agent.callId, taskId: agent.taskId, state: 'progress', agentType: name });
      },
      (error) => log.warn('codex did not read a subagent\'s thread', { error: String(error) }),
    );
  }

  /** The subagent's `task` event. */
  private taskEvent(agent: Agent, state: 'started' | 'completed' | 'failed' | 'stopped', summary?: string): ChatEvent {
    const ended = state !== 'started';
    return { kind: 'task', callId: agent.callId, taskId: agent.taskId, state, text: agent.text, ...(agent.agentType !== undefined && { agentType: agent.agentType }), background: true, ...(agent.parentCallId !== undefined && { parentCallId: agent.parentCallId }),
      ...(ended && { tools: agent.tools, ms: Date.now() - agent.startedAt, ...(agent.tokens > 0 && { tokens: agent.tokens }), ...(summary !== undefined && { summary }) }) };
  }

  /** What a subagent's status, from a collab call or its own turn, is for its task. A task that ended does not run again unless its thread takes a new turn. */
  private settle(threadId: string, status: unknown, message?: unknown): ChatEvent[] {
    const agent = this.agents.get(threadId);
    if (agent === undefined) return [];
    const ended = status === 'completed' ? 'completed' : status === 'errored' || status === 'notFound' ? 'failed' : status === 'shutdown' || status === 'interrupted' ? 'stopped' : undefined;
    if (ended === undefined) return agent.ended && (status === 'running' || status === 'pendingInit') ? this.reopen(agent) : [];
    if (agent.ended) return [];
    agent.ended = true;
    const summary = text(message);
    // a subagent of the conversation's own that came to its end, with the turn over: the agent is told what it returned
    if ((ended === 'completed' || ended === 'failed') && agent.parentCallId === undefined) queueMicrotask(() => this.wake(`Subagent "${agent.text}" ${ended}.${summary === undefined ? '' : `\n\nResult:\n${[...summary].slice(0, 4000).join('')}`}`));
    return [this.taskEvent(agent, ended, summary)];
  }

  private reopen(agent: Agent): ChatEvent[] {
    agent.ended = false;
    agent.startedAt = Date.now();
    agent.tools = 0;
    agent.tokens = 0;
    return [this.taskEvent(agent, 'started'), ...this.backgroundChanged()];
  }

  /** One notification of a thread that is not the conversation's: a subagent's, tagged with the call that launched it. */
  private subagent(threadId: string, method: string, params: any): ChatEvent[] {
    const agent = this.agents.get(threadId);
    if (agent === undefined) {
      const launch = method === 'turn/started' ? this.reached.get(threadId) : undefined;
      if (launch !== undefined) return [...launch(), ...this.subagent(threadId, method, params)];
      // not named yet: the `spawnAgent` call completes after the child has begun
      if (!['turn/started', 'item/started', 'item/completed', 'turn/completed', 'thread/tokenUsage/updated'].includes(method)) return [];
      const kept = this.early.get(threadId) ?? [];
      if (kept.length === 0 && this.early.size >= EARLY_THREADS) this.early.delete(this.early.keys().next().value!);
      if (kept.length < EARLY_EVENTS) this.early.set(threadId, [...kept, { method, params }]);
      return [];
    }
    switch (method) {
      case 'turn/started': {
        if (typeof params?.turn?.id === 'string') agent.turnId = params.turn.id;
        return agent.ended ? this.reopen(agent) : [];
      }
      case 'item/started':
      case 'item/completed':
        return this.item(method, params?.item, agent);
      case 'thread/tokenUsage/updated':
        if (typeof params?.tokenUsage?.last?.totalTokens === 'number') agent.tokens += params.tokenUsage.last.totalTokens;
        return [];
      case 'turn/completed': {
        agent.turnId = undefined;
        const status = params?.turn?.status;
        const events = this.settle(threadId, status === 'completed' ? 'completed' : status === 'interrupted' ? 'interrupted' : 'errored', status === 'completed' ? agent.last : params?.turn?.error?.message);
        this.checkTerminals(threadId);
        return [...events, ...this.backgroundChanged()];
      }
      case 'thread/closed':
        return this.threadClosed(threadId);
      default:
        return [];
    }
  }

  private rememberThread(thread: { id?: unknown; agentNickname?: unknown; agentRole?: unknown } | undefined) {
    if (typeof thread?.id !== 'string') return;
    this.threads.set(thread.id, { ...(text(thread.agentNickname) !== undefined && { nickname: thread.agentNickname as string }), ...(text(thread.agentRole) !== undefined && { role: thread.agentRole as string }) });
    const agent = this.agents.get(thread.id);
    if (agent !== undefined && agent.agentType === undefined) agent.agentType = this.threads.get(thread.id)?.role ?? this.threads.get(thread.id)?.nickname;
  }

  /** An idle thread was unloaded: its terminals died with it, with no `item/completed`, and so did its subagent's work. */
  private threadClosed(threadId: string): ChatEvent[] {
    const ended = [...this.terminals.values()].filter((t) => t.threadId === threadId);
    for (const terminal of ended) this.terminals.delete(terminal.processId);
    for (const [itemId, command] of this.openCommands) if (command.threadId === threadId) this.openCommands.delete(itemId);
    return [...ended.map((t) => this.processEnded(t, 'stopped', Date.now() - t.startedAt)), ...this.settle(threadId, 'shutdown'), ...this.backgroundChanged()];
  }

  private processEnded(terminal: Terminal, state: 'completed' | 'failed' | 'stopped', ms: number): ChatEvent {
    const parent = this.agents.get(terminal.threadId);
    return { kind: 'process', taskId: terminal.processId, state, taskType: 'unified_exec', text: terminal.command, ...(parent !== undefined && { parentTaskId: parent.taskId }), ms };
  }

  /** The `background` event when what runs in the background is not what the last one said, else none. */
  private backgroundChanged(): ChatEvent[] {
    const tasks: BackgroundTask[] = [
      ...[...this.agents.values()].filter((agent) => !agent.ended).map((agent) => ({ id: agent.taskId, kind: 'subagent', description: agent.text, agentWork: true, ...(agent.parentTaskId !== undefined && { parentTaskId: agent.parentTaskId }) })),
      ...[...this.terminals.values()].map((terminal) => ({ id: terminal.processId, kind: 'unified_exec', description: terminal.command, agentWork: false, ...(this.agents.has(terminal.threadId) && { parentTaskId: terminal.threadId }) })),
    ];
    const said = JSON.stringify(tasks);
    if (said === this.lastBackground) return [];
    this.lastBackground = said;
    return [{ kind: 'background', tasks }];
  }

  /**
   * A turn ended with commands that have not completed: the ones `thread/backgroundTerminals/list` still names are background terminals, and the rest ended
   * with no `item/completed` (Codex can end a turn that way). The answer comes after the turn's end, as its own `background` event.
   */
  private checkTerminals(threadId: string) {
    const open = [...this.openCommands.entries()].filter(([, command]) => command.threadId === threadId);
    if (open.length === 0 && ![...this.terminals.values()].some((t) => t.threadId === threadId)) return;
    this.listTerminals(threadId).then(
      (alive) => {
        if (this.closing) return;
        const events: ChatEvent[] = [];
        for (const [itemId, command] of open) {
          if (!this.openCommands.delete(itemId)) continue;
          const found = alive.find((t) => t.itemId === itemId);
          if (found !== undefined) this.terminals.set(found.processId, { processId: found.processId, itemId, threadId, command: command.command || found.command, startedAt: command.startedAt });
        }
        for (const terminal of [...this.terminals.values()]) {
          if (terminal.threadId !== threadId || alive.some((t) => t.processId === terminal.processId)) continue;
          this.terminals.delete(terminal.processId);
          events.push(this.processEnded(terminal, 'stopped', Date.now() - terminal.startedAt));
        }
        this.emit(...events, ...this.backgroundChanged());
      },
      (error) => log.warn('codex did not list its background terminals', { error: String(error), threadId }),
    );
  }

  /** The terminals of a thread that are alive, by the pages of `thread/backgroundTerminals/list`. */
  private async listTerminals(threadId: string) {
    const alive: { itemId: unknown; processId: string; command: string }[] = [];
    let cursor: string | undefined;
    for (let page = 0; page < 10; page++) {
      const listed = await this.request('thread/backgroundTerminals/list', { threadId, ...(cursor !== undefined && { cursor }) });
      for (const terminal of Array.isArray(listed?.data) ? listed.data : []) if (typeof terminal?.processId === 'string') alive.push({ itemId: terminal.itemId, processId: terminal.processId, command: typeof terminal.command === 'string' ? terminal.command : '' });
      cursor = text(listed?.nextCursor);
      if (cursor === undefined) break;
    }
    return alive;
  }

  /** Ends a running subagent (its turn is interrupted: it ends with its `turn/completed`) or a background terminal (it is terminated). */
  async stopTask(taskId: string) {
    const agent = this.agents.get(taskId);
    if (agent !== undefined) {
      if (!agent.ended && agent.turnId !== undefined) await this.request('turn/interrupt', { threadId: taskId, turnId: agent.turnId });
      return;
    }
    const terminal = this.terminals.get(taskId);
    if (terminal === undefined) return;
    const done = await this.request('thread/backgroundTerminals/terminate', { threadId: terminal.threadId, processId: terminal.processId });
    if (done?.terminated !== true || !this.terminals.delete(taskId)) return;
    this.emit(this.processEnded(terminal, 'stopped', Date.now() - terminal.startedAt), ...this.backgroundChanged());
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
    if (this.nativeId !== undefined) this.checkTerminals(this.nativeId);
    const events: ChatEvent[] = [];
    if (outcome === 'error' && !limitAnnounced) events.push({ kind: 'error', text: typeof turn?.error?.message === 'string' ? turn.error.message : 'The turn failed' });
    events.push({ kind: 'turn_end', outcome, model: this.model, usage, ...(providerTurnId !== undefined && { providerTurnId }) });
    return events;
  }
}

type Window = { usedPercent?: unknown; resetsAt?: unknown };

/** The `codexErrorInfo` of an account that ran out. A rate limit Codex retries is `rateLimitExceeded`, or a 429 in `responseTooManyFailedAttempts`: neither is this. */
const isUsageLimit = (error: { codexErrorInfo?: unknown } | null | undefined) => error?.codexErrorInfo === 'usageLimitExceeded';

/** Whether a JSON-RPC error carries a `codexErrorInfo` variant named `key` (directly or under `data`). */
const hasCodexErrorInfo = (value: unknown, key: string, depth = 0): boolean => {
  if (depth > 4) return false;
  if (value === key) return true;
  if (typeof value !== 'object' || value === null) return false;
  const record = value as Record<string, unknown>;
  if (key in record) return true;
  return hasCodexErrorInfo(record.codexErrorInfo, key, depth + 1) || hasCodexErrorInfo(record.codex_error_info, key, depth + 1) || hasCodexErrorInfo(record.data, key, depth + 1) || hasCodexErrorInfo(record.error, key, depth + 1);
};

/** `turn/steer` rejected because the active turn cannot accept steering (e.g. `/review`, `/compact`, or an older server without `turn/steer`). */
const isNotSteerable = (error: unknown): boolean => {
  if (hasCodexErrorInfo(error, 'activeTurnNotSteerable')) return true;
  if (!(error instanceof Error)) return false;
  if ((error as { code?: unknown }).code === -32601) return true;
  return /activeTurnNotSteerable|active_turn_not_steerable|not steerable|cannot be steered/i.test(error.message);
};

/** The turn Codex says is the active one when `turn/steer` named another: "expected active turn id `a` but found `b`". */
const activeTurnOf = (error: unknown): string | undefined => (error instanceof Error ? /expected active turn id `[^`]*` but found `([^`]+)`/i.exec(error.message)?.[1] : undefined);

/** `turn/steer` rejected because the turn already ended. */
const isStaleSteer = (error: unknown): boolean => {
  if (!(error instanceof Error)) return false;
  const code = (error as { code?: unknown }).code;
  if (code !== undefined && code !== -32600) return false;
  return /no active turn to steer|expected active turn id/i.test(error.message);
};
