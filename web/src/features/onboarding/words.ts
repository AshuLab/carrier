import * as copy from '../../../../src/client/copy/copy.generated.ts';
import type { ToolRow } from '../../core/machine/checks.ts';
import type { PermissionName } from '../../core/onboarding/onboarding.ts';

/** The state of a tool; nothing while it is looked at. */
export function toolState({ state }: ToolRow, locale: string): string {
  return state === 'checking' ? '' : copy.onboardingToolState(locale, { which: state === 'noAnswer' ? 'serverUnavailable' : state });
}

/** Where it is and which version, or why it is not ready. */
export function toolDetail({ tool, state, path, version, signedIn }: ToolRow, locale: string): string {
  if (state === 'signedOut') return copy.onboardingDetailNotSignedIn(locale);
  if (state === 'missing') return tool === 'git' ? copy.onboardingDetailGitNeeded(locale) : copy.onboardingDetailGhOptional(locale);
  if (state !== 'ready') return '';
  const what = path && version ? copy.onboardingDetailPathVersion(locale, { path, version }) : (path ?? version);
  if (signedIn !== true) return what ?? '';
  return what === undefined ? copy.onboardingDetailSignedIn(locale) : copy.onboardingDetailWhatSignedIn(locale, { what });
}

const names: Record<PermissionName, (locale: string) => string> = { microphone: copy.dictationItemMicrophone, accessibility: copy.dictationItemAccessibility, notifications: copy.settingsPageNotifications, fullDiskAccess: copy.permissionsFullDiskAccess, screenRecording: copy.permissionsScreenRecording };
export const permissionName = (name: PermissionName, locale: string) => names[name](locale);
