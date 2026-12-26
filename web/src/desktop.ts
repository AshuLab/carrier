import type { AllSessions } from './core/app/all-sessions.ts';
import { appCommands } from './core/app/commands.ts';
import { chosenHosts } from './core/app/host-choices.ts';
import { LOCAL, type Hosts } from './core/app/hosts.ts';
import type { Navigation } from './core/app/navigation.ts';
import * as copy from './core/copy/copy.generated.ts';
import type { EpicActions } from './core/fleet/epics/actions.ts';
import type { Fleet } from './core/fleet/fleet.ts';
import { startOnOpen } from './core/fleet/start-on-open.ts';
import { fleetStanding } from './core/fleet/standing.ts';
import { keepAwake } from './core/keep-awake/keep-awake.ts';
import { watchWork } from './core/keep-awake/work.ts';
import type { PreferencesStore } from './core/preferences/preferences.ts';
import { settingsStore } from './core/settings/settings.ts';
import type { TrayActions, TrayFacts } from './core/tray/facts.ts';
import { trayFace } from './core/tray/icon.ts';
import { trayMenu } from './core/tray/menu.ts';
import { desktopKeys, desktopTray, watchPower } from './platform/desktop.ts';
import type { DesktopBridge } from './platform/desktop-bridge.ts';
import { showNotice } from './platform/notifications.ts';

const DRAW_WAIT_MS = 200;
type App = { hosts: Hosts; all: AllSessions; fleet: Fleet; epics: EpicActions; preferences: PreferencesStore; where: Navigation };

/** What the client does only in the desktop app: it holds the machine awake and is in the tray. */
export function startDesktop(bridge: DesktopBridge, { hosts, all, fleet, epics, preferences, where }: App) {
  const locale = navigator.language;
  const awake = keepAwake({ preferences, locale, hold: (what) => bridge.send({ do: 'hold', ...what }), notify: (words) => showNotice(words, { sound: false }) });
  const local = hosts.find(LOCAL)!;
  const settings = settingsStore(local.connection);
  settings.fleet.start();
  settings.setup.start();
  watchWork(local, fleet, awake.setWorking);
  void watchPower(awake.setPower);

  const inWindow = (go: () => void) => {
    bridge.send({ do: 'show' });
    go();
  };
  const { startOrStop, newScratch } = appCommands({ hosts, all, fleet, epics, where, preferences }, () => confirm(copy.alertStopTitle(locale)), () => {});
  const actions: TrayActions = {
    openSession: (hostId, sessionId) => inWindow(() => where.open(hostId, { sessionId })),
    openEpic: (epic) => inWindow(() => where.openEpic(epic)),
    newSession: () => inWindow(where.write),
    newScratch: () => inWindow(newScratch!),
    awakeFor: awake.start,
    toggleAwake: awake.toggle,
    setPaused: (paused) => void epics.setPaused(paused),
    checkNow: () => void epics.checkNow(),
    startOrStop: () => inWindow(startOrStop!), // where it asks, and says why it could not
    openSettings: (page) => inWindow(() => document.getElementById(page ?? 'settings')?.focus()),
  };
  const fleetNow = (): TrayFacts['fleet'] => {
    const [link, { starting }] = [fleet.state(), fleet.starting.state()];
    const snapshot = link.status === 'connected' ? fleet.snapshot.state().value : undefined;
    const standing = fleetStanding({ link, snapshot, config: settings.fleet.state(), setup: settings.setup.state().value });
    if (link.status === 'noService') return { is: starting ? 'starting' : 'stopped', standing };
    return { is: link.status === 'otherVersion' ? 'otherVersion' : snapshot ? 'running' : 'connecting', standing, snapshot };
  };
  const opening = startOnOpen({ tab: sessionStorage, wants: () => preferences.state()['engine.startOnOpen'], start: () => void fleet.startFleet() });
  const lookAtFleet = () => opening({ ...fleetNow(), isRead: settings.setup.state().value !== undefined });
  for (const one of [fleet, fleet.snapshot, settings.fleet, settings.setup]) one.subscribe(lookAtFleet);

  const keys = desktopKeys(bridge, { keepAwake: awake.toggle });
  const giveKeys = () => {
    const { 'awake.shortcut': keepAwake } = preferences.state();
    void keys.give(keepAwake ? { keepAwake } : {});
  };
  preferences.subscribe(giveKeys);
  giveKeys();

  const still = matchMedia('(prefers-reduced-motion: reduce)');
  const draw = desktopTray(bridge);
  let timer: ReturnType<typeof setTimeout> | undefined;
  const drawSoon = () => {
    timer ??= setTimeout(() => {
      timer = undefined;
      const { rows, hosts: every } = all.state();
      const chosen = preferences.state();
      const offersScratch = hosts.find(where.state().hostId)?.catalog.state().offers?.scratch === true;
      const facts: TrayFacts = { rows, hosts: every, muted: chosenHosts(chosen['notify.mutedHosts']), offersScratch, fleet: fleetNow(), awake: awake.state(), preferences: chosen, locale };
      const face = trayFace(facts);
      draw({ ...face, moves: face.moves && still.matches === false }, trayMenu(facts, actions));
    }, DRAW_WAIT_MS);
  };
  still.addEventListener('change', drawSoon);
  for (const one of [all, where, fleet, fleet.starting, fleet.snapshot, settings.fleet, settings.setup, awake, preferences]) one.subscribe(drawSoon);
  drawSoon();
  return { awake, keys, openAtLogin: { read: () => bridge.ask('openAtLogin'), set: (on: boolean) => bridge.send({ do: 'openAtLogin', on }) } };
}
export type Desktop = ReturnType<typeof startDesktop>;
