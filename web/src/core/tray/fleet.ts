import * as copy from '../../../../src/client/copy/copy.generated.ts';
import { epicRows, isResting, type ActiveEpic, type EpicRow, type Snapshot } from '../fleet/epics/rows.ts';
import { errorWords, goesOnWords, reasonWords, runningWords, type Times } from '../fleet/epics/words.ts';
import { canStartFleet, type Standing } from '../fleet/standing.ts';
import type { TrayActions, TrayFacts } from './facts.ts';
import type { TrayIcon, TrayItem, TrayLine } from './item.ts';

const MOST_EPICS = 3;

const isAttended = ({ paused, problem, epics }: Snapshot) => paused || problem !== null || epics.some((epic) => epic.status === 'needs_human' && isResting(epic) === false);

function stateLine({ is, snapshot }: TrayFacts['fleet'], locale: string): TrayLine | undefined {
  if (is === 'otherVersion') return { label: copy.connectionIncompatible(locale), icon: 'needsYou' };
  if (is === 'stopped' || is === 'starting') return { label: copy.connectionStopped(locale), icon: 'fleetStopped' };
  if (snapshot === undefined) return undefined;
  const { paused, stopping, epics, slots } = snapshot;
  return {
    label: stopping ? copy.connectionStopping(locale) : paused ? copy.connectionPaused(locale) : copy.connectionRunning(locale),
    icon: isAttended(snapshot) ? 'needsYou' : 'fleetRunning',
    detail: stopping ? copy.connectionStoppingWait(locale, { count: snapshot.sessions.length }) : copy.connectionCounts(locale, { epics: epics.length, ...slots }),
  };
}

function startWords(standing: Standing, locale: string): string {
  if (standing.is === 'notSet') return copy.lifecycleStartNotConfigured(locale);
  if (standing.is === 'invalid') return copy.lifecycleStartInvalid(locale);
  if (standing.is !== 'missing') return copy.lifecycleStart(locale);
  const words = { identity: copy.fleetMissingIdentity, repos: copy.fleetMissingRepos };
  return copy.lifecycleStartMissing(locale, { missing: standing.what.map((one) => words[one](locale)).join(', ') });
}

function controls({ is, standing, snapshot }: TrayFacts['fleet'], { startOrStop, setPaused, checkNow, keepRunning }: TrayActions, locale: string): TrayLine[] {
  if (is === 'starting') return [{ label: copy.lifecycleStartStarting(locale), icon: 'start' }];
  if (is === 'stopped') return [{ label: startWords(standing, locale), icon: 'start', ...(canStartFleet(standing) && { run: startOrStop }) }];
  if (snapshot === undefined) return [];
  const { paused, stopping } = snapshot;
  if (stopping) return [{ label: copy.fleetControlKeepRunning(locale), icon: 'start', run: keepRunning }, { label: copy.stopChoiceNow(locale), icon: 'stop', run: startOrStop }];
  return [
    { label: paused ? copy.epicsToolbarResumeIntake(locale) : copy.epicsToolbarPauseIntake(locale), icon: paused ? 'start' : 'pause', run: () => setPaused(paused === false) },
    { label: copy.epicsToolbarCheckGithub(locale), icon: 'check', run: checkNow },
    { label: copy.epicsToolbarStopCarrier(locale), icon: 'stop', run: startOrStop },
  ];
}

const slicesOf = ({ slices }: ActiveEpic) => (slices !== null && slices.total > 0 ? `${slices.done}/${slices.total}` : undefined);

/** The epics of the menu, in its order, each with what is under its name and what it has done of its whole: once it is reviewed the round says more than the slices. */
const kinds: { state: EpicRow['state']; icon: TrayIcon }[] = [
  { state: 'needsYou', icon: 'epicNeedsYou' },
  { state: 'running', icon: 'epicRunning' },
  { state: 'resting', icon: 'epicWaiting' },
  { state: 'waiting', icon: 'epicWaiting' },
  { state: 'ready', icon: 'epicReady' },
];
function wordsOf(row: EpicRow, locale: string, times: Times): { detail?: string; beside?: string } {
  switch (row.state) {
    case 'needsYou': return { detail: errorWords(locale, row.epic) ?? reasonWords(locale, row.epic) ?? copy.epicsMenuNeedsAttention(locale), beside: slicesOf(row.epic) };
    case 'resting': return { detail: goesOnWords(locale, row.epic, times), beside: slicesOf(row.epic) };
    case 'running': {
      const { stage, round, maxReviews } = row.epic;
      return { detail: runningWords(locale, row.epic), beside: round !== null && (stage === 'review' || stage === 'fix') ? `${round}/${maxReviews}` : slicesOf(row.epic) };
    }
    case 'waiting': return { detail: copy.epicsMenuWaiting(locale) };
    case 'ready': return { detail: row.epic.prNumber === null ? copy.sidebarReadyForTest(locale) : copy.epicsMenuReadyPr(locale, { number: String(row.epic.prNumber) }) };
    default: return {};
  }
}
function epicItems(snapshot: Snapshot, openEpic: TrayActions['openEpic'], { locale, preferences: chosen }: TrayFacts): TrayItem[] {
  const times = { now: snapshot.now, chosen, isHeld: snapshot.paused || snapshot.stopping === true };
  const rows = epicRows(snapshot);
  const epics = kinds.flatMap(({ state, icon }) => rows.filter((row) => row.state === state).map((row) => ({ row, icon })));
  return [
    ...epics.slice(0, MOST_EPICS).map(({ row, icon }): TrayLine => ({ label: `${row.repo.split('/').at(-1)} #${row.issue}`, icon, ...wordsOf(row, locale, times), key: `${row.repo}#${row.issue}`, run: () => openEpic({ repo: row.repo, issue: row.issue }) })),
    ...(epics.length > MOST_EPICS ? [{ label: copy.epicsMenuMore(locale, { count: epics.length - MOST_EPICS }) }] : []),
  ];
}

export function fleetItems(facts: TrayFacts, actions: TrayActions): TrayItem[] {
  const { fleet, preferences, locale } = facts;
  const state = stateLine(fleet, locale);
  return [
    { heading: copy.appName(locale) },
    ...(state ? [state] : []),
    ...controls(fleet, actions, locale),
    ...(fleet.snapshot && preferences['menu.showEpics'] ? epicItems(fleet.snapshot, actions.openEpic, facts) : []),
  ];
}
