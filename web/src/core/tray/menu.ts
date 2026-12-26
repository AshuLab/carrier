import * as copy from '../copy/copy.generated.ts';
import { epicRows, type EpicKey, type EpicRow, type Snapshot } from '../fleet/epics/rows.ts';
import { statusWords, toggleWords, lengthWords } from '../keep-awake/words.ts';
import { awakeLengths } from '../keep-awake/rules.ts';
import type { AwakeState } from '../keep-awake/keep-awake.ts';
import type { Preferences } from '../preferences/preferences.ts';
import { isListed, keyOf, needsPerson, type SessionRow } from '../sessions/rows.ts';

// The menu of the tray, or of the Mac's menu bar: the groups of the Mac app's (docs/macos/app-shell.md), but for the ones that have nothing here yet.

export type TrayItem =
  | 'line'
  | { heading: string }
  | { label: string; detail?: string; checked?: boolean; items?: TrayItem[]; run?: () => void; /** Which one it is, where the label does not say. */ key?: string; /** What the app does by itself, also when the page does not answer. */ role?: 'open' | 'quit' };

const FIRST_SESSIONS = 4;
const MORE_SESSIONS = 12;
const MOST_EPICS = 3;

export type TrayFacts = {
  rows: SessionRow[];
  /** Hosts whose sessions are not counted. */
  muted: string[];
  /** What Fleet says while it runs. */
  snapshot?: Snapshot;
  /** It does not run, and not that it is still being looked for. */
  fleetStopped: boolean;
  awake: AwakeState;
  preferences: Preferences;
  locale: string;
};
export type TrayActions = {
  openSession: (hostId: string, sessionId: string) => void;
  openEpic: (epic: EpicKey) => void;
  newSession: () => void;
  awakeFor: (minutes: number) => void;
  toggleAwake: () => void;
  setPaused: (paused: boolean) => void;
  checkNow: () => void;
  startOrStop: () => void;
};

/** How many sessions wait for the person. */
export const waiting = ({ rows, muted }: Pick<TrayFacts, 'rows' | 'muted'>) => rows.filter((row) => needsPerson(row) && muted.includes(row.hostId) === false).length;

function sessionItems(facts: TrayFacts, { openSession, newSession }: TrayActions): TrayItem[] {
  const { rows, locale } = facts;
  const shown = rows.filter(isListed).toSorted((one, other) => Number(needsPerson(other)) - Number(needsPerson(one)) || other.sortedAt - one.sortedAt);
  const itemOf = ({ hostId, session, project, status }: SessionRow): TrayItem => ({ label: `${status === 'needsYou' ? '● ' : ''}${session.title ?? copy.statusNewSession(locale)}`, detail: project || undefined, key: keyOf({ hostId, session }), run: () => openSession(hostId, session.id) });
  const more = shown.slice(FIRST_SESSIONS, FIRST_SESSIONS + MORE_SESSIONS).map(itemOf);
  return [
    { heading: copy.statusSessionsHeader(locale, { waiting: waiting(facts) }) },
    ...(shown.length === 0 ? [{ label: copy.statusNoSessions(locale) }] : shown.slice(0, FIRST_SESSIONS).map(itemOf)),
    ...(more.length > 0 ? [{ label: copy.statusMoreSessions(locale), items: more }] : []),
    { label: copy.statusNewSession(locale), run: newSession },
  ];
}

function awakeItem({ awake: { decision, byHand, now }, preferences, locale }: TrayFacts, { toggleAwake, awakeFor }: TrayActions): TrayItem {
  const lengths = awakeLengths.map((minutes): TrayItem => ({ label: lengthWords(minutes, locale), checked: byHand?.minutes === minutes, run: () => awakeFor(minutes) }));
  return {
    label: copy.awakeMenuKeepAwake(locale),
    items: [{ label: toggleWords(decision, preferences, locale), run: toggleAwake }, { label: statusWords(decision, preferences, now, locale) }, 'line', { label: copy.awakeMenuLengths(locale), items: lengths }],
  };
}

function epicDetail(row: EpicRow, locale: string): string | undefined {
  if (row.state === 'needsYou') return row.epic.needsHumanReason ?? copy.epicsMenuNeedsAttention(locale);
  if (row.state === 'waiting') return copy.epicsMenuWaiting(locale);
  return row.state === 'ready' && row.epic.prNumber !== null ? copy.epicsMenuReadyPr(locale, { number: String(row.epic.prNumber) }) : undefined;
}
const order = ['needsYou', 'running', 'waiting', 'ready'];
function fleetItems({ snapshot, fleetStopped, preferences, locale }: TrayFacts, { openEpic, setPaused, checkNow, startOrStop }: TrayActions): TrayItem[] {
  const heading = { heading: copy.menuItem(locale, { which: 'engine' }) };
  if (snapshot === undefined) return fleetStopped ? ['line', heading, { label: copy.lifecycleStart(locale), run: startOrStop }] : [];
  const epics = preferences['menu.showEpics'] ? epicRows(snapshot).filter(({ state }) => order.includes(state)).toSorted((one, other) => order.indexOf(one.state) - order.indexOf(other.state)) : [];
  return [
    'line',
    heading,
    { label: snapshot.paused ? copy.epicsToolbarResumeIntake(locale) : copy.epicsToolbarPauseIntake(locale), run: () => setPaused(snapshot.paused === false) },
    { label: copy.epicsToolbarCheckGithub(locale), run: checkNow },
    { label: copy.epicsToolbarStopCarrier(locale), run: startOrStop },
    ...epics.slice(0, MOST_EPICS).map((row): TrayItem => ({ label: `${row.state === 'needsYou' ? '● ' : ''}${row.repo.split('/').at(-1)} #${row.issue}`, detail: epicDetail(row, locale), key: `${row.repo}#${row.issue}`, run: () => openEpic({ repo: row.repo, issue: row.issue }) })),
    ...(epics.length > MOST_EPICS ? [{ label: copy.epicsMenuMore(locale, { count: epics.length - MOST_EPICS }) }] : []),
  ];
}

export function trayMenu(facts: TrayFacts, actions: TrayActions): TrayItem[] {
  const { locale } = facts;
  return [
    ...sessionItems(facts, actions),
    'line',
    awakeItem(facts, actions),
    ...fleetItems(facts, actions),
    'line',
    { label: copy.menuItem(locale, { which: 'openWindow' }), role: 'open' },
    { label: copy.menuItem(locale, { which: 'quitCarrier' }), role: 'quit' },
  ];
}
