import { createRoot } from 'react-dom/client';
import { askMachine, openHost, openWebSocket, takeAccess } from './connection/browser.ts';
import { dictation } from './core/dictation/dictation.ts';
import { fleetConnection } from './core/fleet/fleet.ts';
import { hostsStore } from './core/host/hosts.ts';
import { notifications } from './core/notifications/notifications.ts';
import { browserPlatform } from './core/preferences/platform.ts';
import { PREFERENCES_KEY, preferencesStore } from './core/preferences/preferences.ts';
import { App } from './features/App.tsx';
import { noticeWords } from './features/settings/notice-words.ts';
import { showCount, showNotice } from './platform/notifications.ts';

await takeAccess().catch(() => {}); // with no access the connection says so
const hosts = hostsStore({ ask: askMachine, openLocal: openWebSocket, openHost, memory: localStorage });
const fleet = fleetConnection(openWebSocket, () => askMachine('startFleet', {}));
const preferences = preferencesStore(localStorage);
const dictated = dictation({ ask: askMachine, preferences }); // no recognizer yet: the speech engine is to be chosen
const platform = browserPlatform(navigator.platform.startsWith('Mac'));
const notices = notifications({
  hosts,
  fleet,
  preferences,
  inFront: () => document.visibilityState === 'visible' && document.hasFocus(),
  show: (notice, how) => showNotice(noticeWords(notice), how),
  badge: showCount,
});
addEventListener('storage', ({ key }) => {
  if (key === PREFERENCES_KEY) preferences.refresh();
});
addEventListener('pagehide', () => void hosts.saveDrafts()); // what is written outlives the tab
document.addEventListener('visibilitychange', () => {
  const looking = document.visibilityState === 'visible';
  fleet.setLooking(looking);
  if (looking) void hosts.refresh();
});
void hosts.start();
fleet.start();
notices.start();
createRoot(document.getElementById('root')!).render(<App hosts={hosts} fleet={fleet} ask={askMachine} preferences={preferences} platform={platform} dictation={dictated} />);
