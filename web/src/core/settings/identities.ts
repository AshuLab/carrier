import type { SessionsRequest } from '../../../../src/client/connection/protocol.ts';
import type { FleetConfig, RoleName } from './roles.ts';

// The GitHub accounts a role can sign as. A profile of the settings names one; several can name the same.

export type Identity = Extract<SessionsRequest, { cmd: 'createEngineConfig' }>['author']['identity'];
/** One text for each: `gh`, or `bot:` and its name. */
export const identityKey = (identity: Identity) => (identity.kind === 'gh' ? 'gh' : `bot:${identity.agent}`);
export const identityAt = (key: string): Identity => (key === 'gh' ? { kind: 'gh' } : { kind: 'forge', agent: key.slice('bot:'.length) });
/** The one a profile names; undefined when the settings have no such profile. */
export const identityOfProfile = ({ profiles }: Pick<FleetConfig, 'profiles'>, profile: string | undefined): Identity | undefined => (profile === undefined || !Object.hasOwn(profiles, profile) ? undefined : (profiles[profile] as Identity));

export type Signer = { role: RoleName | { name: string }; /** Absent for everywhere. */ repo?: string; /** Its place in Settings. */ path: string };
/** Every role that signs as an identity: the ones of everywhere, and what each repository sets of its own. */
export function signersOf(config: FleetConfig, key: string): Signer[] {
  const { agents, repos } = config;
  const signs = (profile: string | undefined) => {
    const identity = identityOfProfile(config, profile);
    return identity !== undefined && identityKey(identity) === key;
  };
  const roles = ['author', 'reviewer', 'leadReviewer'] as const;
  return [
    ...roles.filter((role) => signs(agents[role]?.profile)).map((role): Signer => ({ role, path: `roles/${role}` })),
    ...Object.entries(agents.extraReviewers ?? {}).filter(([, { profile }]) => signs(profile)).map(([at, { name }]): Signer => ({ role: { name }, path: `roles/${at}` })),
    ...repos.flatMap(({ name: repo, agents: own }) => [
      ...roles.filter((role) => signs(own?.[role]?.profile)).map((role): Signer => ({ role, repo, path: `watching/${encodeURIComponent(repo)}/${role}` })),
      ...Object.values(own?.extraReviewers ?? {}).filter(({ profile }) => signs(profile)).map(({ name }): Signer => ({ role: { name }, repo, path: `watching/${encodeURIComponent(repo)}` })),
    ]),
  ];
}
