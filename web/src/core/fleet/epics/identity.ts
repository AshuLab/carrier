import type { FleetConfig } from '../../settings/roles.ts';
import type { Run } from './history.ts';

/** Who a session acted as, by Fleet's settings of now: the bot, absent for a person's own login and when it is not known, and how hard it thought when it ran on the role's model. */
export function identityOf({ role: name, profile: acted, agent }: Run, config: FleetConfig | undefined): { bot?: string; effort?: string } {
  const role = config?.agents[name];
  const key = acted ?? role?.profile;
  const profile = key === undefined ? undefined : config?.profiles[key];
  const isUnknown = Boolean(acted) && profile === undefined; // a profile the settings no longer have still has its name
  return { bot: profile?.kind === 'forge' ? profile.agent : isUnknown ? acted! : undefined, effort: role?.model !== undefined && role.model === agent.model ? role.effort : undefined };
}
