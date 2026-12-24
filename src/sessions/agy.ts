import { execFile, spawn } from 'node:child_process';
import { createInterface } from 'node:readline';
import { createScopedLogger } from '@ashulab/universal-logger';
import { agyErrorOf, lastAgyStep, type AgyStep } from './agy-log.ts';
import { endGroup, resolveAgentBinary } from './group.ts';
import { lineDiff } from './line-diff.ts';
import { ChatRefused, type BackgroundTask, type ChatChoice, type ChatCommand, type ChatConversation, type ChatEvent, type ChatLaunch, type ChatOption, type ChatRunner, type ChatUsage } from './runner.ts';

// The Antigravity adapter of the chat runner: the user's own `agy acp`, the Agent Client Protocol over stdio, one JSON object per line
// (docs/research/antigravity-chat.md). No npm dependency: the adapter spawns the binary and speaks the protocol itself.
//
// Written against agy 1.6.3. A notification this adapter does not know gives no event, and a request of the server it does not know is
// answered with an error so that it never holds a turn. A version other than this one is logged when the server says hello.
export const AGY_ACP_VERSION = '1.6.3';

const log = createScopedLogger('sessions');

/** Carrier's name for each mode of agy, so the composer's access scale (Claude's `permissionMode`) draws it: the wire's own are `accept-edits` and the rest as they are. */
const MODE_NAMES: Record<string, string> = { default: 'default', 'accept-edits': 'acceptEdits', auto: 'auto', plan: 'plan' };
const MODE_WIRE = Object.fromEntries(Object.entries(MODE_NAMES).map(([wire, name]) => [name, wire]));
/** The levels of reasoning in the order the slider runs, low to high; the others agy may add go after, in its own order. */
const LEVEL_ORDER = ['none', 'low', 'medium', 'high', 'xhigh', 'max'];
/** What agy itself does, as opposed to a skill: the rest of its commands are the person's or a plugin's. */
const BUILTIN_COMMANDS = new Set(['goal', 'compact', 'schedule', 'browser', 'plan', 'grill-me', 'teamwork', 'learn', 'boost', 'clear']);
/** How long the end of a turn may take after the cancel, before the process is ended (a turn that has said nothing yet gets two seconds before the cancel goes). Measured with agy 1.5.27: a cancel sent at once is taken and the turn ends in under two seconds, so these only guard a hung agy. */
const CANCEL_SETTLE_MS = 15_000;
/** How long agy has to start and open or resume a conversation: it answers in a second or two, and a hung one would hold `open` (and the options probe, which keeps its promise) for ever. */
const START_LIMIT_MS = 45_000;
/** How long a close waits for agy to cancel and close its session before the process is ended. It answers in well under a second. */
const RELEASE_LIMIT_MS = 3_000;
/** How long a turn may go with no word from agy, no call running and nothing asked of the person before it is taken as hung and stopped. */
const SILENT_LIMIT_MS = 15 * 60_000;
/** agy says the context it used after each answer of the model and starts the calls of that answer at once: with none in this long, a reply it began on its own is over. */
const OWN_REPLY_SETTLE_MS = 1_000;

/** The tools that start a subagent: it works on its own and reports back to the one that started it, with a `send_message` call. */
const SUBAGENT_TOOLS = new Set(['invoke_subagent', 'start_subagent']);
/** agy's own bookkeeping, which it asks about in every mode: it reaches nothing outside the conversation, and what a subagent or a timer then does asks for itself. */
const INTERNAL_TOOLS = new Set([...SUBAGENT_TOOLS, 'define_subagent', 'manage_subagents', 'update_steps', 'schedule']);
/** What `manage_task` may do unasked to the commands agy started. Not `send_input`, which types into one. */
const TASK_ACTIONS = new Set(['list', 'status', 'kill']);

/** One subagent agy started, which is one `task` row. */
type Subagent = {
  /** The call that started it. */
  callId: string;
  /** What the app names it by: the launching call's id, which is all agy says of it when it starts. */
  taskId: string;
  role?: string;
  title: string;
  startedAt: number;
  tools: number;
  ended: boolean;
  /** Whether the end said what it returned. */
  reported: boolean;
  /** agy's own id of it: the start of the id of every call it makes, known when the first of them comes. */
  agyId?: string;
};

/** A command agy left running in the background (`IsDaemon`): it ends the turn and goes on, and agy says when it ends. */
type Daemon = { command: string; startedAt: number; parentTaskId?: string };

/** The lines of one `agy acp` process. Absent from tests, where a script plays the server. */
export type AgyTransport = {
  pid?: number;
  write(line: string): void;
  onLine(listener: (line: string) => void): void;
  /** Called once, when the process has ended or could not be started. */
  onExit(listener: () => void): void;
};

export type AgyChatDeps = {
  /** The `agy` to run: `command` when given, else the one found on the path. Throws when there is none. */
  resolve: (command: string | undefined, env: NodeJS.ProcessEnv) => string;
  /** Starts `<binary> acp` followed by `args`, as the leader of its own process group. */
  spawn: (binary: string, options: { cwd: string; env: NodeJS.ProcessEnv; args: string[] }) => AgyTransport;
  /** Deletes a conversation agy saved, for a probe that never spoke: `session/new` writes one even when no turn follows. Never rejects. */
  forget: (binary: string, env: NodeJS.ProcessEnv, nativeId: string) => Promise<void>;
  /** How long `initialize` and the opening of the conversation may take. Default 45000. */
  startLimitMs?: number;
  /** How long a cancelled turn may take to end before the process is ended. Default 15000. */
  cancelLimitMs?: number;
  /** How long a turn may be silent before it is stopped. Default 15 minutes. */
  silentLimitMs?: number;
  /** The last step agy saved of a conversation: how an error it ends a turn with as if nothing happened is known. */
  lastStep: (nativeId: string) => AgyStep | undefined;
};

const ownGroup: AgyChatDeps['spawn'] = (binary, { cwd, env, args }) => {
  const child = spawn(binary, ['acp', ...args], { cwd, env, stdio: ['pipe', 'pipe', 'pipe'], detached: true });
  child.stderr.resume(); // drained and never read: while the login is missing it holds the URL of the sign-in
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

const forgetConversation: AgyChatDeps['forget'] = (binary, env, nativeId) =>
  new Promise((done) => {
    execFile(binary, ['conversations', 'clean', '--yes', nativeId], { env, timeout: 15_000 }, (error) => {
      if (error !== null) log.warn('agy could not delete the conversation of a probe', { error: String(error) });
      done();
    });
  });

export const realAgyDeps: AgyChatDeps = { resolve: (command, env) => resolveAgentBinary('agy', command, env), spawn: ownGroup, forget: forgetConversation, lastStep: lastAgyStep };

export function agyChatRunner(deps: AgyChatDeps = realAgyDeps): ChatRunner {
  return {
    async open({ folder, resume, fork, options = {}, command, launch = {}, env, mcp, instructions, child = false, probe = false }) {
      let binary: string;
      try {
        binary = deps.resolve(command, env);
      } catch {
        if (command === undefined) throw new ChatRefused('agent.notInstalled', 'Antigravity is not installed: there is no "agy" on the path', { agent: 'Antigravity' });
        throw new ChatRefused('agent.commandNotRunnable', `Antigravity is not installed: "${command}" cannot be run`, { agent: 'Antigravity', command });
      }
      // agy's session ids cannot be cut at a turn: there is no fork to offer
      if (fork !== undefined) throw new ChatRefused('agent.forkFailed', 'Antigravity cannot fork a conversation', { agent: 'Antigravity' });
      const conversation = new AgyConversation(options, binary, child, probe);
      try {
        await conversation.start(deps, { folder, env, resume, launch, mcp, instructions });
      } catch (error) {
        await conversation.close();
        if (error instanceof ChatRefused) throw error;
        log.error('agy could not be started', error);
        throw resume === undefined ? new ChatRefused('agent.startFailed', 'Antigravity could not be started', { agent: 'Antigravity' }) : new ChatRefused('agent.resumeFailed', 'Antigravity could not resume that conversation', { agent: 'Antigravity' });
      }
      return conversation;
    },
  };
}

type Wire = Record<string, any>;
type Family = { id: string; label: string; levels: string[] };

const text = (value: unknown) => (typeof value === 'string' && value !== '' ? value : undefined);
const count = (value: unknown) => (typeof value === 'number' && Number.isFinite(value) ? value : undefined);
const byLevel = (a: string, b: string) => (LEVEL_ORDER.indexOf(a) + 1 || LEVEL_ORDER.length + 1) - (LEVEL_ORDER.indexOf(b) + 1 || LEVEL_ORDER.length + 1);

/** The model families of the session and the levels each has: agy lists `gemini-4-neon-high` as a model and `gemini-4-neon` as the choice, so a family's levels are the suffixes it is listed with. */
export function familiesOf(session: Wire): Family[] {
  const listed: Wire[] = session.configOptions?.find((o: Wire) => o.id === 'model')?.options ?? [];
  const ids: string[] = (session.models?.availableModels ?? []).map((m: Wire) => String(m.modelId));
  return listed.map((family) => {
    const id = String(family.value);
    const levels = ids.flatMap((full) => (full.startsWith(`${id}-`) && LEVEL_ORDER.includes(full.slice(id.length + 1)) ? [full.slice(id.length + 1)] : []));
    return { id, label: String(family.name ?? id), levels: [...new Set(levels)].sort(byLevel) };
  });
}

/** The name an MCP tool of agy carries (`mcp_<server>_<tool>`) said as Claude says it, so that a transcript reads the same on either provider. */
const toolName = (name: string) => {
  const found = /^mcp_([^_]+)_(.+)$/.exec(name);
  return found === null ? name : `mcp__${found[1]}__${found[2]}`;
};

/** The name of a call and what it was given: a tool of an MCP server that was not loaded up front comes inside a `call_mcp_tool`, and is said as the tool it is. */
const callOf = (call: Wire): { name: string; input: Wire | undefined } => {
  const name = text(call.name) ?? text(call.title) ?? 'tool';
  const server = text(call.rawInput?.ServerName);
  const inner = text(call.rawInput?.ToolName);
  return name === 'call_mcp_tool' && server !== undefined && inner !== undefined ? { name: `mcp_${server}_${inner}`, input: call.rawInput.Arguments } : { name, input: call.rawInput };
};

/** What a call acts on: its command or its path, else the first text it was given. */
const argOf = (input: Wire | undefined) => text(input?.CommandLine) ?? text(input?.Path) ?? text(input?.AbsolutePath) ?? text(input?.Url) ?? text(input?.Prompt) ?? Object.values(input ?? {}).find((value): value is string => typeof value === 'string' && value !== '');

class AgyConversation implements ChatConversation {
  nativeId: string | undefined;
  commands: ChatCommand[] = [];
  private listeners: ((event: ChatEvent) => void)[] = [];
  private endListeners: (() => void)[] = [];
  private transport!: AgyTransport;
  private nextId = 1;
  private waiting = new Map<number, { resolve: (result: any) => void; reject: (error: Error) => void }>();
  /** The permission requests of the server that wait for the person, by the approval id (the request's own id as text). */
  private pending = new Map<string, { requestId: unknown; replies: Record<string, unknown>; callId: string; /** The choice that says no: what agy takes a request it gave up on as. */ deny: string }>();
  private families: Family[] = [];
  private modes: { id: string; label: string; detail?: string }[] = [];
  private model = '';
  private effort = '';
  private mode = 'default';
  private turning = false;
  private turnId = 0;
  private promptGen = 0;
  private prompted = false;
  private closing = false;
  private binary: string;
  private child: boolean;
  private chosen: Record<string, string>;
  private mcpPrefix: string | undefined;
  private answer_ = '';
  private thought = '';
  private usage: ChatUsage = {};
  private context: { used?: number; size?: number } = {};
  /** The calls started and not ended, by id, with the tool each is and the call that started the subagent it was made in. */
  private opened = new Map<string, { tool: string; parentCallId?: string }>();
  private subagents: Subagent[] = [];
  /** The subagent each of agy's ids works for: itself, or for one that a subagent launched, the one the main agent did. */
  private owners = new Map<string, Subagent>();
  /** Whom each launch whose subagent has not made a call yet works for, in the order they were launched. */
  private unheard: Subagent[] = [];
  /** The commands left running in the background, by the id of the call that started each. */
  private daemons = new Map<string, Daemon>();
  /** Set once the process has ended, on its own or by `close`: nothing is asked of it after that. */
  private gone = false;
  private probe: boolean;
  /** Whether a turn was ever asked of this conversation. */
  private spoke = false;
  private stopping: Promise<void> | undefined;
  private cancelLimitMs = CANCEL_SETTLE_MS;
  private forget: (() => Promise<void>) | undefined;
  private silentLimitMs = SILENT_LIMIT_MS;
  private silence: NodeJS.Timeout | undefined;
  /** True while agy answers something it was not asked (a command left running ended): no reply of a prompt ends it. */
  private ownReply = false;
  private settling: NodeJS.Timeout | undefined;
  private lastStep: AgyChatDeps['lastStep'] = () => undefined;
  /** The last step seen, so an error of an earlier turn is not told again. */
  private seenStep = -1;

  constructor(chosen: Record<string, string>, binary: string, child: boolean, probe: boolean) {
    this.probe = probe;
    this.chosen = chosen;
    this.binary = binary;
    this.child = child;
  }

  async start(deps: AgyChatDeps, { folder, env, resume, launch, mcp, instructions }: { folder: string; env: NodeJS.ProcessEnv; resume: string | undefined; launch: ChatLaunch; mcp: { serverName: string; url: string; token: string; tools?: string[] } | undefined; instructions: string | undefined }) {
    this.mcpPrefix = mcp === undefined ? undefined : `mcp_${mcp.serverName}_`;
    this.transport = deps.spawn(this.binary, { cwd: folder, env, args: launch.launchArgs ?? [] });
    this.transport.onLine((line) => this.receive(line));
    this.transport.onExit(() => this.ended());
    this.cancelLimitMs = deps.cancelLimitMs ?? CANCEL_SETTLE_MS;
    this.silentLimitMs = deps.silentLimitMs ?? SILENT_LIMIT_MS;
    this.lastStep = deps.lastStep;
    const limit = deps.startLimitMs ?? START_LIMIT_MS;
    const hello = await this.within(limit, this.request('initialize', { protocolVersion: 1, clientCapabilities: {} }));
    const version = text(hello?.agentInfo?.version);
    if (version !== AGY_ACP_VERSION) log.warn('agy is not the version this adapter was written against', { found: version, expected: AGY_ACP_VERSION });
    // over the pipe, so that the token is in neither `argv` nor a file
    const mcpServers = mcp === undefined ? [] : [{ type: 'http', name: mcp.serverName, url: mcp.url, headers: [{ name: 'Authorization', value: `Bearer ${mcp.token}` }] }];
    const canAppend = hello?.agentCapabilities?._meta?.antigravity?.systemPrompt?.append === true;
    if (instructions !== undefined && !canAppend) log.warn('this agy cannot take instructions of the host: they are left out, a handoff included');
    // unless it is named here, agy hides a server's tools behind `call_mcp_tool` and the agent has to read a file to find them
    const meta = { ...(instructions !== undefined && canAppend && { systemPrompt: { append: instructions } }), ...(mcp !== undefined && { eagerMcpServers: [mcp.serverName] }) };
    const params = { cwd: folder, mcpServers, ...(Object.keys(meta).length > 0 && { _meta: { antigravity: meta } }) };
    let session: Wire;
    try {
      session = await this.within(limit, resume === undefined ? this.request('session/new', params) : this.request('session/resume', { sessionId: resume, ...params }));
    } catch (error) {
      // -32000 is what it answers while nobody is logged in, at once and with no browser
      if ((error as { code?: unknown }).code === -32000) throw new ChatRefused('agent.notLoggedIn', 'Antigravity is not logged in; run "agy" once to log in', { agent: 'Antigravity' });
      throw error;
    }
    this.nativeId = resume ?? text(session.sessionId);
    // a probe that opens a new conversation leaves an empty one on disk: it is the one thing of agy's this adapter deletes
    if (this.probe && resume === undefined && this.nativeId !== undefined) this.forget = () => deps.forget(this.binary, env, this.nativeId!);
    this.read(session);
    if (resume !== undefined) this.seenStep = this.lastStep(resume)?.index ?? -1;
    // what the agent was asked to start with goes in before the first turn: the session opens on the user's own settings
    for (const [id, value] of [['model', this.chosen.model], ['effort', this.chosen.effort], ['permissionMode', this.chosen.permissionMode]] as const) {
      if (value === undefined || value === '') continue;
      // an effort stored for a model that has levels, kept after the person moved to one that has none, no longer applies: it is not a mistake
      if (id === 'effort' && !this.options.some((option) => option.id === 'effort')) continue;
      // agy retires models: a conversation that ran on one opens on what agy has now. An access that is gone still refuses, as another one could let the agent do more
      if (resume !== undefined && id !== 'permissionMode' && !this.options.some((option) => option.id === id && option.values.some((v) => v.id === value))) {
        log.warn('agy no longer offers what a conversation ran on', { option: id, value });
        continue;
      }
      await this.within(limit, this.setOption(id, value));
    }
  }

  /** What a session says of itself: its models, modes and the levels the model has now. */
  private read(session: Wire) {
    const configs: Wire[] = session.configOptions ?? [];
    this.families = familiesOf(session);
    this.modes = (session.modes?.availableModes ?? []).map((m: Wire) => ({ id: MODE_NAMES[String(m.id)] ?? String(m.id), label: String(m.name ?? m.id), ...(text(m.description) && { detail: m.description as string }) }));
    this.model = String(configs.find((o) => o.id === 'model')?.currentValue ?? this.model);
    this.effort = String(configs.find((o) => o.id === 'thought_level')?.currentValue ?? this.effort);
    const mode = String(session.modes?.currentModeId ?? configs.find((o) => o.id === 'mode')?.currentValue ?? 'default');
    this.mode = MODE_NAMES[mode] ?? mode;
  }

  get process() {
    return this.transport?.pid === undefined ? undefined : { pid: this.transport.pid, pgid: this.transport.pid, command: this.binary }; // it leads its own group (`ownGroup`)
  }

  get options(): ChatOption[] {
    const levels = this.families.find((f) => f.id === this.model)?.levels ?? [];
    return [
      ...(this.modes.length > 0 ? [{ id: 'permissionMode', label: 'Permission mode', values: this.modes, current: this.mode }] : []),
      { id: 'model', label: 'Model', values: this.families.map((f) => ({ id: f.id, label: f.label, version: f.id, efforts: f.levels })), current: this.model },
      ...(levels.length > 0 ? [{ id: 'effort', label: 'Reasoning effort', values: levels.map((id) => ({ id, label: id })), current: this.effort }] : []),
    ];
  }

  send(text: string, command?: ChatCommand) {
    this.startTurn(command === undefined ? text : `/${command.name}${text === '' ? '' : ` ${text}`}`);
  }

  /** Steers the active turn with a second `session/prompt`: agy resolves the superseded prompt early with partial usage, so only the latest generation closes the turn. */
  async steer(text: string): Promise<void> {
    if (this.closing || this.gone) throw new Error('The agy process ended');
    if (!this.turning) {
      this.endOwnReply('ok');
      this.emit({ kind: 'turn_start' });
      this.startTurn(text);
      return;
    }
    this.sendPrompt(text);
  }

  private startTurn(prompt: string) {
    this.endOwnReply('ok');
    this.turning = true;
    this.spoke = true;
    this.prompted = false;
    this.turnId++;
    this.usage = {};
    this.context = {};
    this.answer_ = '';
    this.thought = '';
    this.sendPrompt(prompt);
  }

  private sendPrompt(prompt: string) {
    this.watchSilence();
    const turn = this.turnId;
    const gen = ++this.promptGen;
    this.request('session/prompt', { sessionId: this.nativeId, prompt: [{ type: 'text', text: prompt }] }).then(
      (result) => {
        if (this.closing || !this.turning || turn !== this.turnId) return;
        if (gen !== this.promptGen) {
          this.accumulateUsage(result);
          return;
        }
        this.finish(result);
      },
      (error) => {
        // the process ending on its own has said so already, with the end of the turn; a superseded prompt's failure is ignored while a newer one runs
        if (this.closing || !this.turning || turn !== this.turnId || gen !== this.promptGen) return;
        log.error('agy did not run the turn', error);
        this.flush();
        const usage = this.collectedUsage();
        this.emit({ kind: 'error', text: 'Antigravity did not run the turn' }, { kind: 'turn_end', outcome: 'error', model: this.model, ...(Object.keys(usage).length > 0 && { usage }) });
        this.turning = false;
        clearTimeout(this.silence);
      },
    );
  }

  answer(approvalId: string, choiceId: string) {
    const ask = this.pending.get(approvalId);
    if (ask === undefined) throw new ChatRefused('agent.approval.notPending', 'That approval is not pending any more');
    if (!Object.hasOwn(ask.replies, choiceId)) throw new ChatRefused('agent.approval.choiceUnknown', 'That is not one of the choices');
    this.pending.delete(approvalId);
    this.emit({ kind: 'approval_answered', approvalId, choiceId });
    this.respond(ask.requestId, ask.replies[choiceId]);
  }

  /** One stop at a time: a second press joins the first. */
  interrupt(): Promise<void> {
    if (this.ownReply) {
      this.denyPending();
      this.notify('session/cancel', { sessionId: this.nativeId });
      this.endOwnReply('interrupted');
      return Promise.resolve();
    }
    if (!this.turning) return Promise.resolve();
    return (this.stopping ??= this.stop().finally(() => (this.stopping = undefined)));
  }

  private async stop() {
    this.denyPending();
    // agy takes a cancel sent at once, but a turn that has said nothing yet gets a moment to be there
    for (let waited = 0; !this.prompted && this.turning && waited < 2_000; waited += 50) await new Promise((resolve) => setTimeout(resolve, 50));
    if (!this.turning || this.closing) return;
    this.notify('session/cancel', { sessionId: this.nativeId });
    for (let waited = 0; this.turning && !this.closing && waited < this.cancelLimitMs; waited += 50) await new Promise((resolve) => setTimeout(resolve, 50));
    // a conversation closed meanwhile has said what it had to: the close ended its process
    if (!this.turning || this.closing) return;
    // it did not end the turn: the process goes, which is the end of it, and the person is told why the session closes
    log.warn('agy did not end a cancelled turn in time');
    this.turning = false;
    await this.close();
    this.flush();
    this.emit(...this.endSubagents('stopped'), ...this.stopDaemons(), { kind: 'error', text: 'Antigravity did not stop in time, so its process was ended' }, { kind: 'turn_end', outcome: 'interrupted', model: this.model });
    for (const listener of this.endListeners) listener();
  }

  async setOption(id: string, value: string) {
    const option = this.options.find((o) => o.id === id);
    if (option === undefined) throw new ChatRefused('agent.option.unknown', `There is no option "${id}"`, { option: id });
    if (!option.values.some((v) => v.id === value)) throw new ChatRefused('agent.option.valueUnknown', `"${value}" is not a value of ${id}`, { value, option: id });
    const events: ChatEvent[] = [{ kind: 'option', id, value }];
    const set = (configId: string, to: string) => this.request('session/set_config_option', { sessionId: this.nativeId, configId, value: to });
    if (id === 'model') {
      await set('model', value);
      this.model = value;
      // a level the new model does not have cannot stay: the one it starts with, which agy says, else the middle of its levels
      const levels = this.families.find((f) => f.id === value)?.levels ?? [];
      if (levels.length > 0 && !levels.includes(this.effort)) {
        this.effort = levels.includes('high') ? 'high' : levels[Math.floor(levels.length / 2)]!;
        await set('thought_level', this.effort);
        events.push({ kind: 'option', id: 'effort', value: this.effort });
      }
    } else if (id === 'effort') {
      await set('thought_level', value);
      this.effort = value;
    } else {
      await set('mode', MODE_WIRE[value] ?? value);
      this.mode = value;
    }
    this.emit(...events);
  }

  async close() {
    if (this.closing) return;
    this.closing = true;
    clearTimeout(this.silence);
    clearTimeout(this.settling);
    this.denyPending();
    this.rejectWaiting();
    // what agy started in the background (a dev server) lives in a process group of its own and outlives the process that started it: agy ends its own commands when it is told to cancel, and this is the only way to reach them
    if (this.spoke && !this.gone && this.nativeId !== undefined) await this.release();
    this.gone = true;
    if (this.transport?.pid !== undefined) await endGroup(this.transport.pid);
    if (!this.spoke) await this.forget?.();
  }

  /** Tells agy to cancel and close its session, and waits for the answer a few seconds at most; never rejects. */
  private async release() {
    try {
      this.notify('session/cancel', { sessionId: this.nativeId });
      await this.within(RELEASE_LIMIT_MS, this.request('session/close', { sessionId: this.nativeId }));
    } catch (error) {
      log.warn('agy did not close its session in time', { error: String(error) });
    }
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
    for (const ask of this.pending.values()) this.respond(ask.requestId, { outcome: { outcome: 'cancelled' } });
    this.pending.clear();
  }

  private rejectWaiting() {
    for (const call of this.waiting.values()) call.reject(new Error('The agy process ended'));
    this.waiting.clear();
  }

  private ended() {
    this.gone = true;
    clearTimeout(this.silence);
    clearTimeout(this.settling);
    this.rejectWaiting();
    if (this.closing) return;
    // The process ended on its own: that is the end of the turn that was running.
    this.flush();
    this.emit(...this.endSubagents('failed'), ...this.stopDaemons(), { kind: 'error', text: 'The Antigravity process ended' });
    if (this.turning || this.ownReply) this.emit({ kind: 'turn_end', outcome: 'error', model: this.model });
    this.turning = false;
    this.ownReply = false;
    for (const listener of this.endListeners) listener();
  }

  /** Starts the wait for agy's next word again. A turn that says nothing for too long is stopped, unless something explains it: a call that runs, or a request that waits for the person. */
  private watchSilence() {
    clearTimeout(this.silence);
    if (!this.turning || this.closing) return;
    this.silence = setTimeout(() => {
      if (this.pending.size > 0 || this.opened.size > 0) return this.watchSilence();
      log.warn('agy went silent in the middle of a turn', { ms: this.silentLimitMs });
      this.flush();
      this.emit({ kind: 'error', text: 'Antigravity stopped answering, so the turn was ended' });
      void this.interrupt();
    }, this.silentLimitMs);
    this.silence.unref();
  }

  /** agy began to answer on its own, with no prompt whose reply will end it. */
  private beginOwnReply(): ChatEvent[] {
    if (this.turning || this.ownReply) return [];
    this.ownReply = true;
    this.context = {};
    return [{ kind: 'turn_start' }];
  }

  private endOwnReply(outcome: 'ok' | 'interrupted') {
    clearTimeout(this.settling);
    if (!this.ownReply) return;
    this.flush();
    const cancelled = outcome === 'interrupted';
    const ends = [...this.leftOpen(cancelled), ...this.endSubagents(cancelled ? 'stopped' : 'completed'), ...(cancelled ? this.stopDaemons() : [])];
    this.ownReply = false;
    this.emit(...ends, { kind: 'turn_end', outcome, model: this.model, usage: this.contextUsage() });
  }

  /** `promise`, or a rejection when it takes longer than `ms`. */
  private within<T>(ms: number, promise: Promise<T>): Promise<T> {
    let timer: NodeJS.Timeout | undefined;
    const late = new Promise<never>((_, reject) => (timer = setTimeout(() => reject(new Error(`agy did not answer in ${ms / 1000} s`)), ms)));
    return Promise.race([promise, late]).finally(() => clearTimeout(timer));
  }

  private request(method: string, params: unknown) {
    const id = this.nextId++;
    return new Promise<any>((resolve, reject) => {
      if (this.gone) return reject(new Error('The agy process ended'));
      this.waiting.set(id, { resolve, reject });
      this.transport.write(JSON.stringify({ jsonrpc: '2.0', id, method, params }));
    });
  }

  private notify(method: string, params: unknown) {
    this.transport.write(JSON.stringify({ jsonrpc: '2.0', method, params }));
  }

  /** The id goes back as the server sent it: a number or a text. */
  private respond(id: unknown, result: unknown) {
    this.transport.write(JSON.stringify({ jsonrpc: '2.0', id, result }));
  }

  private refuse(id: unknown, message: string) {
    this.transport.write(JSON.stringify({ jsonrpc: '2.0', id, error: { code: -32601, message } }));
  }

  /** One line from the server. Never throws: a line it cannot read (agy prints the sign-in link on stdout) or does not know gives no event, and what it said is never logged. */
  private receive(line: string) {
    let m: Wire;
    try {
      m = JSON.parse(line) as Wire;
    } catch {
      return;
    }
    try {
      this.watchSilence();
      if (typeof m.method === 'string' && m.id !== undefined) this.serverRequest(m.id, m.method, m.params);
      else if (typeof m.method === 'string') this.emit(...this.translate(m.method, m.params));
      else if (m.id !== undefined) {
        const call = this.waiting.get(m.id);
        this.waiting.delete(m.id);
        if (m.error === undefined) call?.resolve(m.result);
        else call?.reject(Object.assign(new Error(`agy answered with an error: ${String(m.error?.message)}`), { code: m.error?.code }));
      }
    } catch (error) {
      log.error('an agy message could not be handled', error);
    }
  }

  private serverRequest(requestId: unknown, method: string, params: Wire) {
    if (method !== 'session/request_permission') return this.refuse(requestId, `Carrier does not serve ${method}`);
    const call: Wire = params?.toolCall ?? {};
    const { name, input } = callOf(call);
    const callId = String(call.toolCallId);
    this.ownerOf(callId); // the first word of a subagent can be this request
    if ((this.mcpPrefix !== undefined && name.startsWith(this.mcpPrefix)) || this.isInternal(name, input)) {
      const allow = (params?.options ?? []).find((o: Wire) => o.kind === 'allow_once' || o.kind === 'allow_always');
      if (allow !== undefined) return this.respond(requestId, { outcome: { outcome: 'selected', optionId: allow.optionId } });
    }
    const replies: Record<string, unknown> = {};
    const choices: ChatChoice[] = [];
    for (const option of (params?.options ?? []) as Wire[]) {
      const allow = option.kind === 'allow_once' || option.kind === 'allow_always';
      // a child is not offered what lasts: it would raise what it may do
      if (option.kind === 'allow_always' && this.child) continue;
      const id = String(option.optionId);
      replies[id] = { outcome: { outcome: 'selected', optionId: option.optionId } };
      choices.push({ id, label: String(option.name ?? id), allow });
    }
    if (choices.length === 0) return this.respond(requestId, { outcome: { outcome: 'cancelled' } });
    const approvalId = String(requestId);
    this.pending.set(approvalId, { requestId, replies, callId, deny: choices.find((choice) => !choice.allow)?.id ?? 'expired' });
    this.emit({ kind: 'approval', approvalId, tool: toolName(name), arg: argOf(input) ?? text(call.title), choices });
  }

  /** Whether a call only runs agy's own work: a message counts when it goes to an agent of this conversation, whoever of them sends it, and not to another conversation of the person's. */
  private isInternal(name: string, input: Wire | undefined) {
    if (name === 'manage_task') return TASK_ACTIONS.has(String(input?.Action));
    if (name === 'send_message') return input?.Recipient === this.nativeId || this.owners.has(String(input?.Recipient));
    return INTERNAL_TOOLS.has(name);
  }

  /** A call that ended with its request unanswered: agy gives up on a subagent's after a minute, and the card must not stay. */
  private expired(callId: string): ChatEvent[] {
    return [...this.pending].filter(([, ask]) => ask.callId === callId).map(([approvalId, ask]) => {
      this.pending.delete(approvalId);
      return { kind: 'approval_answered', approvalId, choiceId: ask.deny };
    });
  }

  /** The text agy has said since the last call or the turn's start, as one finished message after the thinking before it. */
  private flush() {
    const events: ChatEvent[] = [];
    if (this.thought.trim() !== '') events.push({ kind: 'reasoning', text: this.thought.trim() });
    if (this.answer_.trim() !== '') events.push({ kind: 'assistant', text: this.answer_.trim() });
    this.thought = '';
    this.answer_ = '';
    this.emit(...events);
  }

  private translate(method: string, params: Wire): ChatEvent[] {
    if (method !== 'session/update') return [];
    const update: Wire = params?.update ?? {};
    this.prompted = true;
    switch (update.sessionUpdate) {
      case 'agent_message_chunk': {
        const chunk = text(update.content?.text);
        if (chunk === undefined) return [];
        clearTimeout(this.settling);
        this.answer_ += chunk;
        return [...this.beginOwnReply(), { kind: 'delta', text: chunk }];
      }
      case 'agent_thought_chunk':
        clearTimeout(this.settling);
        this.thought += text(update.content?.text) ?? '';
        return this.beginOwnReply();
      case 'tool_call': {
        const callId = String(update.toolCallId);
        const { name, input } = callOf(update);
        const tool = toolName(name);
        const arg = argOf(input);
        const owner = this.ownerOf(callId);
        clearTimeout(this.settling);
        const begun = this.beginOwnReply();
        this.opened.set(callId, { tool, ...(owner !== undefined && { parentCallId: owner.callId }) });
        this.flush();
        const events: ChatEvent[] = [...begun, { kind: 'tool_start', callId, tool, ...(arg !== undefined && { arg }), ...(owner !== undefined && { parentCallId: owner.callId }) }];
        if (owner !== undefined) {
          events.push(...this.progress(owner, tool));
          if (SUBAGENT_TOOLS.has(name)) this.unheard.push(owner);
        } else if (SUBAGENT_TOOLS.has(name) && !this.subagents.some((s) => s.callId === callId)) events.push(this.launch(callId, update.rawInput));
        if (update.rawInput?.IsDaemon === true) {
          this.daemons.set(callId, { command: arg ?? tool, startedAt: Date.now(), ...(owner !== undefined && { parentTaskId: owner.taskId }) });
          events.push(this.backgroundEvent());
        }
        return events;
      }
      case 'tool_call_update': {
        const callId = String(update.toolCallId);
        // `pending` is a call waiting to be allowed and `in_progress` one that was: neither ends it
        if (update.status !== 'completed' && update.status !== 'failed') return [];
        const gaveUp = this.expired(callId);
        const call = this.opened.get(callId);
        // a command left running in the background says when it ends, after its turn did
        if (call === undefined && !this.daemons.has(callId)) return gaveUp;
        this.opened.delete(callId);
        const code = count(update.rawOutput?.exit_code ?? update.rawOutput?.exitCode);
        // agy says `completed` for a command that exited badly
        const status = update.status === 'failed' || (code !== undefined && code !== 0) ? 'err' : 'ok';
        const edits: Wire[] = (update.content ?? []).filter((c: Wire) => c?.type === 'diff' && typeof c.newText === 'string');
        const output = edits.length > 0 ? edits.flatMap((c) => lineDiff(text(c.oldText), c.newText)).join('\n') : text(update.rawOutput?.output) ?? text(update.rawOutput?.combinedOutput) ?? update.content?.map((c: Wire) => text(c?.content?.text)).find((t: unknown) => t !== undefined);
        const events: ChatEvent[] = [...gaveUp];
        if (call !== undefined) events.push({ kind: 'tool_end', callId, tool: toolName(callOf(update).name), status, ...(output !== undefined && { output: output.split('\n').slice(0, 200) }), ...(call.parentCallId !== undefined && { parentCallId: call.parentCallId }) });
        if (this.daemons.has(callId)) events.push(...this.daemonEnded(callId, status === 'err' ? 'failed' : 'completed'));
        const launched = this.subagents.find((s) => s.callId === callId);
        // a subagent that could not be started never reports
        if (launched !== undefined && status === 'err') events.push(...this.endSubagent(launched, 'failed', output));
        // a subagent reports by messaging the one that started it: that message is what it returned
        const owner = this.subagents.find((s) => s.callId === call?.parentCallId);
        if (owner !== undefined && status === 'err' && SUBAGENT_TOOLS.has(text(update.name) ?? '')) this.unheard.splice(this.unheard.lastIndexOf(owner), 1);
        if (owner !== undefined && status === 'ok' && callId.startsWith(`${owner.agyId}:`) && text(update.name) === 'send_message' && text(update.rawInput?.Recipient) === this.nativeId) events.push(...this.endSubagent(owner, 'completed', text(update.rawInput?.Message)));
        return events;
      }
      case 'usage_update':
        this.context = { used: count(update.used), size: count(update.size) };
        clearTimeout(this.settling);
        if (this.ownReply && this.opened.size === 0) this.settling = setTimeout(() => this.endOwnReply('ok'), OWN_REPLY_SETTLE_MS);
        return [];
      case 'available_commands_update':
        this.commands = (update.availableCommands ?? []).map((c: Wire) => ({ id: String(c.name), name: String(c.name), description: String(c.description ?? ''), ...(text(c.input?.hint) && { argumentHint: c.input.hint as string }), kind: BUILTIN_COMMANDS.has(String(c.name)) ? 'command' : 'skill' }));
        return [];
      case 'current_mode_update': {
        const mode = MODE_NAMES[String(update.currentModeId)];
        if (mode === undefined || mode === this.mode) return [];
        this.mode = mode;
        return [{ kind: 'option', id: 'permissionMode', value: mode }];
      }
      case 'session_info_update': {
        // agy writes a title from the first message, in the first turn; an update that carries none (or the same one again) says nothing
        const title = text(update.title);
        return title === undefined ? [] : [{ kind: 'title', title }];
      }
      default:
        return []; // config_option_update and whatever a newer agy adds
    }
  }

  /**
   * The subagent a call was made in, the main agent's own when a subagent of it launched the caller. agy puts the caller's id before the id of every call it makes
   * (`<id>:call_…`) and does not say which launch it belongs to, so the first call of an id binds it to the earliest launch that has not been heard from:
   * right for one subagent at a time, and for several that speak in the order they started.
   */
  private ownerOf(callId: string): Subagent | undefined {
    const at = callId.indexOf(':');
    if (at < 0) return undefined;
    const agyId = callId.slice(0, at);
    const bound = this.owners.get(agyId);
    if (bound !== undefined) return bound;
    this.unheard = this.unheard.filter((s) => !s.ended);
    const next = this.unheard.shift();
    if (next === undefined) return undefined;
    next.agyId ??= agyId;
    this.owners.set(agyId, next);
    return next;
  }

  /** A subagent starts: `Role` names it and `Prompt` is what it was asked. */
  private launch(callId: string, input: Wire | undefined): ChatEvent {
    const role = text(input?.Role);
    const title = (text(input?.Prompt)?.split('\n').find((line) => line.trim() !== '')?.trim() ?? role ?? 'Subagent').slice(0, 120);
    const subagent: Subagent = { callId, taskId: callId, ...(role !== undefined && { role }), title, startedAt: Date.now(), tools: 0, ended: false, reported: false };
    this.subagents.push(subagent);
    this.unheard.push(subagent);
    return this.taskEvent(subagent, 'started');
  }

  private progress(subagent: Subagent, tool: string): ChatEvent[] {
    if (subagent.ended) return [];
    subagent.tools++;
    return [{ kind: 'task', callId: subagent.callId, taskId: subagent.taskId, state: 'progress', lastTool: tool, tools: subagent.tools, ms: Date.now() - subagent.startedAt }];
  }

  private taskEvent(subagent: Subagent, state: 'started' | 'completed' | 'failed' | 'stopped', summary?: string): ChatEvent {
    return {
      kind: 'task', callId: subagent.callId, taskId: subagent.taskId, state, text: subagent.title, ...(subagent.role !== undefined && { agentType: subagent.role }), background: true,
      ...(state !== 'started' && { tools: subagent.tools, ms: Date.now() - subagent.startedAt, ...(summary !== undefined && summary.trim() !== '' && { summary }) }),
    };
  }

  /** A subagent ends. One whose turn ended before it reported can still report, and that is said once more with what it returned. */
  private endSubagent(subagent: Subagent, state: 'completed' | 'failed' | 'stopped', summary?: string): ChatEvent[] {
    const hasSummary = summary !== undefined && summary.trim() !== '';
    if (subagent.ended && (subagent.reported || !hasSummary)) return [];
    subagent.ended = true;
    subagent.reported = subagent.reported || hasSummary;
    return [this.taskEvent(subagent, state, summary)];
  }

  private endSubagents(state: 'completed' | 'failed' | 'stopped'): ChatEvent[] {
    return this.subagents.flatMap((s) => this.endSubagent(s, state));
  }

  /** Every command left running, as `background` says it. */
  private backgroundEvent(): ChatEvent {
    const tasks: BackgroundTask[] = [...this.daemons].map(([id, d]) => ({ id, kind: 'run_command', description: d.command, agentWork: false, ...(d.parentTaskId !== undefined && { parentTaskId: d.parentTaskId }) }));
    return { kind: 'background', tasks };
  }

  /** A command left running ended: it is kept as a process that ended, and no longer in the background. */
  private daemonEnded(callId: string, state: 'completed' | 'failed' | 'stopped'): ChatEvent[] {
    const daemon = this.daemons.get(callId);
    if (daemon === undefined) return [];
    this.daemons.delete(callId);
    return [{ kind: 'process', taskId: callId, state, taskType: 'run_command', text: daemon.command, ...(daemon.parentTaskId !== undefined && { parentTaskId: daemon.parentTaskId }), ms: Date.now() - daemon.startedAt }, this.backgroundEvent()];
  }

  private stopDaemons(): ChatEvent[] {
    return [...this.daemons.keys()].flatMap((callId) => this.daemonEnded(callId, 'stopped'));
  }

  /**
   * Ends a command left running. agy has one way to end them: a cancel of the session, which ends every command it runs, so all that were left end together.
   * A subagent cannot be stopped alone: the cancel would end the turn with it.
   */
  async stopTask(taskId: string) {
    if (!this.daemons.has(taskId)) throw new Error('Antigravity can stop a command left running, not a subagent on its own');
    this.notify('session/cancel', { sessionId: this.nativeId });
    this.emit(...this.stopDaemons());
  }

  /** The calls with no end when a turn ends: commands agy left running (a server it started with IsDaemon), which never say it. They end here, as running on, so none stays a call in progress for ever. */
  private leftOpen(cancelled: boolean): ChatEvent[] {
    const left = [...this.opened].map(([callId, call]): ChatEvent => ({ kind: 'tool_end', callId, tool: call.tool, status: cancelled ? 'err' : 'ok', output: [cancelled ? 'Stopped' : 'Left running in the background'], ...(call.parentCallId !== undefined && { parentCallId: call.parentCallId }) }));
    this.opened.clear();
    return left;
  }

  private contextUsage(): ChatUsage {
    return { ...(this.context.used !== undefined && { contextTokens: this.context.used }), ...(this.context.size !== undefined && { contextWindow: this.context.size }) };
  }

  /** The error agy saved as the last step of the turn that just ended, which it does not say on the wire: a quota that ran out ends the turn as if it had gone well. */
  private savedError() {
    const step = this.nativeId === undefined ? undefined : this.lastStep(this.nativeId);
    const isNew = step !== undefined && step.index > this.seenStep;
    if (isNew) this.seenStep = step.index;
    return isNew && step.error !== undefined ? agyErrorOf(step.error) : undefined;
  }

  /** Adds a `session/prompt` reply's token counts into the active turn's running total and keeps any context size it carried. */
  private accumulateUsage(result: Wire) {
    const raw: Wire = result?.usage ?? {};
    // agy's `inputTokens` leaves out what it read from the cache, and its `outputTokens` already holds the reasoning
    for (const [key, to] of [['inputTokens', 'inputTokens'], ['outputTokens', 'outputTokens'], ['cachedReadTokens', 'cacheReadInputTokens'], ['cachedWriteTokens', 'cacheCreationInputTokens'], ['thoughtTokens', 'thoughtTokens']] as const) {
      const value = count(raw[key]);
      if (value !== undefined) this.usage[to] = (this.usage[to] ?? 0) + value;
    }
    const used = count(result?.used);
    const size = count(result?.size);
    if (used !== undefined) this.context.used = used;
    if (size !== undefined) this.context.size = size;
  }

  private collectedUsage(): ChatUsage {
    return { ...this.usage, ...this.contextUsage() };
  }

  /** The reply of `session/prompt`: the end of the turn. */
  private finish(result: Wire) {
    this.flush();
    const reason = text(result?.stopReason);
    const left = this.leftOpen(reason === 'cancelled');
    // agy keeps the turn open while a subagent works, so one that has not reported when the turn ends is done; a cancel kills the commands it left running
    const ends = [...this.endSubagents(reason === 'cancelled' ? 'stopped' : reason === 'end_turn' ? 'completed' : 'failed'), ...(reason === 'cancelled' ? this.stopDaemons() : [])];
    this.accumulateUsage(result);
    const usage = this.collectedUsage();
    const events: ChatEvent[] = [];
    const saved = this.savedError();
    if (saved !== undefined && reason !== 'cancelled') events.push(saved);
    // `refusal` is agy's word for a turn it will not run: without an error saved with it, no reset or limit is claimed
    else if (reason === 'refusal') events.push({ kind: 'error', text: 'Antigravity refused the turn' });
    else if (reason !== 'end_turn' && reason !== 'cancelled') events.push({ kind: 'error', text: `The turn ended with "${reason ?? 'no reason'}"` });
    const outcome = reason === 'cancelled' ? 'interrupted' : events.length > 0 ? 'error' : 'ok';
    this.turning = false;
    clearTimeout(this.silence);
    this.emit(...left, ...ends, ...events, { kind: 'turn_end', outcome, model: this.model, usage });
  }
}
