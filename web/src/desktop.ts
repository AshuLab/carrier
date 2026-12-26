import type { AllSessions } from './core/app/all-sessions.ts';
import { appCommands } from './core/app/commands.ts';
import { chosenHosts } from './core/app/host-choices.ts';
import { LOCAL, type Hosts } from './core/app/hosts.ts';
import type { Navigation } from './core/app/navigation.ts';
import * as copy from './core/copy/copy.generated.ts';
import type { EpicActions } from './core/fleet/epics/actions.ts';
import type { Fleet } from './core/fleet/fleet.ts';
import { keepAwake } from './core/keep-awake/keep-awake.ts';
import { holds } from './core/keep-awake/rules.ts';
import { watchWork } from './core/keep-awake/work.ts';
import type { PreferencesStore } from './core/preferences/preferences.ts';
import { trayMenu, waiting, type TrayActions } from './core/tray/menu.ts';
import { desktopTray, watchPower } from './platform/desktop.ts';
import type { DesktopBridge } from './platform/desktop-bridge.ts';
import { showNotice } from './platform/notifications.ts';

const DRAW_WAIT_MS = 200;
type App = { hosts: Hosts; all: AllSessions; fleet: Fleet; epics: EpicActions; preferences: PreferencesStore; where: Navigation };

/** What the client does only in the desktop app: it holds the machine awake and is in the tray. */
export function startDesktop(bridge: DesktopBridge, { hosts, all, fleet, epics, preferences, where }: App) {
  const locale = navigator.language;
  const awake = keepAwake({ preferences, locale, hold: (what) => bridge.send({ do: 'hold', ...what }), notify: (words) => showNotice(words, { sound: false }) });
  watchWork(hosts.find(LOCAL)!, fleet, awake.setWorking);
  void watchPower(awake.setPower);

  const inWindow = (go: () => void) => {
    bridge.send({ do: 'show' });
    go();
  };
  const { startOrStop } = appCommands({ hosts, all, fleet, epics, where, preferences }, () => confirm(copy.alertStopTitle(locale)), () => {});
  const actions: TrayActions = {
    openSession: (hostId, sessionId) => inWindow(() => where.open(hostId, { sessionId })),
    openEpic: (epic) => inWindow(() => where.openEpic(epic)),
    newSession: () => inWindow(where.write),
    awakeFor: awake.start,
    toggleAwake: awake.toggle,
    setPaused: (paused) => void epics.setPaused(paused),
    checkNow: () => void epics.checkNow(),
    startOrStop: () => inWindow(startOrStop!), // where it asks, and says why it could not
  };
  const draw = desktopTray(bridge);
  let timer: ReturnType<typeof setTimeout> | undefined;
  const drawSoon = () => {
    timer ??= setTimeout(() => {
      timer = undefined;
      const { rows } = all.state();
      const muted = chosenHosts(preferences.state()['notify.mutedHosts']);
      const snapshot = fleet.state().status === 'connected' ? fleet.snapshot.state().value : undefined;
      const count = waiting({ rows, muted }) + (snapshot?.epics.filter(({ status }) => status === 'needs_human').length ?? 0);
      draw({
        title: count > 0 ? String(count) : '',
        tip: holds(awake.state().decision) ? copy.iconWords(locale, { part: 'other' }) : copy.appName(locale),
        items: trayMenu({ rows, muted, snapshot, fleetStopped: fleet.state().status === 'noService', awake: awake.state(), preferences: preferences.state(), locale }, actions),
      });
    }, DRAW_WAIT_MS);
  };
  for (const one of [all, fleet, fleet.snapshot, awake, preferences]) one.subscribe(drawSoon);
  drawSoon();
  return { awake, openAtLogin: { read: () => bridge.ask('openAtLogin'), set: (on: boolean) => bridge.send({ do: 'openAtLogin', on }) } };
}
export type Desktop = ReturnType<typeof startDesktop>;
