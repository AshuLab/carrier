import * as copy from '../../../../../src/client/copy/copy.generated.ts';
import { sharedAccount, type FleetConfig, type RoleName, type RoleProblem, type RoleRow } from '../../../core/settings/roles.ts';

const locale = navigator.language;
export const isRole = (key: string): key is RoleName => key === 'author' || key === 'reviewer' || key === 'leadReviewer';

export const roleName = ({ key, extra }: Pick<RoleRow, 'key' | 'extra'>, config: FleetConfig, repo?: string) => {
  if (extra === false) return copy.rolesRole(locale, { which: key as RoleName });
  const own = config.repos.find(({ name }) => name === repo)?.agents?.extraReviewers;
  return (own ?? config.agents.extraReviewers)?.[key]?.name ?? key;
};

export function problemWords(problem: RoleProblem, { value: { profile = '', provider = '' } }: RoleRow): string {
  const words: Record<RoleProblem, string> = {
    identityMissing: copy.rolesProblemIdentity(locale, { profile }), noIdentity: copy.rolesProblemNoIdentity(locale),
    accountMissing: copy.rolesProblemAccount(locale, { provider }), noAccount: copy.rolesProblemNoAccount(locale), noModel: copy.rolesProblemNoModel(locale),
  };
  return words[problem];
}

/** The model, the level and who it works as, in one line. */
export const roleHeadline = ({ model, effort, profile }: RoleRow['value']) => [model, effort, profile].filter(Boolean).join(' · ') || copy.rolesNotSet(locale);

/** That the author and the reviewer are one account, when they are. */
export function sharedWords(config: FleetConfig, rows: RoleRow[]): string | undefined {
  const shared = sharedAccount(config, rows);
  return shared && (shared.author === shared.reviewer ? copy.rolesSharedSame(locale, { profile: shared.author }) : copy.rolesSharedOne(locale, shared));
}
