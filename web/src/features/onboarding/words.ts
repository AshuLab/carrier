import * as copy from '../../../../src/client/copy/copy.generated.ts';
import type { ToolRow } from '../../core/machine/checks.ts';
import type { PermissionName } from '../../core/onboarding/onboarding.ts';

const isAgent = ({ tool }: ToolRow) => tool !== 'git' && tool !== 'gh';

/** The state of a tool; nothing while it is looked at. */
export function toolState({ state }: ToolRow, locale: string): string {
  return state === 'checking' ? '' : copy.onboardingToolState(locale, { which: state === 'noAnswer' ? 'serverUnavailable' : state });
}

/** Where it is and which version, or why it is not ready. */
export function toolDetail(row: ToolRow, locale: string): string {
  const { tool, state, path, version, signedIn } = row;
  if (state === 'signedOut') return copy.onboardingDetailNotSignedIn(locale);
  if (state === 'missing') return tool === 'git' ? copy.onboardingDetailGitNeeded(locale) : tool === 'gh' ? copy.onboardingDetailGhOptional(locale) : copy.onboardingDetailNotFound(locale);
  if (state !== 'ready') return '';
  // the path of an agent is a long one of its package manager, and says little
  const what = isAgent(row) ? (version ?? path) : path && version ? copy.onboardingDetailPathVersion(locale, { path, version }) : (path ?? version);
  if (signedIn !== true) return what ?? '';
  return what === undefined ? copy.onboardingDetailSignedIn(locale) : copy.onboardingDetailWhatSignedIn(locale, { what });
}

/** The last step: how it fits together, or what is still to be installed. */
export function doneWords(rows: ToolRow[], locale: string): { title: string; lead: string } {
  const isReady = (one: (row: ToolRow) => boolean) => rows.some((row) => row.state === 'ready' && one(row));
  const missing = [...(isReady(({ tool }) => tool === 'git') ? [] : ['git' as const]), ...(isReady(isAgent) ? [] : ['agent' as const])];
  if (missing.length === 0) return { title: copy.onboardingDoneTitle(locale), lead: copy.onboardingDoneLead(locale) };
  const names = new Intl.ListFormat(locale, { type: 'conjunction' }).format(missing.map((which) => copy.onboardingMissingName(locale, { which })));
  return { title: copy.onboardingAlmostTitle(locale), lead: copy.onboardingAlmostLead(locale, { names }) };
}

const names: Record<PermissionName, (locale: string) => string> = { microphone: copy.dictationItemMicrophone, accessibility: copy.dictationItemAccessibility, notifications: copy.settingsPageNotifications, fullDiskAccess: copy.permissionsFullDiskAccess, screenRecording: copy.permissionsScreenRecording };
export const permissionName = (name: PermissionName, locale: string) => names[name](locale);
