import { carrierHome, providersPathOf } from '../config/places.ts';
import { providersProblem, readProvidersFile, runtimeOf, type Account, type Providers } from '../config/providers.ts';
import { configDirVariable, isChatHarness } from '../harnesses/names.ts';
import type { ChatAgent } from './config.ts';
import { ChatRefused } from './runner.ts';

/** `providers.json` as it is now: the sessions service reads it each time it needs an account, so an edit reaches it with no restart (ADR 0020). */
export function readAccounts(folder = carrierHome()): Providers {
  const read = readProvidersFile(folder);
  if (read.ok === false) throw new ChatRefused('providers.invalid', providersProblem(folder, read.errors), { path: providersPathOf(folder) });
  return read.providers;
}

/** The agents a chat can start with: a list, or a function that gives it each time it is asked. */
export type ChatAgents = ChatAgent[] | (() => ChatAgent[]);

/**
 * The agents of `sessions.json` when it lists some; else one per account of `providers.json`, named as the account. Read now, so an account added in Settings is there with no restart.
 * Each takes its account's default model and effort where it names none. With no list, a wrong `providers.json` is refused, naming the key; with one, it is refused where the account is needed.
 */
export function chatAgentsOf(configured: ChatAgent[] | undefined): ChatAgent[] {
  if (configured === undefined) return Object.entries(readAccounts()).map(([name, account]) => withDefaults({ name, account: name }, account));
  const read = readProvidersFile(carrierHome());
  return configured.map((agent) => withDefaults(agent, read.ok ? read.providers[agent.account] : undefined));
}

function withDefaults(agent: ChatAgent, account: Account | undefined): ChatAgent {
  const model = agent.model === undefined && agent.options?.model === undefined ? account?.model : undefined;
  const effort = agent.options?.effort === undefined ? account?.effort : undefined;
  return { ...agent, ...(model !== undefined && { model }), ...(effort !== undefined && { options: { ...agent.options, effort } }) };
}

/** What a chat agent runs with: its account's harness, binary, compaction and launch arguments, and login, the login as the environment the CLI reads it from. Refuses, naming the account, one that is missing. */
export function chatAccount(providers: Providers, agent: ChatAgent, env: NodeJS.ProcessEnv = {}) {
  const found = providers[agent.account];
  if (found === undefined) throw new ChatRefused('providers.accountMissing', `The chat agent "${agent.name}" names the account "${agent.account}", which is not in providers.json`, { agent: agent.name, account: agent.account });
  const { harness, configDir, provider } = found;
  const { command, ...launch } = runtimeOf(found);
  // Antigravity and the chat harnesses have no variable for their folder: they read the login of the user
  return { harness, command, launch, configDir, provider, env: configDir === undefined || harness === 'agy' || isChatHarness(harness) ? env : { ...env, [configDirVariable[harness]]: configDir } };
}
