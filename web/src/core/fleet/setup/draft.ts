import type { SessionsRequest } from '../../../../../src/client/connection/protocol.ts';
import type { Missing } from '../standing.ts';
import { hasIdentity, identitiesOf, isSameIdentity, type SetupFacts } from './facts.ts';
import type { Identity } from '../../settings/identities.ts';

export const MOST_REPOS = 500;
/** Whether Fleet signs as the person or as bots, whose reviews can approve. */
export type Mode = 'me' | 'bots';
export type SetupRole = 'author' | 'reviewer' | 'lead';
export type SetupDraft = { mode: Mode; identities: Record<SetupRole, Identity>; accounts: Record<SetupRole, string | undefined>; /** Whether there is a lead reviewer. */ lead: boolean; repos: string[] };
type Creation = Omit<Extract<SessionsRequest, { cmd: 'createEngineConfig' }>, 'id' | 'cmd'>;

/** Each role takes the first the one before it did not. */
function spread<Value>(options: Value[], isSame: (one: Value, other: Value) => boolean): Record<SetupRole, Value | undefined> {
  const not = (taken: Value | undefined) => options.find((option) => taken === undefined || isSame(option, taken) === false) ?? options[0];
  const author = options[0];
  const reviewer = not(author);
  return { author, reviewer, lead: not(reviewer) };
}
const mine: Identity = { kind: 'gh' };
export function identitiesFor(mode: Mode, facts: SetupFacts): SetupDraft['identities'] {
  const { author, reviewer, lead } = spread(mode === 'bots' ? identitiesOf(facts) : [mine], isSameIdentity);
  return { author: author ?? mine, reviewer: reviewer ?? mine, lead: lead ?? mine };
}
const accountsFor = ({ accounts }: SetupFacts) => spread(accounts.map(({ name }) => name), (one, other) => one === other);

export const firstDraft = (facts: SetupFacts, mode: Mode = facts.forge.agents.length > 0 ? 'bots' : 'me'): SetupDraft => ({
  mode, identities: identitiesFor(mode, facts), accounts: accountsFor(facts), lead: false, repos: [],
});

/** The draft with what this machine still has: what is gone gives way to what would be chosen now. */
export function reconciled(draft: SetupDraft, facts: SetupFacts): SetupDraft {
  const start = firstDraft(facts, draft.mode);
  const identity = (role: SetupRole) => (draft.identities[role].kind === 'gh' || hasIdentity(facts, draft.identities[role]) ? draft.identities[role] : start.identities[role]);
  const account = (role: SetupRole) => (facts.accounts.some(({ name }) => name === draft.accounts[role]) ? draft.accounts[role] : start.accounts[role]);
  return {
    ...draft,
    identities: { author: identity('author'), reviewer: identity('reviewer'), lead: identity('lead') },
    accounts: { author: account('author'), reviewer: account('reviewer'), lead: account('lead') },
    repos: draft.repos.filter((repo) => facts.repos.includes(repo)),
  };
}

const rolesOf = ({ lead }: SetupDraft): SetupRole[] => ['author', 'reviewer', ...(lead ? (['lead'] as const) : [])];
/** What Fleet will still need to start; it can be set up without it. */
export const stillMissing = (draft: SetupDraft, facts: SetupFacts): Missing[] => [
  ...(rolesOf(draft).every((role) => hasIdentity(facts, draft.identities[role])) ? [] : (['identity'] as const)),
  ...(draft.repos.length === 0 ? (['repos'] as const) : []),
];
/** One identity for two roles: GitHub lets that reviewer comment and not approve. */
export const canOnlyComment = ({ identities, lead }: SetupDraft): SetupRole[] => [
  ...(isSameIdentity(identities.author, identities.reviewer) ? (['reviewer'] as const) : []),
  ...(lead && isSameIdentity(identities.author, identities.lead) ? (['lead'] as const) : []),
];

/** What the host is asked to write; undefined while a role has no account that is ready, which it would refuse. */
export function creationOf(draft: SetupDraft, facts: SetupFacts): Creation | undefined {
  const isReady = rolesOf(draft).every((role) => facts.accounts.some(({ name }) => name === draft.accounts[role]));
  if (isReady === false || draft.repos.length > MOST_REPOS) return undefined;
  const role = (name: SetupRole) => ({ identity: draft.identities[name], provider: draft.accounts[name]! });
  return { author: role('author'), reviewer: role('reviewer'), ...(draft.lead && { leadReviewer: role('lead') }), repos: draft.repos };
}
