import * as copy from '../../../../src/client/copy/copy.generated.ts';
import * as words from '../../core/fleet/epics/words.ts';
import type { ActiveEpic, EpicKey, EpicRow } from '../../core/fleet/epics/rows.ts';
import type { FleetWork } from '../../core/fleet/standing.ts';
import { goesOnWords, queuePlaceWords, type Times } from './time-words.ts';

const locale = navigator.language;
export const { lowered, raised } = words;

export const workWords: Record<FleetWork['is'], string> = {
  running: copy.sidebarRunning(locale), idle: copy.sidebarIdle(locale), paused: copy.sidebarPaused(locale), stopping: copy.sidebarStopping(locale), stopped: copy.sidebarStopped(locale), problem: copy.sidebarProblem(locale), connecting: copy.sidebarConnecting(locale),
};
export const workTone = (is: FleetWork['is']) => (is === 'running' ? 'success' : is === 'paused' || is === 'problem' ? 'warning' : 'secondary');

export const epicTitle = ({ title, issue }: Pick<EpicRow, 'title' | 'issue'>) => title ?? copy.epicsTitleFallback(locale, { issue: String(issue) });
export const shortName = ({ repo, issue }: EpicKey) => `${repo.split('/').at(-1)} #${issue}`;
export const issueUrl = ({ repo, issue }: EpicKey) => `https://github.com/${repo}/issues/${issue}`;
export const agentName = (harness: string) => ({ claude: 'Claude', codex: 'Codex', agy: 'Antigravity' })[harness] ?? raised(harness);

export const runningWords = (epic: ActiveEpic) => words.runningWords(locale, epic);
export const reasonWords = (epic: ActiveEpic) => words.reasonWords(locale, epic);
export const stopWords = (epic: ActiveEpic) => words.stopWords(locale, epic);
export const errorWords = (epic: ActiveEpic) => words.errorWords(locale, epic);

export type Status = { words: string; tone: 'info' | 'warning' | 'destructive' | 'success' | 'secondary' };
/** Where it is, for the mark of its page. `isOff`: Fleet does not run, and this is where it was. */
export function statusOf(row: EpicRow, times: Times, isOff = false): Status {
  switch (row.state) {
    case 'waiting': return { words: copy.epicsStatusUpNext(locale, { place: queuePlaceWords(row.place) }), tone: 'secondary' };
    case 'ready': return { words: copy.epicsStateReady(locale), tone: 'success' };
    case 'done': return { words: copy.epicsStateDone(locale), tone: 'success' };
    case 'cancelled': return { words: row.epic.cancelReason ? copy.epicsStatusCancelledWhy(locale, { reason: row.epic.cancelReason }) : copy.epicsStateCancelled(locale), tone: 'secondary' };
    case 'needsYou': return { words: copy.epicsStatusNeedsAttention(locale, { line: stopWords(row.epic) }), tone: row.attention === 'error' ? 'destructive' : 'warning' };
    default: {
      const line = runningWords(row.epic);
      if (isOff) return { words: copy.fleetOffStoppedAt(locale, { stage: line }), tone: 'secondary' };
      return row.state === 'resting' ? { words: goesOnWords(row.epic, times)!, tone: 'secondary' } : { words: copy.epicsStatusRunning(locale, { line }), tone: 'info' };
    }
  }
}
