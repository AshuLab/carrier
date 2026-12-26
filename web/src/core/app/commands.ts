import { epicActions } from '../fleet/epics/actions.ts';
import type { Fleet } from '../fleet/fleet.ts';
import type { PreferencesStore } from '../preferences/preferences.ts';
import type { ShortcutCommand } from '../preferences/shortcuts.ts';
import { processesStopped } from '../sessions/archive.ts';
import { pendingWork } from '../sessions/snooze.ts';
import type { AllSessions } from './all-sessions.ts';
import type { Hosts } from './hosts.ts';
import type { Navigation } from './navigation.ts';
import { personSidebar, sidebarOrder } from './person-sidebar.ts';

type App = { hosts: Hosts; all: AllSessions; fleet: Fleet; where: Navigation; preferences: PreferencesStore };
/** Asks the person before something is lost. */
export type Confirm = (what: { stops: string[] } | { stopsEpics: number }) => boolean;
export type Commands = Partial<Record<ShortcutCommand, () => void>>;

/** What a shortcut or the palette runs, for the actions that need no screen; the screens add their own. One that has nothing to work on does nothing. */
export function appCommands({ hosts, all, fleet, where, preferences }: App, confirm: Confirm): Commands {
  const fleetActions = epicActions(fleet);
  const host = () => hosts.find(where.state().hostId);
  const openSession = () => host()?.sessions.find(where.state().session?.sessionId ?? '');
  const isRunning = () => fleet.state().status === 'connected';

  const goBy = (by: 1 | -1) => {
    const { hostId, session: open } = where.state();
    const rows = sidebarOrder(personSidebar(all.state(), preferences));
    const at = rows.findIndex((row) => row.hostId === hostId && row.session.id === open?.sessionId);
    const next = rows[at < 0 ? (by > 0 ? 0 : rows.length - 1) : at + by];
    if (next !== undefined) where.open(next.hostId, { sessionId: next.session.id });
  };
  const archive = async () => {
    const [mine, session] = [host(), openSession()];
    if (mine === undefined || session === undefined || session.archived || pendingWork(session) !== undefined) return;
    const stops = processesStopped(session).map(({ description }) => description);
    if (stops.length > 0 && confirm({ stops }) === false) return;
    await mine.sessionActions.archive(session.id);
    if (mine.sessionActions.changes.state().problems[session.id] === undefined && where.state().session?.sessionId === session.id) where.write();
  };
  return {
    back: where.back,
    forward: where.forward,
    newSession: where.write,
    newScratch: () => {
      where.write();
      host()?.newSession.chooseScratch();
    },
    nextSession: () => goBy(1),
    previousSession: () => goBy(-1),
    archiveSession: () => void archive(),
    stopAgent: () => void host()?.conversations.find(where.state().session?.sessionId ?? '')?.conversation.stopAll().catch(() => {}), // the turn that goes on says that it was not stopped
    startOrStop: () => {
      if (isRunning() === false) return void fleet.startFleet();
      const epics = fleet.snapshot.state().value?.epics.filter(({ status }) => status === 'running').length ?? 0;
      if (epics === 0 || confirm({ stopsEpics: epics })) fleet.stopFleet().catch(() => {}); // the connection says whether it did
    },
    pauseOrResume: () => void (isRunning() && fleetActions.setPaused(fleet.snapshot.state().value?.paused !== true)),
    checkNow: () => void (isRunning() && fleetActions.checkNow()),
  };
}
