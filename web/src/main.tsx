import { createRoot } from 'react-dom/client';
import { askMachine, openHost, openWebSocket, takeAccess } from './connection/browser.ts';
import { fleetConnection } from './core/fleet/fleet.ts';
import { hostsStore } from './core/host/hosts.ts';
import { App } from './features/App.tsx';

await takeAccess().catch(() => {}); // with no access the connection says so
const hosts = hostsStore({ ask: askMachine, openLocal: openWebSocket, openHost, memory: localStorage });
const fleet = fleetConnection(openWebSocket, () => askMachine('startFleet', {}));
addEventListener('pagehide', () => void hosts.saveDrafts()); // what is written outlives the tab
document.addEventListener('visibilitychange', () => {
  const looking = document.visibilityState === 'visible';
  fleet.setLooking(looking);
  if (looking) void hosts.refresh();
});
void hosts.start();
fleet.start();
createRoot(document.getElementById('root')!).render(<App hosts={hosts} fleet={fleet} ask={askMachine} />);
