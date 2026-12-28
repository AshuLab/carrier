import type { Tone } from '@/components/Dot';
import * as copy from '../../../../../src/client/copy/copy.generated.ts';
import { epicRows } from '../../../core/fleet/epics/rows.ts';
import { spokenAge } from '../../../core/preferences/time.ts';

const locale = navigator.language;
type Snapshot = Parameters<typeof epicRows>[0];
/** How many epics of a repository go on, by how they stand. */
export function epicCounts(snapshot: Snapshot, repo: string) {
  const rows = epicRows(snapshot).filter((one) => one.repo === repo);
  const says = [['needsYou', copy.watchingNeedsYou], ['running', copy.watchingRunning], ['waiting', copy.watchingQueued]] as const;
  return says.flatMap(([state, words]) => {
    const count = rows.filter((one) => one.state === state).length;
    return count > 0 ? [{ state, words: words(locale, { count }) }] : [];
  });
}

/** How the last look at a repository went. */
export function lastCheck(snapshot: Snapshot | undefined, repo: string): [Tone, string] {
  if (snapshot === undefined) return ['quiet', copy.watchingCarrierStopped(locale)];
  const now = snapshot.watched.find((one) => one.repo === repo);
  if (now === undefined) return ['quiet', copy.watchingNotInUse(locale)];
  if (now.ok === false) return ['bad', now.error ?? copy.watchingGitHubRefused(locale)];
  return now.lastCheckedAt === null ? ['quiet', copy.watchingNotCheckedYet(locale)] : ['good', copy.watchingCheckedAgo(locale, { ago: spokenAge(now.lastCheckedAt, Date.now(), locale) })];
}
