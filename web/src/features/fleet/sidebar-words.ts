import * as copy from '../../../../src/client/copy/copy.generated.ts';
import type { EpicGroup } from '../../core/fleet/epics/groups.ts';
import { activeOf, attentionOf, type ActiveEpic, type EpicRow, type Snapshot } from '../../core/fleet/epics/rows.ts';
import { timeWords } from '../../core/preferences/time.ts';
import { raised, runningWords, stopWords } from './epic-words.ts';
import { goesOnWords, placeWords, type Times } from './time-words.ts';

// The epics of the side bar in words. The same as `apple/Sources/CarrierCore/Sessions/SidebarEpics.swift`.

const locale = navigator.language;

export const stateWords: Record<EpicRow['state'], string> = {
  needsYou: copy.epicsStateNeedsAttention(locale), running: copy.epicsStateRunning(locale), resting: copy.epicsStateUpNext(locale), waiting: copy.epicsStateUpNext(locale), ready: copy.epicsStateReady(locale), done: copy.epicsStateDone(locale), cancelled: copy.epicsStateCancelled(locale),
};

export function groupTitle({ of, title }: EpicGroup, { paused, stopping }: Snapshot, isOff: boolean): string {
  switch (of) {
    case 'repo': return title ?? '';
    case 'needsYou': return copy.sidebarGroupNeedsAttention(locale);
    case 'ready': return copy.sidebarGroupReadyForTest(locale);
    case 'working': return isOff ? copy.fleetOffHalfway(locale) : copy.sidebarGroupWorking(locale);
    case 'upNext': return isOff ? copy.sidebarGroupUpNext(locale) : stopping ? copy.sidebarGroupStopping(locale) : paused ? copy.sidebarGroupPaused(locale) : copy.sidebarGroupUpNext(locale);
    case 'finished': return copy.sidebarGroupFinished(locale);
  }
}
/** The ones at work out of the places there are: one that rests on its quota holds none. */
export function groupCount({ of, rows }: EpicGroup, { slots }: Snapshot, { isOff, isSearching }: { isOff: boolean; isSearching: boolean }): string {
  return of === 'working' && isOff === false && isSearching === false ? copy.sidebarGroupCountOf(locale, { count: rows.filter(({ state }) => state === 'running').length, total: slots.total }) : String(rows.length);
}

/** What a stopped epic wants of the person, in two words. */
function asks(epic: ActiveEpic): string {
  switch (epic.needsHumanKind) {
    case 'agent_needs_human': case 'triage_human': return copy.sidebarAsks(locale);
    case 'review_limit': case 'lead_limit': return copy.sidebarDecide(locale);
    case 'usage_limit': return copy.sidebarNoQuota(locale);
    default: return attentionOf(epic) === 'error' ? copy.sidebarFailed(locale) : raised(copy.sidebarNeedYou(locale));
  }
}
/** How long ago, its place in the queue, or what it wants. */
export function besideWords(row: EpicRow, { now, chosen }: Times, isOff: boolean): string {
  if (row.state === 'waiting') return placeWords(row.place);
  if (row.state === 'needsYou') return asks(row.epic);
  const isHalfway = isOff && (row.state === 'running' || row.state === 'resting');
  return isHalfway || row.since === undefined ? '' : timeWords(row.since, now, chosen, locale);
}

function stoppedAt(epic: ActiveEpic): string {
  const { needsHumanKind: kind, preparing, lead, stage, round, maxReviews } = epic;
  const noun = (of: 'triage' | 'refine' | 'build' | 'final') => copy.epicsTimelineNoun(locale, { kind: of });
  if (kind === 'review_limit') return copy.sidebarNoAgreement(locale, { count: round ?? maxReviews });
  if (kind !== 'agent_needs_human' && kind !== 'triage_human' && kind !== 'usage_limit') return raised(stopWords(epic));
  if (preparing) return noun(preparing);
  if (kind === 'triage_human') return noun('triage');
  if (lead) return noun('final');
  return stage === 'review' || stage === 'fix' ? copy.epicsTimelineReview(locale, { number: round ?? 1 }) : noun('build');
}
/** The step it is on or where it stopped; nothing when its group says it all. */
export function detailWords(row: EpicRow, times: Times, { isOff, byRepo }: { isOff: boolean; byRepo: boolean }): string {
  switch (row.state) {
    case 'needsYou': return stoppedAt(row.epic);
    case 'running': case 'resting': return isOff ? copy.fleetOffStoppedAt(locale, { stage: runningWords(row.epic) }) : raised(goesOnWords(row.epic, times) ?? runningWords(row.epic));
    case 'waiting': return '';
    case 'ready': return byRepo ? stateWords.ready : '';
    case 'done': return raised(copy.sidebarMerged(locale));
    case 'cancelled': return row.epic.cancelReason || raised(copy.sidebarCancelled(locale));
  }
}

export const STAGES = 4;
export type Progress = { done: number; /** The next one is where an agent is, or where it stopped. */ next?: 'current' | 'stopped' };
/** How many of its four stages it left behind: preparing or building, review, final review, ready for test. */
export function progressOf(row: EpicRow, isOff: boolean): Progress | undefined {
  if (row.state === 'ready') return { done: STAGES };
  const epic = activeOf(row);
  if (epic === undefined) return undefined;
  const inReview = epic.stage === 'review' || epic.stage === 'fix';
  const done = epic.preparing ? 0 : epic.lead || epic.leadFix ? 2 : inReview || row.single ? 1 : 0;
  return { done, next: row.state === 'needsYou' ? 'stopped' : row.state === 'resting' && isOff ? undefined : 'current' };
}

/** The tools of its agents of now; between two, or stopped, the one of its stage. */
export function toolsOf(row: EpicRow, { sessions }: Snapshot): string[] {
  const epic = activeOf(row);
  if (epic === undefined) return [];
  const now = sessions.filter(({ repo, issue }) => repo === row.repo && issue === row.issue).map(({ harness }) => harness);
  const own = epic.agents && epic.lead !== true ? [(epic.stage === 'review' ? epic.agents.reviewer : epic.agents.author).harness] : [];
  return [...new Set(now.length > 0 ? now : own)];
}
