import type { EpicActions } from '../fleet/epics/actions.ts';
import type { Fleet } from '../fleet/fleet.ts';
import type { PreferencesStore } from '../../../../src/client/preferences/preferences.ts';
import type { FixedCommand, ShortcutCommand } from '../preferences/shortcuts.ts';
import { lastAnswer } from '../../../../src/client/chat/conversation.ts';
import type { AllSessions } from './all-sessions.ts';
import type { Hosts } from './hosts.ts';
import type { Navigation } from './navigation.ts';
import { personSidebar, sidebarOrder } from './person-sidebar.ts';

type App = { hosts: Hosts; all: AllSessions; fleet: Fleet; epics: EpicActions; where: Navigation; preferences: PreferencesStore };
/** Asks the person before something is lost. */
export type Confirm = { archive(stops: string[]): Promise<boolean>; stopFleet(what: StopQuestion): Promise<StopAnswer> };
/** Puts words in the clipboard. */
export type Copy = (words: string) => void;
export type Command = ShortcutCommand | FixedCommand;
export type Commands = Partial<Record<Command, () => void>>;

/** What is asked before Fleet stops with agents at work. `canFinish`: it can wait for them. */
export type StopQuestion = { agents: number; epics: number; canFinish: boolean };
export type StopAnswer = 'now' | 'whenFinished' | undefined;
/** Stops Fleet, asking first when agents work and the person wants to be asked. One that stops when they finish stops now. */
export async function stopFleet(fleet: Fleet, preferences: PreferencesStore, ask: (what: StopQuestion) => Promise<StopAnswer>) {
  const snapshot = fleet.snapshot.state().value;
  const agents = snapshot?.sessions.length ?? 0;
  const asks = snapshot !== undefined && agents > 0 && snapshot.stopping !== true && preferences.state()['stop.confirm'];
  const when = asks ? await ask({ agents, epics: snapshot.epics.filter(({ status }) => status === 'running').length, canFinish: fleet.state().answers.includes('stopWhenFinished') }) : 'now';
  if (when !== undefined) fleet.stopFleet(when).catch(() => {}); // the connection says whether it did
}

/** What a shortcut or the palette runs, for the actions that need no screen; the screens add their own. One that has nothing to work on does nothing. */
export function appCommands({ hosts, all, fleet, epics, where, preferences }: App, confirm: Confirm, copy: Copy): Commands {
  const host = () => hosts.find(where.state().hostId);
  const openId = () => where.state().session?.sessionId ?? '';
  const conversation = () => host()?.conversations.find(openId())?.conversation;
  const isRunning = () => fleet.state().status === 'connected';
  const takesWork = () => isRunning() && fleet.snapshot.state().value?.stopping !== true;

  const goBy = (by: 1 | -1) => {
    const { hostId, session: open } = where.state();
    const rows = sidebarOrder(personSidebar(all.state(), preferences));
    const at = rows.findIndex((row) => row.hostId === hostId && row.session.id === open?.sessionId);
    const next = rows[at < 0 ? (by > 0 ? 0 : rows.length - 1) : at + by];
    if (next !== undefined) where.open(next.hostId, { sessionId: next.session.id });
  };
  const archive = async () => {
    const [mine, session] = [host(), host()?.sessions.find(openId())];
    if (mine !== undefined && session !== undefined && (await mine.sessionActions.archive(session, confirm.archive))) where.forget(mine.id, session.id);
  };
  const startOrStop = async () => {
    if (fleet.state().status === 'noService') return void fleet.startFleet(); // one that cannot start says why
    if (isRunning()) await stopFleet(fleet, preferences, confirm.stopFleet);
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
    pauseOrResume: () => void (takesWork() && epics.setPaused(fleet.snapshot.state().value?.paused !== true)),
    checkNow: () => void (takesWork() && epics.checkNow()),
  };
}
