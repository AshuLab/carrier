import type { WorkspaceInfo } from '../../../../src/client/connection/protocol.ts';
import * as copy from '../../../../src/client/copy/copy.generated.ts';
import { startWarning, type StartPoint } from '../../core/projects/workspace.ts';

const locale = navigator.language;
const MINUTE = 60_000;
const HOUR = 60 * MINUTE;
const DAY = 24 * HOUR;

/** Since when the remote branches are the ones listed. */
export function fetchedWords(at: number | null, now: number): string {
  if (at === null) return copy.newSessionFetchedNever(locale);
  const age = Math.max(0, now - at);
  if (age < MINUTE) return copy.newSessionFetchedNow(locale);
  if (age < HOUR) return copy.newSessionFetchedMinutes(locale, { count: Math.floor(age / MINUTE) });
  return age < DAY ? copy.newSessionFetchedHours(locale, { count: Math.floor(age / HOUR) }) : copy.newSessionFetchedDays(locale, { count: Math.floor(age / DAY) });
}

export function startWarningWords(info: WorkspaceInfo, start: StartPoint): string | undefined {
  const warning = startWarning(info, start);
  return warning && (warning.kind === 'behind' ? copy.newSessionStartBehind : copy.newSessionStartNotPushed)(locale, { branch: start.branch, count: warning.count });
}
