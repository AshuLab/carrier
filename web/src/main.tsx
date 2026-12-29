import { createRoot } from 'react-dom/client';
import './index.css';
import { Providers } from './components/Providers.tsx';
import { askMachine, openHost, openLocal, takeAccess } from './connection/browser.ts';
import { audioClient } from '../../src/client/audio/client.ts';
import { deviceList } from './core/audio/device-list.ts';
import { audioModels } from '../../src/client/audio/models.ts';
import { deviceTest } from './core/audio/device-test.ts';
import { ANYWHERE, dictation } from './core/dictation/dictation.ts';
import { speechRecognizer } from './core/dictation/listen.ts';
import { recordingPlayer } from './core/dictation/recording.ts';
import { dictationSounds } from './core/dictation/sounds.ts';
import { speechEngine } from '../../src/client/call/audio-engine.ts';
import { callStore } from '../../src/client/call/call.ts';
import { voiceSample } from './core/call/sample.ts';
import { checksStore } from './core/machine/checks.ts';
import { onboarding } from './core/onboarding/onboarding.ts';
import { choicesStore } from './core/onboarding/choices.ts';
import { epicAnswers } from './core/fleet/epics/answers.ts';
import { epicActions } from './core/fleet/epics/actions.ts';
import { fleetConnection } from './core/fleet/fleet.ts';
import { allSessions } from './core/app/all-sessions.ts';
import { commandBus } from './core/app/command-bus.ts';
import { LOCAL, hostsStore } from './core/app/hosts.ts';
import { navigation } from './core/app/navigation.ts';
import { serverSwitch } from './core/app/server-switch.ts';
import { ASIDE_KEY, asideMessages } from './core/message/aside.ts';
import type { Notice } from './core/notifications/notices.ts';
import { notifications } from './core/notifications/notifications.ts';
import { browserPlatform, desktopPlatform } from './core/preferences/capabilities.ts';
import { backgroundStore } from './core/preferences/background-store.ts';
import { PREFERENCES_KEY, preferencesStore } from '../../src/client/preferences/preferences.ts';
import { epicLimitWatch } from './core/usage/limits.ts';
import { startDesktop } from './desktop.ts';
import { Look } from './features/look/Look.tsx';
import { App } from './features/shell/App.tsx';
import * as copy from '../../src/client/copy/copy.generated.ts';
import { noticeWords } from './features/notice-words.ts';
import { audioHardware } from './platform/audio-hardware.ts';
import { followColorScheme } from './platform/color-scheme.ts';
import { offlineCopies } from '../../src/client/base/copies.ts';
import { browserCopies } from './platform/kept-copies.ts';
import { browserFiles } from './platform/kept-files.ts';
import { browserPictures } from './platform/pictures.ts';
import { deliver, desktopPermissions } from './platform/desktop.ts';
import { keepPage } from './platform/local-file.ts';
import { openMicrophone } from './platform/microphone.ts';
import { openSpeaker } from './platform/speaker.ts';
import { askToNotify, browserPermissions, mayNotify, sharedTabs, showNotice } from './platform/notifications.ts';

await takeAccess().catch(() => {}); // with no access the connection says so
const preferences = preferencesStore(localStorage);
const scheme = followColorScheme(preferences);
const kept = browserFiles();
const background = backgroundStore({ preferences, scheme, pictures: browserPictures(kept) });
const server = serverSwitch(preferences, () => hosts.find(LOCAL)!.connection);
const openWebSocket = openLocal(server.starts);
const copies = offlineCopies(browserCopies(), () => preferences.state()['storage.cacheLimit']);
const hosts = hostsStore({ ask: askMachine, openLocal: openWebSocket, openHost, memory: localStorage, copies });
const fleet = fleetConnection(openWebSocket, () => askMachine('startFleet', {}), localStorage);
const bridge = window.carrierDesktop;
if (bridge) {
  const readAccent = () => void bridge.ask('accent').then(scheme.setSystemAccent);
  readAccent();
  bridge.onPick((id) => id === 'accent' && readAccent());
}
if (bridge?.mac) document.documentElement.dataset.window = 'inset';
// this machine's alone: what a person says is heard where their `carrier web` is
const audio = audioClient(openWebSocket);
const recognizer = speechRecognizer({ client: audio, microphone: openMicrophone, preferences, locale: navigator.language });
const dictated = dictation({ ask: askMachine, preferences, recognizer, ...(bridge && { deliver: (text) => deliver(bridge, text) }) });
recognizer.start();
dictated.start();
const sounds = dictated.session && dictationSounds({ session: dictated.session, preferences, speaker: openSpeaker, owner: ANYWHERE });
const recording = recordingPlayer({ ask: askMachine, speaker: openSpeaker, preferences });
const devices = deviceList({ hardware: audioHardware, preferences });
void devices.start();
const platform = bridge ? desktopPlatform(bridge.mac, bridge.installed) : browserPlatform(navigator.platform.startsWith('Mac'));
const where = navigation(hosts, localStorage, sessionStorage);
const aside = asideMessages(localStorage, kept);
const all = allSessions(hosts, copy.serversThisMac(navigator.language));
const { inFront, badge } = sharedTabs(() => notices.start());
const openerOf = (notice: Notice) => {
  if ('session' in notice) return () => where.open(notice.session.hostId, { sessionId: notice.session.sessionId });
  return 'epic' in notice ? () => where.openEpic(notice.epic) : undefined;
};
const notices = notifications({
  hosts, fleet, preferences, inFront,
  badge: (count) => {
    badge(count);
    bridge?.send({ do: 'badge', count });
  },
  show: (notice, how) => showNotice(noticeWords(notice, all.state().hosts), { ...how, open: () => {
    bridge?.send({ do: 'show' }); // its window can be hidden
    openerOf(notice)?.();
  } }),
});
addEventListener('storage', ({ key }) => {
  if (key === PREFERENCES_KEY) preferences.refresh();
  if (key === ASIDE_KEY) aside.refresh();
});
keepPage();
addEventListener('pagehide', () => void hosts.saveDrafts()); // what is written outlives the tab
bridge?.onPick((id) => id === 'quitting' && void hosts.saveDrafts().then(() => bridge.send({ do: 'saved' })));
/** What is on screen is read, while somebody looks at the page. */
const look = () => {
  const { hostId, session } = where.state();
  for (const host of hosts.state().hosts) host.owed.look(host.id === hostId && document.visibilityState === 'visible' ? session?.sessionId : undefined);
};
where.subscribe(look);
document.addEventListener('visibilitychange', () => {
  look();
  const looking = document.visibilityState === 'visible';
  fleet.setLooking(looking);
  if (looking) void hosts.refresh();
});
const checks = checksStore(askMachine, hosts.find(LOCAL)!.connection);
const choices = choicesStore({ ask: hosts.find(LOCAL)!.connection.ask, written: () => void hosts.find(LOCAL)!.catalog.refresh() });
const firstRun = onboarding({ preferences, checks, land: where.write, permissions: bridge ? desktopPermissions(bridge) : browserPermissions });
addEventListener('focus', firstRun.look);
void hosts.start();
const isShown = (sessionId: string) => where.state().hostId === LOCAL && where.state().session?.sessionId === sessionId;
const calls = callStore({ host: hosts.find(LOCAL)!, preferences, locale: navigator.language, isShown, engine: speechEngine({ client: audio, microphone: openMicrophone, speaker: openSpeaker, preferences, locale: navigator.language }) });
const deviceTests = deviceTest({
  microphone: openMicrophone, speaker: openSpeaker, preferences,
  isBusy: () => ['off', 'stopped'].includes(calls.state().phase) === false || (dictated.session?.state().status ?? 'idle') !== 'idle',
  opened: () => void devices.refresh(),
});
all.start();
const isLimited = epicLimitWatch();
fleet.snapshot.subscribe(() => {
  const { value } = fleet.snapshot.state();
  if (value !== undefined && isLimited(value)) void hosts.find(LOCAL)?.usage.checkAgain();
});
fleet.start();
const epics = epicActions(fleet);
epics.start();
const answers = epicAnswers({ fleet, host: hosts.find(LOCAL)!.connection, memory: localStorage });
answers.start();
const bus = commandBus();
firstRun.start();
const desktop = bridge && startDesktop(bridge, { bus, hosts, all, fleet, epics, preferences, where, calls, dictation: dictated, welcome: firstRun.show });
const testNotice = { title: copy.notificationTestTitle(navigator.language), body: copy.notificationTestBody(navigator.language) };
createRoot(document.getElementById('root')!).render(
  <Look preferences={preferences}><Providers>
    <App
      hosts={hosts}
      all={all}
      aside={aside}
      fleet={fleet}
      epics={epics}
      answers={answers}
      bus={bus}
      ask={askMachine}
      preferences={preferences}
      background={background}
      copies={copies}
      platform={platform}
      dictation={dictated}
      recording={recording}
      sounds={sounds}
      models={audioModels(audio, preferences)}
      audio={{ list: devices, test: deviceTests }}
      server={server}
      calls={calls}
      voiceSample={voiceSample({ client: audio, speaker: openSpeaker, preferences })}
      where={where}
      firstRun={firstRun}
      choices={choices}
      checks={checks}
      desktop={desktop}
      permission={{ mayNotify, askToNotify, test: () => showNotice(testNotice, { sound: preferences.state()['notify.sound'] }) }}
    />
  </Providers></Look>,
);
