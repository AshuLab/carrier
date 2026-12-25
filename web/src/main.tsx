import { createRoot } from 'react-dom/client';
import { openWebSocket, startFleet, takeAccess } from './connection/browser.ts';
import { catalogStore } from './core/host/catalog.ts';
import { conversations } from './core/chat/conversations.ts';
import { fleetConnection } from './core/fleet/fleet.ts';
import { hostConnection } from './core/host/host.ts';
import { newSessionStore } from './core/new-session/new-session.ts';
import { sessionsStore } from './core/sessions/sessions.ts';
import { App } from './features/App.tsx';

await takeAccess().catch(() => {}); // with no access the connection says so
const host = hostConnection(openWebSocket);
const sessions = sessionsStore(host);
const catalog = catalogStore(host);
const newSession = newSessionStore(host, catalog);
const all = conversations(host, localStorage);
const fleet = fleetConnection(openWebSocket, startFleet);
sessions.start();
catalog.start();
newSession.start();
addEventListener('pagehide', () => {
  // what is written outlives the tab
  void newSession.saveDraft().catch(() => {});
  void all.saveDrafts();
});
document.addEventListener('visibilitychange', () => fleet.setLooking(document.visibilityState === 'visible'));
host.start();
fleet.start();
createRoot(document.getElementById('root')!).render(<App host={host} sessions={sessions} catalog={catalog} newSession={newSession} all={all} fleet={fleet} />);
