import { createScopedLogger } from '@ashulab/universal-logger';
import { audioPlacesOf, enginePlacesOf, serverStatePathOf, sessionsPlacesOf, sessionsSocketIn } from '../../../config/places.ts';
import { agentState } from '../../../connection/access/launchd.ts';
import { runningServer } from '../../../connection/access/state.ts';
import { version as mine } from '../../../protocol/version.ts';
import { connectControl, ControlUnreachable, type CarrierClient } from '../control-client.ts';
import { socketGone } from './control.ts';
import { serverStart, serverStop } from './server-control.ts';
import { startFleet } from './web-machine.ts';

// After an update, what still runs of the version before is replaced once it is free: the rules of the Mac app (`Lifecycle/HostReplacement.swift`, `EngineReplacement.swift`).

const log = createScopedLogger('web');
const EVERY_MS = 15_000;

/** A version that is not numbers and dots, on either side, is never older. */
export function isOlder(running: string, installed: string): boolean {
  const numbers = (text: string) => (/^\d+(\.\d+)*$/.test(text) ? text.split('.').map(Number) : undefined);
  const [one, other] = [numbers(running), numbers(installed)];
  if (one === undefined || other === undefined) return false;
  const at = Array.from({ length: Math.max(one.length, other.length) }, (_, place) => (one[place] ?? 0) - (other[place] ?? 0)).find((apart) => apart !== 0);
  return at !== undefined && at < 0;
}

/** Whoever answers there, whatever protocol it speaks. */
const reach = (path: string) =>
  connectControl(path, { anyProtocol: true }).catch((error: unknown) => {
    if (error instanceof ControlUnreachable) return undefined;
    throw error;
  });
async function stop(client: CarrierClient, path: string): Promise<void> {
  await client.request('stop');
  if ((await socketGone(path)) === false) throw new Error('it did not go after the stop');
}

type Look = {
  /** Each says whether nothing older is left there. */
  sessions(): Promise<boolean>;
  audio(): Promise<boolean>;
  fleet(): Promise<boolean>;
  server(): Promise<boolean>;
};

export function olderServices(folder: string, { installed = mine, start = startFleet } = {}): Look {
  const sessionsSocket = sessionsSocketIn(sessionsPlacesOf(folder).state);
  let wasPaused: boolean | undefined;

  const withOlder = async (path: string, replace: (client: CarrierClient) => Promise<boolean>) => {
    const client = await reach(path);
    try {
      return client === undefined || isOlder(client.hello.version, installed) === false || (await replace(client));
    } finally {
      client?.close();
    }
  };
  const isIdle = async (client: CarrierClient) => ((await client.request('list')) as { sessions: { state: string }[] }).sessions.every(({ state }) => state === 'idle');

  return {
    // the page starts the new one when it connects
    sessions: () => withOlder(sessionsSocket, async (client) => {
      if ((await isIdle(client)) === false) return false;
      await stop(client, sessionsSocket);
      return true;
    }),
    audio: () => withOlder(audioPlacesOf(folder).socket, async (client) => (await stop(client, audioPlacesOf(folder).socket), true)),
    fleet: () => withOlder(enginePlacesOf(folder).socket, async (client) => {
      const { socket } = enginePlacesOf(folder);
      const { paused, sessions, runningEpics } = (await client.request('snapshot')) as { paused: boolean; sessions?: unknown[]; runningEpics: number };
      if ((sessions?.length ?? runningEpics) > 0) {
        // no new work, or the queue would keep it busy for ever
        if (wasPaused === undefined && paused === false) await client.request('pause');
        wasPaused ??= paused;
        return false;
      }
      await stop(client, socket);
      await start(folder);
      if (wasPaused ?? paused) {
        const next = await reach(socket);
        await next?.request('pause');
        next?.close();
      }
      return true;
    }),
    server: async () => {
      const running = runningServer(serverStatePathOf(folder));
      if (running === undefined || isOlder(running.version, installed) === false) return true;
      const client = await reach(sessionsSocket);
      const isFree = client === undefined || (await isIdle(client).finally(() => client.close()));
      if (isFree === false) return false;
      await serverStop(folder);
      await serverStart(folder, (await agentState()).installed ? {} : { listen: `${running.host}:${running.port}` });
      return true;
    },
  };
}

/** Looks at each until nothing older is left. A look that fails leaves what runs alone, says why in the log and is tried again. */
export async function replaceOlder(looks: Record<string, () => Promise<boolean>>, everyMs = EVERY_MS): Promise<void> {
  const left: [string, () => Promise<boolean>][] = [];
  for (const [name, look] of Object.entries(looks)) {
    const isDone = await look().catch((error: unknown) => (log.warn(`the older ${name} was left alone`, { reason: error instanceof Error ? error.message : String(error) }), false));
    if (isDone === false) left.push([name, look]);
  }
  if (left.length > 0) setTimeout(() => void replaceOlder(Object.fromEntries(left), everyMs), everyMs).unref();
}
