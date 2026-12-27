import type { EpicActions } from '../fleet/epics/actions.ts';
import type { Fleet } from '../fleet/fleet.ts';
import type { PreferencesStore } from '../preferences/preferences.ts';
import type { ShortcutCommand } from '../preferences/shortcuts.ts';
import { lastAnswer } from '../chat/conversation.ts';
import type { AllSessions } from './all-sessions.ts';
import type { Hosts } from './hosts.ts';
import type { Navigation } from './navigation.ts';
import { personSidebar, sidebarOrder } from './person-sidebar.ts';

type App = { hosts: Hosts; all: AllSessions; fleet: Fleet; epics: EpicActions; where: Navigation; preferences: PreferencesStore };
/** Asks the person before something is lost. */
export type Confirm = (what: { stops: string[] } | { stopsEpics: number }) => Promise<boolean>;
/** Puts words in the clipboard. */
export type Copy = (words: string) => void;
export type Commands = Partial<Record<ShortcutCommand, () => void>>;

/** Stops Fleet, asking first when it has epics running and the person wants to be asked. */
export async function stopFleet(fleet: Fleet, preferences: PreferencesStore, confirm: (stopsEpics: number) => Promise<boolean>) {
  const works = fleet.snapshot.state().value?.epics.filter(({ status }) => status === 'running').length ?? 0;
  if (works === 0 || preferences.state()['stop.confirm'] === false || (await confirm(works))) fleet.stopFleet().catch(() => {}); // the connection says whether it did
}

/** What a shortcut or the palette runs, for the actions that need no screen; the screens add their own. One that has nothing to work on does nothing. */
export function appCommands({ hosts, all, fleet, epics, where, preferences }: App, confirm: Confirm, copy: Copy): Commands {
  const host = () => hosts.find(where.state().hostId);
  const openId = () => where.state().session?.sessionId ?? '';
  const conversation = () => host()?.conversations.find(openId())?.conversation;
  const isRunning = () => fleet.state().status === 'connected';

  const goBy = (by: 1 | -1) => {
    const { hostId, session: open } = where.state();
    const rows = sidebarOrder(personSidebar(all.state(), preferences));
    const at = rows.findIndex((row) => row.hostId === hostId && row.session.id === open?.sessionId);
    const next = rows[at < 0 ? (by > 0 ? 0 : rows.length - 1) : at + by];
    if (next !== undefined) where.open(next.hostId, { sessionId: next.session.id });
  };
  const archive = async () => {
    const [mine, session] = [host(), host()?.sessions.find(openId())];
    if (mine !== undefined && session !== undefined && (await mine.sessionActions.archive(session, (stops) => confirm({ stops })))) where.forget(mine.id, session.id);
  };
  const startOrStop = async () => {
    if (fleet.state().status === 'noService') return void fleet.startFleet(); // one that cannot start says why
    if (isRunning()) await stopFleet(fleet, preferences, (stopsEpics) => confirm({ stopsEpics }));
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
    stopAgent: () => void conversation()?.stopAll().catch(() => {}), // the turn that goes on says that it was not stopped
    copyAnswer: () => {
      const answer = lastAnswer(conversation()?.state().events ?? []);
      if (answer !== undefined) copy(answer);
    },
    startOrStop: () => void startOrStop(),
    pauseOrResume: () => void (isRunning() && epics.setPaused(fleet.snapshot.state().value?.paused !== true)),
    checkNow: () => void (isRunning() && epics.checkNow()),
  };
}
