import type { ListedProject, SessionsReplies, SessionsRequest } from '../../../connection/protocol.ts';
import type { FleetSetup } from '../standing.ts';

export type Identity = Extract<SessionsRequest, { cmd: 'createEngineConfig' }>['author']['identity'];
type Account = SessionsReplies['providers']['accounts'][number];
/** What this machine has to set Fleet up with. */
export type SetupFacts = { login?: string; forge: FleetSetup['forge']; accounts: Pick<Account, 'name' | 'harness' | 'displayName'>[]; repos: string[] };

export function setupFacts(setup: FleetSetup | undefined, accounts: Account[], projects: ListedProject[]): SetupFacts {
  const repos = new Set(projects.flatMap(({ repo }) => repo ?? []));
  return {
    login: setup?.login,
    forge: setup?.forge ?? { installed: false, registry: 'unreadable', agents: [] },
    accounts: accounts.filter(({ found, state }) => found && (state === 'ready' || state === 'unknown')),
    repos: [...repos].sort((one, other) => one.localeCompare(other, undefined, { sensitivity: 'base' })),
  };
}

export const isSameIdentity = (one: Identity, other: Identity) => one.kind === other.kind && (one.kind === 'gh' || (other.kind === 'forge' && one.agent === other.agent));
/** Who a role can sign as: the bots, then the person's own login. */
export const identitiesOf = ({ forge }: SetupFacts): Identity[] => [...forge.agents.map(({ name }): Identity => ({ kind: 'forge', agent: name })), { kind: 'gh' }];
export const hasIdentity = (facts: SetupFacts, identity: Identity) => (identity.kind === 'gh' ? facts.login !== undefined : facts.forge.agents.some(({ name }) => name === identity.agent));
