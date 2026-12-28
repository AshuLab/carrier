import * as copy from '../../../core/copy/copy.generated.ts';
import { epicRows } from '../../../core/fleet/epics/rows.ts';

const locale = navigator.language;
/** The epics of a repository that go on, in one line; empty with none. */
export function epicCounts(snapshot: Parameters<typeof epicRows>[0], repo: string): string {
  const rows = epicRows(snapshot).filter((one) => one.repo === repo);
  const count = (state: (typeof rows)[number]['state']) => rows.filter((one) => one.state === state).length;
  const says = [['running', copy.watchingRunning], ['waiting', copy.watchingQueued], ['needsYou', copy.watchingNeedsYou]] as const;
  return says.flatMap(([state, words]) => (count(state) > 0 ? words(locale, { count: count(state) }) : [])).join(' · ');
}
