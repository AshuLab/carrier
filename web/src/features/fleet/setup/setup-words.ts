import * as copy from '../../../../../src/client/copy/copy.generated.ts';
import { stillMissing, type SetupDraft, type SetupRole } from '../../../core/fleet/setup/draft.ts';
import { isSameIdentity, type SetupFacts } from '../../../core/fleet/setup/facts.ts';
import type { SetupOutcome } from '../../../core/fleet/setup/setup.ts';
import type { Missing } from '../../../core/fleet/standing.ts';
import type { Identity } from '../../../core/settings/identities.ts';

const locale = navigator.language;

export const roleWords: Record<SetupRole, { title: string; detail: string }> = {
  author: { title: copy.fleetSetupRoleAuthor(locale), detail: copy.fleetSetupRoleAuthorDetail(locale) },
  reviewer: { title: copy.fleetSetupRoleReviewer(locale), detail: copy.fleetSetupRoleReviewerDetail(locale) },
  lead: { title: copy.fleetSetupLeadTitle(locale), detail: copy.fleetSetupLeadDetail(locale) },
};
export const rolesOf = ({ lead }: SetupDraft): SetupRole[] => (lead ? ['author', 'reviewer', 'lead'] : ['author', 'reviewer']);
export const missingWords: Record<Missing, string> = { identity: copy.fleetStoppedNoIdentity(locale), repos: copy.fleetStoppedNoRepos(locale) };

/** Who an identity is, and how it reads in a list of them. */
export const signerName = (identity: Identity, { login }: SetupFacts) => (identity.kind === 'forge' ? identity.agent : (login ?? copy.fleetSetupMeTitleNoLogin(locale)));
export const signerChoice = (identity: Identity, { login }: SetupFacts) =>
  identity.kind === 'forge' ? identity.agent : login === undefined ? copy.fleetSetupMeNoLoginOption(locale) : copy.fleetSetupMeTitle(locale, { login });
export const accountName = (name: string | undefined, { accounts }: SetupFacts) => accounts.find((one) => one.name === name)?.displayName || name || '';

/** What was chosen, a line for each, and whether it is all that Fleet needs of it. */
export function summaryRows(draft: SetupDraft, facts: SetupFacts): { title: string; detail: string; isReady: boolean }[] {
  const { identities: { author, reviewer, lead }, accounts, mode, repos } = draft;
  const missing = stillMissing(draft, facts);
  const hasAccounts = facts.accounts.length > 0;
  const provider = accountName(accounts.lead, facts);
  return [
    {
      title: copy.fleetSetupSummaryIdentity(locale),
      detail: missing.includes('identity') ? copy.fleetSetupSummaryNeedsLogin(locale)
        : isSameIdentity(author, reviewer) ? copy.fleetSetupSummaryActsAs(locale, { identity: signerName(author, facts) })
        : copy.fleetSetupSummaryActsAsRoles(locale, { author: signerName(author, facts), reviewer: signerName(reviewer, facts) }),
      isReady: missing.includes('identity') === false,
    },
    {
      title: copy.fleetSetupSummaryProviders(locale),
      detail: hasAccounts ? copy.fleetSetupSummaryProvidersDetail(locale, { author: accountName(accounts.author, facts), reviewer: accountName(accounts.reviewer, facts) }) : copy.fleetSetupProviderNoneTitle(locale),
      isReady: hasAccounts,
    },
    ...(draft.lead && hasAccounts ? [{
      title: copy.fleetSetupLeadTitle(locale),
      detail: mode === 'bots' ? copy.fleetSetupSummaryLeadDetailAs(locale, { provider, identity: signerName(lead, facts) }) : copy.fleetSetupSummaryLeadDetail(locale, { provider }),
      isReady: true,
    }] : []),
    { title: copy.fleetSetupSummaryRepos(locale), detail: repos.length === 0 ? copy.fleetSetupReposNone(locale) : copy.fleetSetupSummaryReposDetail(locale, { count: repos.length }), isReady: repos.length > 0 },
  ];
}
export function summaryLead(draft: SetupDraft, facts: SetupFacts): string {
  const [first] = stillMissing(draft, facts);
  return facts.accounts.length === 0 ? copy.fleetSetupSummaryLeadNoProvider(locale) : first ? `${missingWords[first]}.` : copy.fleetSetupSummaryLead(locale);
}

/** Why the file was not made. */
export function outcomeWords(outcome: SetupOutcome): { title: string; detail: string } | undefined {
  switch (outcome.is) {
    case 'created': return undefined;
    case 'alreadySetUp': return { title: copy.fleetCreateAlreadyTitle(locale), detail: copy.fleetCreateAlreadyDetail(locale) };
    case 'refused': return { title: copy.fleetCreateTitle(locale), detail: copy.fleetCreateRefusedDetail(locale, { reason: `${outcome.path}: ${outcome.problem}.` }) };
    case 'olderService': return { title: copy.lifecycleSessionsServiceOlderTitle(locale), detail: copy.lifecycleSessionsServiceOlderLine(locale) };
    case 'failed': return { title: copy.fleetCreateTitle(locale), detail: outcome.error?.message ?? '' };
  }
}
