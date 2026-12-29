import { mkdirSync, mkdtempSync, rmSync, writeFileSync } from 'node:fs';
import { tmpdir } from 'node:os';
import { join } from 'node:path';
import { createScopedLogger } from '@ashulab/universal-logger';
import { harnessLabel, plainAcpAgents, plainAcpNames, type ChatHarnessName, type PlainAcpAgent } from '../harnesses/names.ts';
import { ACCESS, staysInside } from './access.ts';
import { endGroup, resolveAgentBinary, spawnLines, type LineTransport } from './group.ts';
import { lineDiff } from './line-diff.ts';
import { ChatRefused, type ChatChoice, type ChatCommand, type ChatConversation, type ChatEvent, type ChatLaunch, type ChatOption, type ChatRunner, type ChatUsage } from './runner.ts';

// The adapter of the chat runner for the agents that speak the Agent Client Protocol as it is written: one JSON object per line over stdio
// (docs/research/acp-agents.md). What differs between two of them is an entry of `acpAgents`. Antigravity speaks it with extensions of its own and has its own adapter (`agy.ts`).

const log = createScopedLogger('sessions');

const START_LIMIT_MS = 45_000;
const CANCEL_LIMIT_MS = 15_000;
const RELEASE_LIMIT_MS = 3_000;
const SILENT_LIMIT_MS = 15 * 60_000;
const LEVEL_ORDER = ['none', 'minimal', 'low', 'medium', 'high', 'xhigh', 'max'];

type Wire = Record<string, any>;
/** The host's instructions: `file` holds `text` and is in `folder`, as an instructions file of GitHub Copilot. */
type Handed = { folder: string; file: string; text: string };
/** One step of the composer's access scale, by Carrier's name, and the agent's own settings that make it. */
type AcpMode = { id: 'plan' | 'default' | 'auto'; label: string; detail?: string; set: Record<string, string> };

export type AcpAgent = {
  harness: ChatHarnessName;
  /** What makes the binary speak the protocol, and hands over the host's instructions where only an argument does. */
  args: (instructions: Handed | undefined) => string[];
  /** The command that signs in. */
  login: string;
  modes: AcpMode[];
  /** The environment that hands over the host's instructions and makes the agent ask. */
  env: (instructions: Handed | undefined, env: NodeJS.ProcessEnv) => Record<string, string>;
  /** Whether a call is announced before its input is known, which comes with its first update. */
  lateInput: boolean;
  /** Whether a turn's reply counts that turn; a total of the whole conversation is left out. */
  turnUsage: boolean;
  /** Whether its title is one it wrote, and not the first message again. */
  titles: boolean;
  /** Whether it puts notices of its own in the answer, with no message id. */
  notices: boolean;
  /** The name of a call's tool, for an agent that says it apart from the kind and the title. */
  tool?: (wire: Wire) => string | undefined;
  /** The error of a session that has no provider to run on, for an agent that does not answer with the protocol's code. */
  notSetUp?: RegExp;
  /** Known only by the command that starts it: the host's instructions go before its first message, and what it takes is what it says it takes. */
  plain?: true;
  /** The sign-in methods that take the login the person already has; a session is asked for again after one. The others would start a login. */
  savedLogin?: string[];
};

const COPILOT_MODE = 'https://agentclientprotocol.com/protocol/session-modes#';

// left alone OpenCode and Kilo, which is made from it, edit and run commands unasked, which is not what the app says of `default`
const openCodeConfig = (instructions: Handed | undefined, own = {}) => JSON.stringify({ ...own, permission: { edit: 'ask', bash: 'ask' }, ...(instructions && { instructions: [instructions.file] }) });
function configIn(content: string | undefined): object {
  try {
    const read: unknown = JSON.parse(content ?? '{}');
    return typeof read === 'object' && read !== null ? read : {};
  } catch {
    log.warn('OPENCODE_CONFIG_CONTENT is not JSON, so OpenCode starts without it');
    return {};
  }
}
const GOOSE_TOOLS: Record<string, string> = { shell: 'Bash', write: 'Edit', edit: 'Edit' };

/** The step of an agent with no setting of its own that Carrier knows: nothing is asked of it, and what it asks reaches the person. */
const ASKS: AcpMode = { id: 'default', label: 'Ask', detail: 'What this agent asks reaches you; its own settings say when it asks.', set: {} };

function plainAgent(harness: PlainAcpAgent): AcpAgent {
  const { args, login }: { args: readonly string[]; login?: string } = plainAcpAgents[harness];
  return { harness, args: () => [...args], login: login ?? harness, modes: [ASKS], env: () => ({}), lateInput: true, turnUsage: false, titles: false, notices: false, plain: true };
}

export const acpAgents: Record<ChatHarnessName, AcpAgent> = {
  ...(Object.fromEntries(plainAcpNames.map((name) => [name, plainAgent(name)])) as Record<PlainAcpAgent, AcpAgent>),
  // the variable keeps it from opening the browser when there is no login to take
  'cursor-agent': { ...plainAgent('cursor-agent'), savedLogin: ['cursor_login'], env: () => ({ NO_OPEN_BROWSER: '1' }) },
  grok: { ...plainAgent('grok'), savedLogin: ['cached_token', 'xai.api_key'] },
  opencode: {
    harness: 'opencode',
    args: () => ['acp'],
    login: 'opencode auth login',
    modes: [{ id: 'plan', label: 'Plan', set: { mode: 'plan' } }, { id: 'default', label: 'Build', set: { mode: 'build' } }],
    // what is there is Carrier's too: the local model's server (`local-models.ts`), or the person's own
    env: (instructions, env) => ({ OPENCODE_CONFIG_CONTENT: openCodeConfig(instructions, configIn(env.OPENCODE_CONFIG_CONTENT)) }),
    lateInput: true,
    turnUsage: true,
    titles: true,
    notices: false,
  },
  copilot: {
    harness: 'copilot',
    args: () => ['--acp'],
    login: 'copilot login',
    modes: [
      { id: 'plan', label: 'Plan', set: { mode: `${COPILOT_MODE}plan`, allow_all: 'off' } },
      { id: 'default', label: 'Agent', set: { mode: `${COPILOT_MODE}agent`, allow_all: 'off' } },
      { id: 'auto', label: 'Assisted', set: { mode: `${COPILOT_MODE}agent`, allow_all: 'auto' } },
    ],
    env: (instructions, env): Record<string, string> => (instructions === undefined ? {} : { COPILOT_CUSTOM_INSTRUCTIONS_DIRS: [env.COPILOT_CUSTOM_INSTRUCTIONS_DIRS, instructions.folder].filter(Boolean).join(',') }),
    lateInput: false,
    turnUsage: false,
    titles: false,
    notices: true,
  },
  kilo: {
    harness: 'kilo',
    args: () => ['acp'],
    login: 'kilo auth login',
    modes: [{ id: 'plan', label: 'Plan', set: { mode: 'plan' } }, { id: 'default', label: 'Code', set: { mode: 'code' } }],
    env: (instructions) => ({ KILO_CONFIG_CONTENT: openCodeConfig(instructions) }),
    lateInput: true,
    turnUsage: true,
    titles: true,
    notices: false,
  },
  goose: {
    harness: 'goose',
    args: () => ['acp'],
    login: 'goose configure',
    modes: [{ id: 'default', label: 'Approve', set: { mode: 'approve' } }, { id: 'auto', label: 'Smart approve', set: { mode: 'smart_approve' } }],
    // left alone it does everything unasked; the variable replaces its list of instruction files, whose default is the first two
    env: (instructions, env) => ({ GOOSE_MODE: 'approve', ...(instructions && { CONTEXT_FILE_NAMES: JSON.stringify([...namesIn(env.CONTEXT_FILE_NAMES), instructions.file]) }) }),
    lateInput: false,
    turnUsage: true,
    titles: true,
    notices: false,
    tool: (wire) => {
      const name = text(wire._meta?.goose?.toolCall?.toolName);
      return name === undefined ? undefined : (GOOSE_TOOLS[name] ?? name);
    },
    notSetUp: /GOOSE_PROVIDER|GOOSE_MODEL/,
  },
  qwen: {
    harness: 'qwen',
    args: (instructions) => ['--acp', '--approval-mode', 'default', ...(instructions ? ['--append-system-prompt', instructions.text] : [])],
    login: 'qwen',
    modes: [{ id: 'plan', label: 'Plan', set: { mode: 'plan' } }, { id: 'default', label: 'Default', set: { mode: 'default' } }, { id: 'auto', label: 'Auto', set: { mode: 'auto' } }],
    env: () => ({}),
    lateInput: true,
    turnUsage: false,
    titles: true,
    notices: false,
    // an MCP tool is announced as its own `ToolCall`, and the request says which one it is
    tool: (wire) => (/^mcp__/.test(wire._meta?.toolName) ? wire._meta.toolName : undefined),
  },
};

/** The person's own list of Goose's instruction files, else Goose's default. */
function namesIn(value: string | undefined): string[] {
  try {
    const names = JSON.parse(value ?? '') as unknown;
    if (Array.isArray(names)) return names.map(String);
  } catch {}
  return ['.goosehints', 'AGENTS.md'];
}

export type AcpDeps = {
  resolve: (harness: ChatHarnessName, command: string | undefined, env: NodeJS.ProcessEnv) => string;
  spawn: (binary: string, options: { cwd: string; env: NodeJS.ProcessEnv; args: string[] }) => LineTransport;
  startLimitMs?: number;
  cancelLimitMs?: number;
  silentLimitMs?: number;
};

export const realAcpDeps: AcpDeps = {
  resolve: resolveAgentBinary,
  spawn: spawnLines,
};

export function acpChatRunner(agent: AcpAgent, deps: AcpDeps = realAcpDeps): ChatRunner {
  const label = harnessLabel[agent.harness];
  return {
    async open({ fork, command, env, ...args }) {
      let binary: string;
      try {
        binary = deps.resolve(agent.harness, command, env);
      } catch {
        if (command === undefined) throw new ChatRefused('agent.notInstalled', `${label} is not installed: there is no "${agent.harness}" on the path`, { agent: label });
        throw new ChatRefused('agent.commandNotRunnable', `${label} is not installed: "${command}" cannot be run`, { agent: label, command });
      }
      if (fork !== undefined) throw new ChatRefused('agent.forkFailed', `${label} cannot fork a conversation`, { agent: label });
      const conversation = new AcpConversation(agent, deps, binary, args.child ?? false, args.probe ?? false);
      try {
        await conversation.start({ ...args, env });
      } catch (error) {
        await conversation.close();
        if (error instanceof ChatRefused) throw error;
        log.error(`${agent.harness} could not be started`, error);
        throw args.resume === undefined ? new ChatRefused('agent.startFailed', `${label} could not be started`, { agent: label }) : new ChatRefused('agent.resumeFailed', `${label} could not resume that conversation`, { agent: label });
      }
      return conversation;
    },
  };
}

const text = (value: unknown) => (typeof value === 'string' && value !== '' ? value : undefined);
const count = (value: unknown) => (typeof value === 'number' && Number.isFinite(value) ? value : undefined);
/** A select's values can come in groups. */
const valuesOf = (option: Wire | undefined): Wire[] => (option?.options ?? []).flatMap((o: Wire) => (Array.isArray(o.options) ? o.options : [o]));
/** The levels low to high; one that is not a level (OpenCode's `default`) goes first. */
const byLevel = (a: Wire, b: Wire) => LEVEL_ORDER.indexOf(String(a.value)) - LEVEL_ORDER.indexOf(String(b.value));

/** The app's name for each kind of call of the protocol, so a transcript reads the same on every provider. */
const KIND_NAMES: Record<string, string> = { execute: 'Bash', edit: 'Edit', read: 'Read', search: 'Grep', fetch: 'WebFetch' };
/** Goose names its choices by their kind. */
const CHOICES: Record<string, string> = { allow_once: 'Allow once', allow_always: 'Always allow', reject_once: 'Reject', reject_always: 'Always reject' };
const ARG_KEYS = ['command', 'pattern', 'query', 'url', 'filePath', 'file_path', 'path'];

function argOf(call: Wire) {
  const input: Wire = typeof call.rawInput === 'object' && call.rawInput !== null ? call.rawInput : {};
  return ARG_KEYS.map((key) => text(input[key])).find((v) => v !== undefined) ?? text(call.locations?.[0]?.path) ?? Object.values(input).map(text).find((v) => v !== undefined);
}

/** The files an edit says it changes. */
function pathsOf(call: Wire): unknown[] {
  const diffs = (Array.isArray(call.content) ? call.content : []).filter((c: Wire) => c?.type === 'diff');
  const input: Wire = typeof call.rawInput === 'object' && call.rawInput !== null ? call.rawInput : {};
  return [...(call.locations ?? []).map((l: Wire) => l?.path), ...diffs.map((c: Wire) => c.path), ...['filePath', 'file_path', 'path'].filter((key) => key in input).map((key) => input[key])];
}

type Call = { wire: Wire; tool: string; started: boolean };

class AcpConversation implements ChatConversation {
  nativeId: string | undefined;
  commands: ChatCommand[] = [];
  private agent: AcpAgent;
  private deps: AcpDeps;
  private binary: string;
  private child: boolean;
  private probe: boolean;
  private label: string;
  /** Whether the agent can delete a conversation: a probe leaves none behind. */
  private deletes = false;
  private listeners: ((event: ChatEvent) => void)[] = [];
  private endListeners: (() => void)[] = [];
  private transport: LineTransport | undefined;
  /** The folder of the host's instructions. */
  private folder: string | undefined;
  private cwd = '';
  /** Whether Carrier answers the changes of files inside the folder: the step between asking and the agent's own judgement, which no agent of the table has. */
  private edits = false;
  private nextId = 1;
  private waiting = new Map<number, { resolve: (result: any) => void; reject: (error: Error) => void }>();
  private pending = new Map<string, { requestId: unknown; choices: ChatChoice[]; callId: string }>();
  private configs: Wire[] = [];
  /** The tools of the sessions MCP as each agent names them, to the name the app draws. */
  private ownTools = new Map<string, string>();
  private calls = new Map<string, Call>();
  private answer_ = '';
  private thought = '';
  private context: ChatUsage = {};
  private turning = false;
  private invoked = false;
  /** The host's instructions that go before the first message, for an agent with no place for them. */
  private preface: string | undefined;
  /** Whether the models came in the older field of the protocol, which has a request of its own to change them. */
  private olderModels = false;
  mcpProblem: string | undefined;
  /** Whether the agent said or did anything in this turn. */
  private said = false;
  private spoke = false;
  private closing = false;
  private gone = false;
  private stopping: Promise<void> | undefined;
  private silence: NodeJS.Timeout | undefined;

  constructor(agent: AcpAgent, deps: AcpDeps, binary: string, child: boolean, probe: boolean) {
    this.agent = agent;
    this.deps = deps;
    this.binary = binary;
    this.child = child;
    this.probe = probe;
    this.label = harnessLabel[agent.harness];
  }

  async start({ folder, resume, options: chosen = {}, launch = {}, env, mcp, instructions }: { folder: string; resume?: string; options?: Record<string, string>; launch?: ChatLaunch; env: NodeJS.ProcessEnv; mcp?: { serverName: string; url: string; token: string; tools?: string[] }; instructions?: string }) {
    this.cwd = folder;
    const handed = instructions === undefined || this.agent.plain ? undefined : this.write(instructions);
    if (this.agent.plain && resume === undefined) this.preface = instructions;
    const agentEnv = { ...env, ...this.agent.env(handed, env) };
    for (const tool of mcp?.tools ?? []) {
      const name = `mcp__${mcp!.serverName}__${tool}`;
      for (const as of [name, ...['-', '_', '__'].map((between) => `${mcp!.serverName}${between}${tool}`)]) this.ownTools.set(as, name);
    }
    this.transport = this.deps.spawn(this.binary, { cwd: folder, env: agentEnv, args: [...this.agent.args(handed), ...(launch.launchArgs ?? [])] });
    this.transport.onLine((line) => this.receive(line));
    this.transport.onExit(() => this.ended());
    const limit = this.deps.startLimitMs ?? START_LIMIT_MS;
    const hello = await this.within(limit, this.request('initialize', { protocolVersion: 1, clientCapabilities: {} }));
    this.deletes = hello?.agentCapabilities?.sessionCapabilities?.delete !== undefined;
    // over the pipe, so that the token is in neither `argv` nor a file
    const takesMcp = !this.agent.plain || hello?.agentCapabilities?.mcpCapabilities?.http === true;
    if (mcp !== undefined && !takesMcp) this.mcpProblem = `${this.label} takes no MCP server over HTTP`;
    const mcpServers = mcp === undefined || !takesMcp ? [] : [{ type: 'http', name: mcp.serverName, url: mcp.url, headers: [{ name: 'Authorization', value: `Bearer ${mcp.token}` }] }];
    const params = { cwd: folder, mcpServers };
    const resumes = hello?.agentCapabilities?.sessionCapabilities?.resume !== undefined ? 'session/resume' : 'session/load';
    const opened = () => this.within(limit, resume === undefined ? this.request('session/new', params) : this.request(resumes, { sessionId: resume, ...params }));
    let session: Wire;
    try {
      session = await opened().catch(async (error) => {
        const saved = this.agent.savedLogin?.find((id) => (hello?.authMethods ?? []).some((method: Wire) => method.id === id));
        if (error.code !== -32000 || saved === undefined) throw error;
        await this.within(limit, this.request('authenticate', { methodId: saved })).catch(() => {
          throw error;
        });
        return opened();
      });
    } catch (error) {
      if ((error as { code?: unknown }).code === -32000 || this.agent.notSetUp?.test((error as Error).message)) throw new ChatRefused('agent.notLoggedIn', `${this.label} is not logged in; run "${this.agent.login}" once to log in`, { agent: this.label });
      throw error;
    }
    this.nativeId = resume ?? text(session?.sessionId);
    this.configs = session?.configOptions ?? this.configs;
    if (session?.models?.availableModels !== undefined && this.config('model') === undefined) {
      this.olderModels = true;
      this.configs = [...this.configs, { id: 'model', category: 'model', currentValue: session.models.currentModelId, options: session.models.availableModels.map((m: Wire) => ({ value: m.modelId, name: m.name })) }];
    }
    for (const id of ['model', 'effort', 'permissionMode']) {
      const value = chosen[id];
      if (value === undefined || value === '') continue;
      const offered = this.options.find((o) => o.id === id)?.values.some((v) => v.id === value) === true;
      // a level belongs to a model, and an agent retires models; an access that is gone still refuses, as another could let the agent do more
      if (!offered && (id === 'effort' || (id === 'model' && resume !== undefined))) {
        log.warn('an agent does not offer what a conversation was asked to run on', { harness: this.agent.harness, option: id, value });
        continue;
      }
      await this.within(limit, this.setOption(id, value));
    }
  }

  private write(instructions: string) {
    this.folder = mkdtempSync(join(tmpdir(), 'carrier-acp-'));
    mkdirSync(join(this.folder, '.github', 'instructions'), { recursive: true });
    const file = join(this.folder, '.github', 'instructions', 'carrier.instructions.md');
    writeFileSync(file, `---\napplyTo: "**"\n---\n${instructions}\n`, { mode: 0o600 });
    return { folder: this.folder, file, text: instructions };
  }

  get process() {
    return this.transport?.pid === undefined ? undefined : { pid: this.transport.pid, pgid: this.transport.pid, command: this.binary };
  }

  private config(category: string) {
    return this.configs.find((o) => o.category === category);
  }

  get options(): ChatOption[] {
    const model = this.config('model');
    const effort = this.config('thought_level');
    const levels = valuesOf(effort).toSorted(byLevel).map((o) => ({ id: String(o.value), label: String(o.name ?? o.value) }));
    const current = (id: string) => String(this.configs.find((o) => o.id === id)?.currentValue);
    const modes = this.agent.modes.filter((mode) => Object.entries(mode.set).every(([id, value]) => valuesOf(this.configs.find((o) => o.id === id)).some((o) => o.value === value)));
    const steps = modes.flatMap(({ set: _, ...step }) => (step.id === 'default' ? [step, { id: 'acceptEdits', label: 'Accept edits' }] : [step]));
    const mode = modes.find((m) => Object.entries(m.set).every(([id, value]) => current(id) === value));
    return [
      // settings of the agent's own that are none of ours (its `/allow-all`) are said as such, never as one that asks
      ...(modes.length > 0 ? [{ id: 'permissionMode', label: 'Permission mode', values: [...steps, ...(mode === undefined ? [{ id: 'custom', label: 'Custom' }] : [])], current: mode?.id === 'default' && this.edits ? 'acceptEdits' : (mode?.id ?? 'custom') }] : []),
      ...(model === undefined ? [] : [{ id: 'model', label: 'Model', values: valuesOf(model).map((o) => ({ id: String(o.value), label: String(o.name ?? o.value), ...(o.value === model.currentValue && { efforts: levels.map((l) => l.id) }) })), current: String(model.currentValue) }]),
      ...(levels.length > 0 ? [{ id: 'effort', label: 'Reasoning effort', values: levels, current: String(effort!.currentValue) }] : []),
    ];
  }

  /** Takes the settings as the agent says them now, and says which of ours changed. */
  private read(configs: Wire[] | undefined) {
    if (configs === undefined) return;
    const before = new Map(this.options.map((o) => [o.id, o.current]));
    const older = this.olderModels && !configs.some((o) => o.category === 'model') ? [this.config('model')!] : [];
    this.configs = [...configs, ...older];
    this.emit(...this.options.flatMap((o): ChatEvent[] => (before.get(o.id) === o.current ? [] : [{ kind: 'option', id: o.id, value: o.current }])));
  }

  async setOption(id: string, value: string) {
    const option = this.options.find((o) => o.id === id);
    if (option === undefined) throw new ChatRefused('agent.option.unknown', `There is no option "${id}"`, { option: id });
    if (!option.values.some((v) => v.id === value)) throw new ChatRefused('agent.option.valueUnknown', `"${value}" is not a value of ${id}`, { value, option: id });
    if (value === 'custom' && id === 'permissionMode') return;
    if (id === ACCESS) this.edits = false; // off while it changes: a request that comes meanwhile is asked
    const set = id === ACCESS ? this.agent.modes.find((m) => m.id === (value === 'acceptEdits' ? 'default' : value))!.set : { [String(this.config(id === 'model' ? 'model' : 'thought_level')!.id)]: value };
    for (const [configId, to] of Object.entries(set)) {
      if (this.configs.find((o) => o.id === configId)?.currentValue === to) continue;
      const result = this.olderModels && id === 'model' ? await this.request('session/set_model', { sessionId: this.nativeId, modelId: to }) : await this.request('session/set_config_option', { sessionId: this.nativeId, configId, value: to });
      this.read(result?.configOptions ?? this.configs.map((o) => (o.id === configId ? { ...o, currentValue: to } : o)));
    }
    if (id !== ACCESS || (value !== 'acceptEdits' && option.current !== 'acceptEdits')) return;
    this.edits = value === 'acceptEdits';
    this.emit({ kind: 'option', id, value });
  }

  send(message: string, command?: ChatCommand) {
    this.turning = true;
    this.spoke = true;
    this.said = false;
    this.invoked = command !== undefined;
    this.answer_ = '';
    this.thought = '';
    this.watchSilence();
    const prompt = command === undefined ? message : `/${command.name}${message === '' ? '' : ` ${message}`}`;
    const preface = command === undefined ? this.preface : undefined;
    if (preface !== undefined) this.preface = undefined;
    this.request('session/prompt', { sessionId: this.nativeId, prompt: [...(preface === undefined ? [] : [{ type: 'text', text: preface }]), { type: 'text', text: prompt }] }).then(
      (result) => this.finish(result),
      (error: Error & { code?: number }) => {
        if (this.closing || !this.turning) return;
        log.error(`${this.agent.harness} did not run the turn`, undefined, { code: error.code });
        this.endTurn('error', error.code === -32000 ? `${this.label} is not logged in; run "${this.agent.login}" once to log in` : `${this.label} did not run the turn: ${error.message.slice(0, 300)}`);
      },
    );
  }

  private finish(result: Wire) {
    if (this.closing || !this.turning) return;
    const reason = text(result?.stopReason);
    const raw: Wire = this.agent.turnUsage ? (result?.usage ?? {}) : {};
    const usage: ChatUsage = { ...this.context };
    for (const [from, to] of [['inputTokens', 'inputTokens'], ['outputTokens', 'outputTokens'], ['cachedReadTokens', 'cacheReadInputTokens'], ['cachedWriteTokens', 'cacheCreationInputTokens'], ['thoughtTokens', 'thoughtTokens']] as const) {
      const value = count(raw[from]);
      if (value !== undefined) usage[to] = value;
    }
    if (reason === 'cancelled') return this.endTurn('interrupted', undefined, usage);
    // OpenCode 1.x ends a turn its model refused as if it had gone well, with nothing said
    if (reason === 'end_turn' && !this.said && !this.invoked) return this.endTurn('error', `${this.label} ended the turn without an answer. Its model may have refused it: try another model, or update ${this.label}`, usage);
    if (reason === 'end_turn') return this.endTurn('ok', undefined, usage);
    this.endTurn('error', reason === 'refusal' ? `${this.label} refused the turn` : `The turn ended with "${reason ?? 'no reason'}"`, usage);
  }

  private endTurn(outcome: 'ok' | 'interrupted' | 'error', error?: string, usage: ChatUsage = this.context) {
    this.turning = false;
    clearTimeout(this.silence);
    this.flush();
    const left = [...this.calls].flatMap(([callId, call]): ChatEvent[] => [...this.begin(callId, call), { kind: 'tool_end', callId, tool: call.tool, status: outcome === 'ok' ? 'ok' : 'err' }]);
    this.calls.clear();
    const model = text(this.config('model')?.currentValue);
    this.emit(...left, ...(error === undefined ? [] : [{ kind: 'error' as const, text: error }]), { kind: 'turn_end', outcome, ...(model !== undefined && { model }), ...(Object.keys(usage).length > 0 && { usage }) });
  }

  answer(approvalId: string, choiceId: string) {
    const ask = this.pending.get(approvalId);
    if (ask === undefined) throw new ChatRefused('agent.approval.notPending', 'That approval is not pending any more');
    if (!ask.choices.some((c) => c.id === choiceId)) throw new ChatRefused('agent.approval.choiceUnknown', 'That is not one of the choices');
    this.pending.delete(approvalId);
    this.emit({ kind: 'approval_answered', approvalId, choiceId });
    this.respond(ask.requestId, { outcome: { outcome: 'selected', optionId: choiceId } });
  }

  interrupt(): Promise<void> {
    if (!this.turning) return Promise.resolve();
    return (this.stopping ??= this.stop().finally(() => (this.stopping = undefined)));
  }

  private async stop() {
    this.denyPending();
    this.notify('session/cancel', { sessionId: this.nativeId });
    const limit = this.deps.cancelLimitMs ?? CANCEL_LIMIT_MS;
    for (let waited = 0; this.turning && !this.closing && waited < limit; waited += 50) await new Promise((resolve) => setTimeout(resolve, 50));
    if (!this.turning || this.closing) return;
    log.warn('an agent did not end a cancelled turn in time', { harness: this.agent.harness });
    await this.close();
    this.endTurn('interrupted', `${this.label} did not stop in time, so its process was ended`);
    for (const listener of this.endListeners) listener();
  }

  async close() {
    if (this.closing) return;
    this.closing = true;
    clearTimeout(this.silence);
    this.denyPending();
    this.rejectWaiting();
    if (this.spoke && !this.gone) {
      // ends the commands it runs, which can be in a process group of their own
      this.notify('session/cancel', { sessionId: this.nativeId });
      await this.within(RELEASE_LIMIT_MS, this.request('session/close', { sessionId: this.nativeId })).catch(() => log.warn('an agent did not close its session', { harness: this.agent.harness }));
    } else if (this.probe && this.deletes && !this.gone && this.nativeId !== undefined) {
      await this.within(RELEASE_LIMIT_MS, this.request('session/delete', { sessionId: this.nativeId })).catch(() => log.warn('an agent did not delete the conversation of a probe', { harness: this.agent.harness }));
    }
    this.gone = true;
    if (this.transport?.pid !== undefined) await endGroup(this.transport.pid);
    this.removeFolder();
  }

  private removeFolder() {
    if (this.folder !== undefined) rmSync(this.folder, { recursive: true, force: true });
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
    for (const call of this.waiting.values()) call.reject(new Error('The agent process ended'));
    this.waiting.clear();
  }

  private ended() {
    this.gone = true;
    clearTimeout(this.silence);
    this.rejectWaiting();
    if (this.closing) return;
    this.removeFolder();
    if (this.turning) this.endTurn('error', `The ${this.label} process ended`);
    else this.emit({ kind: 'error', text: `The ${this.label} process ended` });
    for (const listener of this.endListeners) listener();
  }

  /** A turn that says nothing for too long is stopped, unless a call runs or a request waits for the person. */
  private watchSilence() {
    clearTimeout(this.silence);
    if (!this.turning || this.closing) return;
    this.silence = setTimeout(() => {
      if (this.pending.size > 0 || this.calls.size > 0) return this.watchSilence();
      this.emit({ kind: 'error', text: `${this.label} stopped answering, so the turn was ended` });
      void this.interrupt();
    }, this.deps.silentLimitMs ?? SILENT_LIMIT_MS);
    this.silence.unref();
  }

  private within<T>(ms: number, promise: Promise<T>): Promise<T> {
    let timer: NodeJS.Timeout | undefined;
    const late = new Promise<never>((_, reject) => (timer = setTimeout(() => reject(new Error(`the agent did not answer in ${ms / 1000} s`)), ms)));
    return Promise.race([promise, late]).finally(() => clearTimeout(timer));
  }

  private write_(message: Wire) {
    this.transport?.write(JSON.stringify({ jsonrpc: '2.0', ...message }));
  }

  private request(method: string, params: unknown) {
    const id = this.nextId++;
    return new Promise<any>((resolve, reject) => {
      if (this.gone) return reject(new Error('The agent process ended'));
      this.waiting.set(id, { resolve, reject });
      this.write_({ id, method, params });
    });
  }

  private notify(method: string, params: unknown) {
    this.write_({ method, params });
  }

  private respond(id: unknown, result: unknown) {
    this.write_({ id, result });
  }

  /** Never throws, and what it cannot read is never logged. */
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
      else if (m.method === 'session/update') this.update(m.params?.update ?? {});
      else if (m.id !== undefined) {
        const call = this.waiting.get(m.id);
        this.waiting.delete(m.id);
        if (m.error === undefined) call?.resolve(m.result);
        else call?.reject(Object.assign(new Error([m.error?.message, text(m.error?.data) ?? text(m.error?.data?.details)].filter(Boolean).join(': ')), { code: m.error?.code }));
      }
    } catch (error) {
      log.error('a message of an agent could not be handled', error, { harness: this.agent.harness });
    }
  }

  private serverRequest(requestId: unknown, method: string, params: Wire) {
    if (method !== 'session/request_permission') return this.write_({ id: requestId, error: { code: -32601, message: `Carrier does not serve ${method}` } });
    const asked: Wire = params?.toolCall ?? {};
    const callId = String(asked.toolCallId);
    const call = this.calls.get(callId);
    const changed = (asked.kind ?? call?.wire.kind) === 'edit' ? [...pathsOf(call?.wire ?? {}), ...pathsOf(asked)] : [];
    if (call !== undefined) {
      call.wire = { ...call.wire, ...asked, title: call.wire.title, rawInput: asked.rawInput ?? call.wire.rawInput };
      this.emit(...this.begin(callId, call));
    }
    const offered = (params?.options ?? []) as Wire[];
    const once = offered.find((o) => o.kind === 'allow_once');
    // the name is the one the call was announced with: the request leaves out the server
    if (call !== undefined && once !== undefined && [...this.ownTools.values()].includes(call.tool)) return this.respond(requestId, { outcome: { outcome: 'selected', optionId: once.optionId } });
    if (once !== undefined && this.edits && this.options.find((o) => o.id === ACCESS)?.current === 'acceptEdits' && staysInside(this.cwd, changed)) return this.respond(requestId, { outcome: { outcome: 'selected', optionId: once.optionId } });
    const choices = offered
      // a child is not offered what lasts: it would raise what it may do
      .filter((o) => !(o.kind === 'allow_always' && this.child))
      .map((o): ChatChoice => ({ id: String(o.optionId), label: CHOICES[o.name] ?? String(o.name ?? o.optionId), allow: o.kind === 'allow_once' || o.kind === 'allow_always', ...(o.kind === 'allow_always' && { lasts: true as const }) }));
    if (choices.length === 0) return this.respond(requestId, { outcome: { outcome: 'cancelled' } });
    const approvalId = String(requestId);
    this.pending.set(approvalId, { requestId, choices, callId });
    this.emit({ kind: 'approval', approvalId, tool: call?.tool ?? this.toolOf(asked), arg: argOf(asked) ?? text(asked.title), choices });
  }

  /** Only a call the agent did not say the kind of can be one of the sessions MCP: the title of a command is what it runs. */
  private toolOf(wire: Wire) {
    const name = this.agent.tool?.(wire) ?? text(wire.name) ?? text(wire.title) ?? 'tool';
    return KIND_NAMES[String(wire.kind)] ?? this.ownTools.get(name) ?? name;
  }

  /** The start of a call, said once, when what it was given is known. */
  private begin(callId: string, call: Call): ChatEvent[] {
    if (call.started) return [];
    call.started = true;
    if (this.agent.tool?.(call.wire) !== undefined) call.tool = this.toolOf(call.wire);
    const arg = argOf(call.wire);
    return [{ kind: 'tool_start', callId, tool: call.tool, ...(arg !== undefined && { arg }) }];
  }

  /** The text said since the last call, as one finished message after the thinking before it. */
  private flush() {
    const events: ChatEvent[] = [];
    if (this.thought.trim() !== '') events.push({ kind: 'reasoning', text: this.thought.trim() });
    if (this.answer_.trim() !== '') events.push({ kind: 'assistant', text: this.answer_.trim() });
    this.thought = '';
    this.answer_ = '';
    this.emit(...events);
  }

  private update(update: Wire) {
    switch (update.sessionUpdate) {
      case 'available_commands_update':
        this.commands = (update.availableCommands ?? []).map((c: Wire) => ({ id: String(c.name), name: String(c.name), description: String(c.description ?? ''), ...(text(c.input?.hint) && { argumentHint: c.input.hint as string }), kind: 'command' }));
        return;
      case 'config_option_update':
        return this.read(update.configOptions);
      case 'session_info_update': {
        const title = text(update.title);
        if (title !== undefined && this.agent.titles) this.emit({ kind: 'title', title });
        return;
      }
      case 'usage_update': {
        const [used, size] = [count(update.used), count(update.size)];
        this.context = { ...(used !== undefined && { contextTokens: used }), ...(size !== undefined && { contextWindow: size }) };
        return;
      }
    }
    // a conversation that is loaded says all of it again, and it is already stored
    if (!this.turning) return;
    switch (update.sessionUpdate) {
      case 'agent_message_chunk': {
        const chunk = text(update.content?.text);
        if (chunk === undefined || (this.agent.notices && update.messageId === undefined && /^(Warning|Info): /.test(chunk))) return;
        this.said = true;
        this.answer_ += chunk;
        return this.emit({ kind: 'delta', text: chunk });
      }
      case 'agent_thought_chunk':
        this.said = true;
        this.thought += text(update.content?.text) ?? '';
        return;
      case 'tool_call': {
        this.said = true;
        this.flush();
        const call: Call = { wire: update, tool: this.toolOf(update), started: false };
        this.calls.set(String(update.toolCallId), call);
        if (!(this.agent.lateInput && update.status === 'pending')) this.emit(...this.begin(String(update.toolCallId), call));
        return;
      }
      case 'tool_call_update':
        return this.callUpdate(update);
    }
  }

  private callUpdate(update: Wire) {
    const callId = String(update.toolCallId);
    const call = this.calls.get(callId);
    if (call === undefined) return;
    call.wire = { ...call.wire, ...update };
    this.emit(...this.begin(callId, call));
    if (update.status !== 'completed' && update.status !== 'failed') return;
    this.calls.delete(callId);
    // a call that ended with its request unanswered: the card must not stay
    for (const [approvalId, ask] of this.pending) {
      if (ask.callId !== callId) continue;
      this.pending.delete(approvalId);
      this.emit({ kind: 'approval_answered', approvalId, choiceId: ask.choices.find((c) => !c.allow)?.id ?? 'expired' });
    }
    const raw: Wire = update.rawOutput ?? {};
    const code = count(raw.metadata?.exit) ?? count((Array.isArray(raw.contents) ? raw.contents : []).find((c: Wire) => c?.type === 'shell_exit')?.exitCode);
    const content: Wire[] = update.content ?? [];
    const edits = content.filter((c) => c?.type === 'diff' && typeof c.newText === 'string');
    const output = edits.length > 0 ? edits.flatMap((c) => lineDiff(text(c.oldText), c.newText)).join('\n') : content.map((c) => text(c?.content?.text)).find((t) => t !== undefined)?.replace(/\n?<shellId: \d+ completed with exit code \d+>$/, '');
    this.emit({ kind: 'tool_end', callId, tool: call.tool, status: update.status === 'failed' || (code !== undefined && code !== 0) ? 'err' : 'ok', ...(text(output) && { output: output!.split('\n').slice(0, 200) }) });
  }
}
