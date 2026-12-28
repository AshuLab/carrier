import { accountHarnessNames, localProvidersOf, plainAcpAgents } from '../../../../src/harnesses/names.ts';
import type { SessionsReplies } from '../../../../src/client/connection/protocol.ts';
import type { ChecksState } from '../machine/checks.ts';

type Providers = SessionsReplies['providers'];
export type AgentAccount = Providers['accounts'][number];
export type Agent = { harness: AgentAccount['harness']; version?: string; accounts: AgentAccount[] };
export type Agents = {
  situation: 'looking' | 'noAnswer' | 'choose' | 'signIn' | 'install';
  /** The ones a session can start with. One whose sign-in nobody could read, or that no account has yet, is not in the way. */
  ready: Agent[];
  signedOut: Agent[];
  /** The ones that are not on this machine. */
  others: Agent[];
  /** The local servers that are running with a model to offer. */
  servers: Providers['servers'];
};
const none = { ready: [], signedOut: [], others: [], servers: [] };

/** The ones Carrier knows best go first. */
const known = [...accountHarnessNames].sort((one, other) => Number(one in plainAcpAgents) - Number(other in plainAcpAgents));
/** The agents that take the models of a local server; OpenCode reads them by itself. */
export const localAgents = [...known.filter((harness) => localProvidersOf[harness].length > 0), 'opencode' as const];

/** What the agents step shows, from what the service says of this machine. */
export function agentsOf(providers: ChecksState['providers']): Agents {
  if (providers === undefined) return { situation: 'looking', ...none };
  if (providers === 'noAnswer' || providers.problem !== undefined) return { situation: 'noAnswer', ...none };
  const agents = known.map((harness) => {
    const accounts = providers.accounts.filter((one) => one.harness === harness && one.found);
    const unadded = accounts.length === 0 ? providers.unadded.find((one) => one.harness === harness) : undefined;
    const is = accounts.length === 0 ? (unadded ? 'ready' : 'missing') : accounts.some(({ state }) => state !== 'signedOut') ? 'ready' : 'signedOut';
    return { is, harness, version: accounts[0]?.version ?? unadded?.version, accounts };
  });
  const [ready, signedOut, others] = ['ready', 'signedOut', 'missing'].map((state) => agents.filter(({ is }) => is === state).map(({ is: _, ...agent }) => agent)) as [Agent[], Agent[], Agent[]];
  return {
    situation: ready.length > 0 ? 'choose' : signedOut.length > 0 ? 'signIn' : 'install',
    ready, signedOut, others,
    servers: providers.servers.filter(({ running, models }) => running && models.length > 0),
  };
}

/** The account a new session opens on when the agent is chosen; one that no account has yet gets one of its own name. */
export const startAccount = ({ harness, accounts }: Agent): string => (accounts.find(({ state }) => state === 'ready') ?? accounts.find(({ state }) => state !== 'signedOut'))?.name ?? harness;
