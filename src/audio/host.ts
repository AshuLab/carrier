import { join } from 'node:path';
import { createScopedLogger, LogLevel } from '@ashulab/universal-logger';
import { audioPlacesOf, carrierHome } from '../config/places.ts';
import { installFileLogging } from '../logging/logger.ts';
import { realClock } from '../orchestration/clock.ts';
import { idleExit } from '../sessions/idle.ts';
import { acquireLock } from '../storage/lock.ts';
import { detectorFrom, engines } from './engines/index.ts';
import { catalog, speechDetector } from './models/catalog.ts';
import { diskModelStore } from './models/disk-store.ts';
import type { ModelStore } from './models/store.ts';
import { startAudioServer } from './server.ts';
import { audioService, type AudioServiceDeps } from './service.ts';

export class AudioHostBusy extends Error {}

/** What touches the outside world, replaceable so a test runs the whole host without models, logging or ending the process. */
export type AudioHostDeps = Pick<AudioServiceDeps, 'engines' | 'detectorFrom' | 'clock'> & {
  store: (folder: string, inUse: (id: string) => boolean) => ModelStore;
  installLogging: (file: string, level: LogLevel) => void;
  /** Called once the host has closed everything. */
  exit: (code: number) => void;
  idleMs?: number;
  /** Whether SIGINT, SIGTERM and SIGHUP end the host. */
  signals: boolean;
};

const realDeps: AudioHostDeps = { store: (folder, inUse) => diskModelStore({ models: catalog, detector: speechDetector, folder, inUse }), engines, detectorFrom, clock: realClock, installLogging: installFileLogging, exit: process.exit, signals: true };

/**
 * Runs the audio core from the Carrier folder alone: its lock, socket, models and log under `audio/`.
 * Throws AudioHostBusy when another one holds the lock. The returned `stop()` is the one shutdown (`stop` request, idle exit, signals).
 */
export async function startAudioHost(overrides: Partial<AudioHostDeps> = {}) {
  const deps = { ...realDeps, ...overrides };
  const places = audioPlacesOf();
  const lock = acquireLock(places.state);
  if (lock.ok === false) throw new AudioHostBusy(`Another audio core is already running on ${places.dir}`);
  deps.installLogging(join(places.logs, 'audio-host.log'), LogLevel.INFO);
  const log = createScopedLogger('audio');
  let service: ReturnType<typeof audioService> | undefined;
  const store = deps.store(places.models, (id) => service?.inUse(id) ?? false);
  service = audioService({ store, engines: deps.engines, detectorFrom: deps.detectorFrom, clock: deps.clock });
  let server: { close: () => void } | undefined;
  let idle: ReturnType<typeof idleExit> | undefined;
  let unsubscribe = () => {};
  const close = () => {
    idle?.stop();
    unsubscribe();
    server?.close();
    store.close();
    service.close();
    lock.release();
  };
  let stopping: Promise<void> | undefined;
  const stop = () =>
    (stopping ??= (async () => {
      close();
      log.info('audio core stopped');
      deps.exit(0);
    })());
  // a download goes on with no client
  idle = idleExit({ clock: deps.clock, afterMs: deps.idleMs, live: () => store.list().filter((model) => model.state.is === 'downloading').length, exit: stop });
  unsubscribe = store.subscribe(() => idle.recheck());
  try {
    server = await startAudioServer({ path: places.socket, startedAt: deps.clock.now(), service, stop, clients: { joined: () => idle.joined(), left: () => idle.left() } });
  } catch (error) {
    close();
    throw error;
  }
  if (deps.signals) for (const signal of ['SIGINT', 'SIGTERM', 'SIGHUP'] as const) process.on(signal, () => void stop());
  log.info('audio core started', { folder: carrierHome() });
  return { stop };
}
