import { existsSync, readFileSync, statSync } from 'node:fs';
import { homedir } from 'node:os';
import { join, resolve } from 'node:path';

/** `appId` is the number of the bot's GitHub App (public, never a key): kept only when it is up to 12 digits. */
export type ForgeAgent = { name: string; label?: string; appId?: string };

/** Same lookup order as Agent Forge: $AGENT_FORGE_CONFIG, the global registry, then ./agents.json. */
export function forgeRegistryPath(env: NodeJS.ProcessEnv = process.env, cwd = process.cwd()): string | undefined {
  if (env.AGENT_FORGE_CONFIG) return resolve(env.AGENT_FORGE_CONFIG);
  const global = join(env.XDG_CONFIG_HOME || join(homedir(), '.config'), 'agent-forge', 'agents.json');
  if (existsSync(global)) return global;
  const local = resolve(cwd, 'agents.json');
  return existsSync(local) ? local : undefined;
}

/** The agents Forge knows about (names only, never keys). Empty when there is no registry; throws when it is unreadable. */
export function readForgeAgents(path = forgeRegistryPath()): ForgeAgent[] {
  if (path === undefined || !existsSync(path)) return [];
  const parsed: unknown = JSON.parse(readFileSync(path, 'utf8'));
  const agents = (parsed as { agents?: unknown }).agents;
  if (!Array.isArray(agents)) return [];
  return agents.flatMap((agent: { name?: unknown; label?: unknown; appId?: unknown }) => {
    if (typeof agent?.name !== 'string') return [];
    const appId = typeof agent.appId === 'number' ? String(agent.appId) : agent.appId;
    return [{ name: agent.name, ...(typeof agent.label === 'string' ? { label: agent.label } : {}), ...(typeof appId === 'string' && /^\d{1,12}$/.test(appId) ? { appId } : {}) }];
  });
}

/** The registry's size beyond which it is not read: it holds a few names, so a bigger file is not one. */
const MAX_REGISTRY_BYTES = 1024 * 1024;

/**
 * What a client may know of the registry, for `listForgeAgents`: the agents (name, label, appId: an allowlist, so a key, a private-key path or any other field never leaves),
 * and whether a registry was found, none was, or it could not be read (not JSON, too large, unreadable). No word of the file is ever repeated.
 */
export function forgeAgentsOf(path = forgeRegistryPath()): { agents: ForgeAgent[]; registry: 'found' | 'none' | 'unreadable' } {
  if (path === undefined || !existsSync(path)) return { agents: [], registry: 'none' };
  try {
    if (statSync(path).size > MAX_REGISTRY_BYTES) return { agents: [], registry: 'unreadable' };
    return { agents: readForgeAgents(path), registry: 'found' };
  } catch {
    return { agents: [], registry: 'unreadable' };
  }
}
