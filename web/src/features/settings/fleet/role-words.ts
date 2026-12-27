import * as copy from '../../../core/copy/copy.generated.ts';
import type { FleetConfig, RoleName, RoleProblem, RoleRow } from '../../../core/settings/roles.ts';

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

/** The account, the model and the level, in one line. */
export const roleHeadline = ({ provider, model, effort }: RoleRow['value']) => [provider, model ?? copy.rolesNoModel(locale), effort].filter(Boolean).join(' · ');
