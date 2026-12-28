import type { SessionsReplies } from '../../../../src/client/connection/protocol.ts';
import { identityKey, identityOfProfile } from './identities.ts';

// Who does each part of Fleet's work, for every repository or as one changes it, and what is missing for it to work.

type Read = SessionsReplies['getEngineConfig'];
export type FleetConfig = Extract<Read, { exists: true }>['config'];
type Agents = FleetConfig['agents'];
type RepoAgents = NonNullable<FleetConfig['repos'][number]['agents']>;

export type RoleName = 'author' | 'reviewer' | 'leadReviewer';
export type RoleFields = { profile?: string; provider?: string; model?: string; effort?: string; persona?: { name?: string; prompt?: string } };
export type RoleProblem = 'noIdentity' | 'identityMissing' | 'noAccount' | 'accountMissing' | 'noModel';
export type RoleRow = {
  /** The role, or the key of an extra reviewer. */
  key: RoleName | string;
  extra: boolean;
  /** What it runs with. */
  value: RoleFields;
  /** What the repository sets itself; the rest is the one of everywhere. */
  own: RoleFields;
  problems: RoleProblem[];
};

export const roleEfforts = ['low', 'medium', 'high', 'xhigh', 'max'];
const names = ['author', 'reviewer', 'leadReviewer'] as const;

function fieldsOf(role: RoleFields | undefined): RoleFields {
  const { profile, provider, model, effort, persona } = role ?? {};
  return Object.fromEntries(Object.entries({ profile, provider, model, effort, persona }).filter(([, value]) => value !== undefined && value !== '')) as RoleFields;
}

function problemsOf({ profile, provider, model }: RoleFields, config: FleetConfig, accounts: string[]): RoleProblem[] {
  const identity: RoleProblem[] = profile === undefined ? ['noIdentity'] : Object.hasOwn(config.profiles, profile) ? [] : ['identityMissing'];
  const account: RoleProblem[] = provider === undefined ? ['noAccount'] : accounts.includes(provider) ? [] : ['accountMissing'];
  return [...identity, ...account, ...(model === undefined ? (['noModel'] as const) : [])];
}

/** The roles of everywhere, or of one repository. With no lead reviewer there is no row of it; `accounts` are the names that exist. */
export function roleRows(config: FleetConfig, accounts: string[], repo?: string): RoleRow[] {
  const agents: Agents = config.agents;
  const mine: RepoAgents = config.repos.find(({ name }) => name === repo)?.agents ?? {};
  const rowOf = (key: string, extra: boolean, everywhere: RoleFields | undefined, changed?: RoleFields): RoleRow => {
    const own = fieldsOf(changed);
    const value = { ...fieldsOf(everywhere), ...own };
    return { key, extra, value, own, problems: problemsOf(value, config, accounts) };
  };
  return [
    ...names.flatMap((name) => (agents[name] === undefined ? [] : [rowOf(name, false, agents[name] as RoleFields, mine[name] as RoleFields | undefined)])),
    ...Object.entries(mine.extraReviewers ?? agents.extraReviewers ?? {}).map(([key, reviewer]) => rowOf(key, true, reviewer as RoleFields)),
  ];
}

/** Whether a repository has the extra reviewers of everywhere, a list of its own or none. */
export function repoExtras(config: FleetConfig, repo: string): 'everywhere' | 'own' | 'none' {
  const own = config.repos.find(({ name }) => name === repo)?.agents?.extraReviewers;
  if (own === undefined) return 'everywhere';
  return Object.keys(own).length === 0 ? 'none' : 'own';
}

/** The profiles of the author and the reviewer when both work as one account: GitHub does not let it approve its own pull request. */
export function sharedAccount(config: Pick<FleetConfig, 'profiles'>, rows: RoleRow[]): { author: string; reviewer: string } | undefined {
  const [author, reviewer] = (['author', 'reviewer'] as const).map((key) => rows.find((row) => row.key === key));
  if (author === undefined || reviewer === undefined || rolesSharing(config, rows, author).includes(reviewer) === false) return undefined;
  return { author: author.value.profile!, reviewer: reviewer.value.profile! };
}

/** The other roles that work as the same account. Two profiles can name one. */
export function rolesSharing(config: Pick<FleetConfig, 'profiles'>, rows: RoleRow[], { key, value }: RoleRow): RoleRow[] {
  const accountOf = (profile: string | undefined) => {
    const identity = identityOfProfile(config, profile);
    return identity && identityKey(identity);
  };
  const mine = accountOf(value.profile);
  return mine === undefined ? [] : rows.filter((row) => row.key !== key && accountOf(row.value.profile) === mine);
}

/** A key for a new reviewer: its name in lowercase letters, digits and hyphens, one no other has. */
export function keyFor(name: string, taken: string[]): string {
  const plain = name.normalize('NFD').replace(/\p{M}/gu, '').toLowerCase().replace(/[^a-z\d]+/g, '-').replace(/^[^a-z]+|-+$/g, '').slice(0, 36) || 'reviewer';
  let key = plain;
  for (let at = 2; taken.includes(key); at++) key = `${plain}-${at}`;
  return key;
}
