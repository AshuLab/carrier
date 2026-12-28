import type { CatalogState } from '../../../../src/client/host/catalog.ts';

export type AgentAccount = { name: string; harness: string; label: string; icon?: string; color?: string };

/** The account an agent of a session runs on, as the person set it up; by its own name while the machine does not say. */
export function accountOfAgent(offers: CatalogState['offers'], agent: string): AgentAccount {
  const found = offers?.agents.find(({ name }) => name === agent);
  const account = offers?.accounts.find(({ name }) => name === found?.account);
  return { name: agent, harness: found?.harness ?? agent, ...account, label: account?.displayName ?? agent };
}
