import { createRoot } from 'react-dom/client';
import { openWebSocket, takeAccess } from './connection/browser.ts';
import { catalogStore } from './core/catalog.ts';
import { hostConnection } from './core/host.ts';
import { newSessionStore } from './core/new-session.ts';
import { sessionsStore } from './core/sessions.ts';
import { App } from './features/App.tsx';

await takeAccess().catch(() => {}); // with no access the connection says so
const host = hostConnection(openWebSocket);
const sessions = sessionsStore(host);
const catalog = catalogStore(host);
const newSession = newSessionStore(host, catalog);
sessions.start();
catalog.start();
newSession.start();
addEventListener('pagehide', () => void newSession.saveDraft().catch(() => {})); // what is written outlives the tab
host.start();
createRoot(document.getElementById('root')!).render(<App host={host} sessions={sessions} catalog={catalog} newSession={newSession} />);
