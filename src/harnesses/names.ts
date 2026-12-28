import type { LocalProvider } from './local.ts';

/** The agent CLIs Fleet can run; each is also the name of its binary. */
export const harnessNames = ['claude', 'codex', 'agy'] as const;
export type HarnessName = (typeof harnessNames)[number];

/** The agent CLIs only a chat can run, over the Agent Client Protocol (`src/sessions/acp.ts`); each is also the name of its binary. */
export const chatHarnessNames = ['opencode', 'copilot', 'kilo', 'goose', 'qwen'] as const;
export type ChatHarnessName = (typeof chatHarnessNames)[number];

/** What an account of `providers.json` can run. */
export const accountHarnessNames = [...harnessNames, ...chatHarnessNames] as const;
export type AccountHarness = (typeof accountHarnessNames)[number];
export const isChatHarness = (harness: string): harness is ChatHarnessName => (chatHarnessNames as readonly string[]).includes(harness);

/** The environment variable that points each CLI at its config folder (what an option's `configDir` sets). Antigravity has none. */
export const configDirVariable = { claude: 'CLAUDE_CONFIG_DIR', codex: 'CODEX_HOME' } as const;

export const harnessLabel: Record<AccountHarness, string> = { claude: 'Claude Code', codex: 'Codex', agy: 'Antigravity', opencode: 'OpenCode', copilot: 'Copilot', kilo: 'Kilo', goose: 'Goose', qwen: 'Qwen' };

/** Who serves the model when the config names no provider. */
export const nativeProvider: Record<HarnessName, string> = { claude: 'Anthropic', codex: 'OpenAI', agy: 'Antigravity' };

/** The local servers a harness can be pointed at. Antigravity has no setting for it (docs/research/antigravity.md). */
export const localProvidersOf: Record<AccountHarness, readonly LocalProvider[]> = { claude: ['lmstudio', 'ollama'], codex: ['lmstudio', 'ollama'], agy: [], opencode: [], copilot: [], kilo: [], goose: [], qwen: [] };
