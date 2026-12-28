import type { LocalProvider } from './local.ts';

/** The agent CLIs Fleet can run; each is also the name of its binary. */
export const harnessNames = ['claude', 'codex', 'agy'] as const;
export type HarnessName = (typeof harnessNames)[number];

/**
 * The agents of the ACP registry that Carrier runs by the protocol alone, by the name of their binary: what makes it speak the protocol, and the command that signs in where it is not the binary itself.
 * To add one, add it here and to `harnesses` of `ProvidersPage.swift`. One whose binary has a name others use (`bob`, `nova`, `cortex`) stays out: the person gives its path on an `acp` account.
 */
export const plainAcpAgents = {
  'cursor-agent': { label: 'Cursor', args: ['acp'], login: 'cursor-agent login' },
  grok: { label: 'Grok', args: ['--no-auto-update', 'agent', 'stdio'], login: 'grok login' },
  muse: { label: 'Muse Code', args: ['acp'], login: 'muse login' },
  gemini: { label: 'Gemini', args: ['--acp'] },
  kimi: { label: 'Kimi', args: ['acp'], login: 'kimi login' },
  droid: { label: 'Droid', args: ['exec', '--output-format', 'acp'] },
  'kiro-cli': { label: 'Kiro', args: ['acp'], login: 'kiro-cli login' },
  cline: { label: 'Cline', args: ['--acp'], login: 'cline auth' },
  auggie: { label: 'Auggie', args: ['--acp'], login: 'auggie auth login' },
  devin: { label: 'Devin', args: ['acp'] },
  junie: { label: 'Junie', args: ['--acp=true'] },
  'vibe-acp': { label: 'Mistral Vibe', args: [], login: 'vibe --setup' },
  'amp-acp': { label: 'Amp', args: [], login: 'amp login' },
  'pi-acp': { label: 'Pi', args: [], login: 'pi' },
  qodercli: { label: 'Qoder', args: ['--acp'] },
  codebuddy: { label: 'CodeBuddy', args: ['--acp'] },
  'code-acp': { label: 'MiniMax Code', args: ['acp'] },
  'deepagents-acp': { label: 'DeepAgents', args: [] },
  'glm-acp-agent': { label: 'GLM Agent', args: [] },
  autohand: { label: 'Autohand Code', args: ['--acp'] },
  'corust-agent-acp': { label: 'Corust Agent', args: [] },
  'crow-cli': { label: 'Crow', args: ['acp'] },
  dimcode: { label: 'DimCode', args: ['acp'] },
  dirac: { label: 'Dirac', args: ['--acp'] },
  harn: { label: 'Harn', args: ['serve', 'acp'] },
  kimchi: { label: 'Kimchi', args: ['--mode', 'acp'] },
  sigit: { label: 'siGit Code', args: [] },
  stakpak: { label: 'Stakpak', args: ['acp'] },
  vtcode: { label: 'VT Code', args: ['acp'] },
  /** Any other: the account's `command` is its binary and its `launchArgs` what makes it speak the protocol. */
  acp: { label: 'ACP agent', args: [] },
} as const satisfies Record<string, { label: string; args: readonly string[]; login?: string }>;
export type PlainAcpAgent = keyof typeof plainAcpAgents;
export const plainAcpNames = Object.keys(plainAcpAgents) as PlainAcpAgent[];

/** The agent CLIs only a chat can run, over the Agent Client Protocol (`src/sessions/acp.ts`); each is also the name of its binary. The first ones have settings of their own there. */
export const chatHarnessNames = ['opencode', 'copilot', 'kilo', 'goose', 'qwen', ...plainAcpNames] as const;
export type ChatHarnessName = (typeof chatHarnessNames)[number];

/** What an account of `providers.json` can run. */
export const accountHarnessNames = [...harnessNames, ...chatHarnessNames] as const;
export type AccountHarness = (typeof accountHarnessNames)[number];
export const isChatHarness = (harness: string): harness is ChatHarnessName => (chatHarnessNames as readonly string[]).includes(harness);

/** The environment variable that points each CLI at its config folder (what an option's `configDir` sets). Antigravity has none. */
export const configDirVariable = { claude: 'CLAUDE_CONFIG_DIR', codex: 'CODEX_HOME' } as const;

const plain = <T>(value: (name: PlainAcpAgent) => T) => Object.fromEntries(plainAcpNames.map((name) => [name, value(name)])) as Record<PlainAcpAgent, T>;

export const harnessLabel: Record<AccountHarness, string> = { ...plain((name) => plainAcpAgents[name].label), claude: 'Claude', codex: 'Codex', agy: 'Antigravity', opencode: 'OpenCode', copilot: 'Copilot', kilo: 'Kilo', goose: 'Goose', qwen: 'Qwen' };

/** Who serves the model when the config names no provider. */
export const nativeProvider: Record<HarnessName, string> = { claude: 'Anthropic', codex: 'OpenAI', agy: 'Antigravity' };

/** The local servers a harness can be pointed at. Antigravity has no setting for it (docs/research/antigravity.md). */
export const localProvidersOf: Record<AccountHarness, readonly LocalProvider[]> = { ...plain(() => []), claude: ['lmstudio', 'ollama'], codex: ['lmstudio', 'ollama'], agy: [], opencode: [], copilot: [], kilo: [], goose: [], qwen: [] };
