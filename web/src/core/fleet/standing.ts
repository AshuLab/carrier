import type { SessionsReplies } from '../../../../src/client/connection/protocol.ts';
import type { LinkState } from '../../../../src/client/base/link.ts';
import type { ResourceState } from '../base/resource.ts';
import type { FleetConfig } from '../settings/roles.ts';
import type { Snapshot } from './epics/rows.ts';

export type FleetSetup = SessionsReplies['getEngineSetup'];
type Known = {
  link: LinkState;
  snapshot?: Snapshot;
  /** Fleet's settings as the sessions service reads them. */
  config: ResourceState<SessionsReplies['getEngineConfig']>;
  setup?: FleetSetup;
};
export type Missing = 'identity' | 'repos';
/** Where Fleet stands. `invalid` is a file it cannot read, `unknown` one nobody has read yet. */
export type Standing = { is: 'unknown' | 'notSet' | 'invalid' | 'ready' | 'running' | 'attention' } | { is: 'missing'; what: Missing[] };

/** Whether a role signs as somebody this machine does not have. */
function lacksIdentity({ agents, profiles }: FleetConfig, { login, forge }: FleetSetup): boolean {
  return [agents.author, agents.reviewer, agents.leadReviewer].some((role) => {
    const profile = role?.profile === undefined ? undefined : profiles[role.profile];
    if (profile?.kind === 'gh') return login === undefined;
    return profile?.kind === 'forge' && forge.agents.some(({ name }) => name === profile.agent) === false;
  });
}

export function fleetStanding({ link, snapshot, config, setup }: Known): Standing {
  if (config.refused?.code === 'config.problem') return { is: 'invalid' };
  if (config.value?.exists === false) return { is: 'notSet' };
  if (link.status === 'otherVersion') return { is: 'attention' };
  if (link.status === 'connected' && snapshot !== undefined) return { is: snapshot.problem === null ? 'running' : 'attention' };
  if (config.value === undefined) return { is: 'unknown' };
  const what: Missing[] = [];
  if (setup !== undefined && lacksIdentity(config.value.config, setup)) what.push('identity');
  if (config.value.config.repos.length === 0) what.push('repos');
  return what.length === 0 ? { is: 'ready' } : { is: 'missing', what };
}
/** Only one that has what it needs and does not run. */
export const canStartFleet = ({ is }: Standing) => is === 'ready';

export type FleetWork = { is: 'connecting' | 'running' | 'idle' | 'paused' | 'stopping' | 'stopped' | 'problem'; slots?: Snapshot['slots'] };
/** What Fleet is doing, with how many epics it works on at once. A stopped one has the places it had. */
export function fleetWork({ status }: LinkState, snapshot?: Snapshot): FleetWork {
  if (status === 'otherVersion') return { is: 'problem' };
  if (status === 'noService') return { is: 'stopped', ...(snapshot !== undefined && { slots: { busy: 0, total: snapshot.slots.total } }) };
  if (status !== 'connected' || snapshot === undefined) return { is: 'connecting' };
  const { problem, paused, stopping, slots } = snapshot;
  return { is: stopping ? 'stopping' : problem !== null ? 'problem' : paused ? 'paused' : slots.busy > 0 ? 'running' : 'idle', slots };
}
