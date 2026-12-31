import type { AllSessions } from './core/app/all-sessions.ts';
import { appMenus, type MenuAction } from './core/app-menu/app-menu.ts';
import type { Command } from './core/app/commands.ts';
import { REPOSITORY } from './core/app/repository.ts';
import type { CommandBus } from './core/app/command-bus.ts';
import { downloadWords, type Calls, type DownloadQuestion } from '../../src/client/call/call.ts';
import { chosenHosts } from './core/app/host-choices.ts';
import { LOCAL, type Hosts } from './core/app/hosts.ts';
import type { Navigation } from './core/app/navigation.ts';
import * as copy from '../../src/client/copy/copy.generated.ts';
import { ANYWHERE, type Dictation } from './core/dictation/dictation.ts';
import type { EpicActions } from './core/fleet/epics/actions.ts';
import type { Fleet } from './core/fleet/fleet.ts';
import { floating } from './core/floating/floating.ts';
import { startOnOpen } from './core/fleet/start-on-open.ts';
import { fleetStanding } from './core/fleet/standing.ts';
import { keepAwake } from './core/keep-awake/keep-awake.ts';
import { watchWork } from './core/keep-awake/work.ts';
import { globalComboOf } from './core/preferences/global-keys.ts';
import { shortcutTable } from './core/preferences/shortcuts.ts';
import { desktopPlatform } from './core/preferences/capabilities.ts';
import type { PreferencesStore } from '../../src/client/preferences/preferences.ts';
import { settingsPath } from './core/settings/place.ts';
import { settingsStore } from './core/settings/settings.ts';
import type { TrayActions, TrayFacts } from './core/tray/facts.ts';
import { trayFace } from './core/tray/icon.ts';
import { trayMenu } from './core/tray/menu.ts';
import { updatesStore } from './core/updates/updates.ts';
import { desktopKeys, desktopTray, followCards, followTranslucency, pageSight, watchPower } from './platform/desktop.ts';
import type { DesktopBridge, GlobalKey } from './platform/desktop-bridge.ts';
import { showNotice } from './platform/notifications.ts';

const DRAW_WAIT_MS = 200;
type App = { bus: CommandBus; hosts: Hosts; all: AllSessions; fleet: Fleet; epics: EpicActions; preferences: PreferencesStore; where: Navigation; calls: Calls; dictation: Dictation; welcome(): void };

/** What the client does only in the desktop app: it holds the machine awake, is in the tray, is seen over the other apps and updates itself. */
export function startDesktop(bridge: DesktopBridge, { bus, hosts, all, fleet, epics, preferences, where, calls, dictation, welcome }: App) {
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
  const isInCall = () => calls.state().phase !== 'off';
  const mayDownload = (question: DownloadQuestion) => {
    bridge.send({ do: 'show' });
    return confirm(downloadWords(question));
  };
  const toggleCall = () => (isInCall() ? calls.hangUp() : void calls.start(mayDownload));
  const toggleMute = () => void (isInCall() && calls.setMuted(calls.state().muted === false));
  const canDictate = () => preferences.state()['dictation.global'] && dictation.missing() === undefined;
  dictation.kept.start();
  const actions: TrayActions = {
    openSession: (hostId, sessionId) => inWindow(() => where.open(hostId, { sessionId })),
    openEpic: (epic) => inWindow(() => where.openEpic(epic)),
    newSession: () => inWindow(where.write),
    newScratch: () => inWindow(() => bus.run('newScratch')),
    awakeFor: awake.start,
    toggleAwake: awake.toggle,
    setPaused: (paused) => void epics.setPaused(paused),
    checkNow: () => void epics.checkNow(),
    startOrStop: () => inWindow(() => bus.run('startOrStop')), // where it asks, and says why it could not
    keepRunning: () => void fleet.keepRunning().catch(() => showNotice({ title: copy.stopKeepFailedTitle(locale), body: copy.stopKeepNoAnswer(locale) }, { sound: false })),
    openSettings: (page) => inWindow(() => where.settings.show(page)),
    toggleCall,
    toggleMute,
    answerCall: (allow) => void calls.answer(allow).catch(() => {}), // what it asks for stays in the menu
    showCall: () => {
      const sessionId = calls.sessionId();
      if (sessionId !== undefined) inWindow(() => where.open(LOCAL, { sessionId }));
    },
    dictate: dictation.toggleAnywhere,
    copyText: (text) => bridge.send({ do: 'copy', text }),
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

  const over = floating({ calls, dictation, preferences, sight: pageSight(bridge.mac) });
  const keys = desktopKeys(bridge, { keepAwake: awake.toggle, call: toggleCall, mute: toggleMute, hangUp: toggleCall, dictate: dictation.toggleAnywhere, letGo: dictation.stopAnywhere, cancelDictation: () => (dictation.session?.state().owner === ANYWHERE ? dictation.session.cancel() : over.dismiss()) });
  const giveKeys = () => {
    const chosen = preferences.state();
    // each is taken from the other apps only while it does something
    const live: Partial<Record<GlobalKey, string | undefined>> = {
      keepAwake: chosen['awake.shortcut'],
      ...(isInCall() ? { mute: chosen['call.shortcut.mute'], hangUp: chosen['call.shortcut.hangUp'] } : { call: chosen['call.shortcut.call'] }),
      ...(canDictate() && { dictate: chosen['dictation.shortcut'] }),
    };
    const named = Object.fromEntries(Object.entries(live).flatMap(([name, stored]) => {
      const combo = globalComboOf(stored ?? '');
      return combo === undefined ? [] : [[name, combo]];
    }));
    void keys.give({ ...named, ...(over.state().shows === 'dictation' && { cancelDictation: 'escape' }) }, preferences.state()['dictation.activation'] === 'hold' && bridge.mac ? 'dictate' : undefined); // Esc is every app's: only while the widget is there
  };
  preferences.subscribe(giveKeys);
  calls.subscribe(giveKeys);
  dictation.subscribeMissing(giveKeys);
  over.subscribe(giveKeys);
  giveKeys();

  bridge.onPick((id) => id === 'floating' && void bridge.ask('floatingSpot').then(over.dragged));

  if (bridge.mac) {
    followTranslucency(bridge, preferences);
    followCards(bridge, preferences);
  }

  const updates = updatesStore({ bridge, preferences });
  const table = shortcutTable(preferences, desktopPlatform(bridge.mac, bridge.installed));
  const offersScratch = () => hosts.find(where.state().hostId)?.catalog.state().offers?.scratch === true;
  let menusShown = '';
  let canUpdate = false;
  const drawMenus = () => {
    const menus = appMenus({ locale, mac: bridge.mac, comboFor: table.comboFor, offersScratch: offersScratch(), canUpdate });
    const text = JSON.stringify(menus);
    if (text === menusShown) return;
    menusShown = text;
    bridge.send({ do: 'menu', ...menus });
  };
  void updates.then((one) => {
    canUpdate = one !== undefined;
    drawMenus();
  });
  const does: Record<MenuAction, () => void> = {
    openWindow: () => {},
    welcome,
    help: () => void window.open(REPOSITORY),
    checkForUpdates: () => {
      where.settings.show(settingsPath('about')); // where it says what it found
      void updates.then((one) => one?.checkNow());
    },
  };
  bridge.onPick((id) => {
    if (id.startsWith('menu/') === false) return;
    const name = id.slice('menu/'.length);
    inWindow(() => (name in does ? does[name as MenuAction]() : bus.run(name as Command)));
  });

  const still = matchMedia('(prefers-reduced-motion: reduce)');
  const draw = desktopTray(bridge);
  let timer: ReturnType<typeof setTimeout> | undefined;
  const drawSoon = () => {
    timer ??= setTimeout(() => {
      timer = undefined;
      drawMenus();
      const { rows, hosts: every } = all.state();
      const chosen = preferences.state();
      const { phase, muted, request, problem } = calls.state();
      const facts: TrayFacts = {
        rows,
        hosts: every,
        muted: chosenHosts(chosen['notify.mutedHosts']),
        offersScratch: offersScratch(),
        fleet: fleetNow(),
        awake: awake.state(),
        preferences: chosen,
        locale,
        mac: bridge.mac,
        now: Date.now(),
        ...(calls.isAvailable && { call: { phase, muted, request, problem, hasLast: calls.sessionId() !== undefined } }),
        ...(dictation.session && { dictation: { entries: dictation.kept.state().value?.entries ?? [], canDictate: canDictate() } }),
      };
      const face = trayFace(facts);
      draw({ ...face, moves: face.moves && still.matches === false }, trayMenu(facts, actions));
    }, DRAW_WAIT_MS);
  };
  still.addEventListener('change', drawSoon);
  for (const one of [all, where, local.catalog, fleet, fleet.starting, fleet.snapshot, settings.fleet, settings.setup, awake, preferences, calls, dictation.kept]) one.subscribe(drawSoon);
  dictation.subscribeMissing(drawSoon);
  drawSoon();
  return {
    awake,
    keys,
    floating: { floating: over, send: bridge.send, openCall: actions.showCall },
    openAtLogin: { read: () => bridge.ask('openAtLogin'), set: (on: boolean) => bridge.send({ do: 'openAtLogin', on }) },
    updates,
  };
}
export type Desktop = ReturnType<typeof startDesktop>;
