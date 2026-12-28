import { join } from 'node:path';
import type { Socket } from 'node:net';
import { createScopedLogger, LogLevel } from '@ashulab/universal-logger';
import { Refused } from '../../web/src/connection/service.ts';
import { callPlacesOf } from '../config/places.ts';
import { openLocalListener } from '../connection/local/listener.ts';
import { installFileLogging } from '../logging/logger.ts';
import { realClock } from '../orchestration/clock.ts';
import { protocolVersion, refused, type Reply } from '../protocol/messages.ts';
import { version } from '../protocol/version.ts';
import { idleExit } from '../sessions/idle.ts';
import { ChatRefused } from '../sessions/runner.ts';
import { acquireLock } from '../storage/lock.ts';
import { callRequest } from './requests.ts';
import { callService, localTransport } from './service.ts';
import { settingsFile } from './settings.ts';

const MAX_LINE_BYTES = 1024 * 1024;

export class CallHostBusy extends Error {}

/** Runs the call service from the Carrier folder alone. `reach` opens the socket of another service of this machine, starting it when it does not run. */
export async function startCallHost({ reach }: { reach: (service: 'sessions' | 'audio') => Promise<Socket | null> }) {
  const places = callPlacesOf();
  const lock = acquireLock(places.state);
  if (lock.ok === false) throw new CallHostBusy(`Another call service is already running on ${places.dir}`);
  installFileLogging(join(places.logs, 'call-host.log'), LogLevel.INFO);
  const log = createScopedLogger('call');
  const service = callService(localTransport(reach), settingsFile(places.settings));
  let server: { close: () => void } | undefined;
  const stop = async () => {
    idle.stop();
    server?.close();
    service.close();
    lock.release();
    log.info('call service stopped');
    process.exit(0);
  };
  const idle = idleExit({ clock: realClock, live: () => 0, exit: stop });
  const answer = async (line: string, client: ReturnType<typeof service.connect>): Promise<Reply> => {
    let value: unknown;
    try {
      value = JSON.parse(line);
    } catch {
      return refused(null, 'request.invalidJson', 'invalid JSON');
    }
    const parsed = callRequest.safeParse(value);
    if (parsed.success === false) return refused(null, 'request.invalid', 'invalid request');
    try {
      return { id: parsed.data.id, ok: true, data: await client.handle(parsed.data) };
    } catch (error) {
      if (error instanceof ChatRefused) return refused(parsed.data.id, error.code, error.message, error.params);
      if (error instanceof Refused && error.code !== undefined) return refused(parsed.data.id, error.code, error.message, error.params); // what the audio core or the sessions service said
      log.error(`${parsed.data.cmd} failed`, error);
      return refused(parsed.data.id, 'request.internal', 'internal error');
    }
  };
  server = await openLocalListener({
    path: places.socket,
    name: 'call',
    maxLineBytes: MAX_LINE_BYTES,
    hello: { event: 'hello', protocol: protocolVersion, pid: process.pid, startedAt: Date.now(), version },
    connect: (connection) => {
      idle.joined();
      const send = (message: unknown) => void (connection.destroyed || connection.send(message));
      const client = service.connect(send);
      return {
        line: (line) => void answer(line, client).then(send),
        closed: () => {
          client.close();
          idle.left();
        },
      };
    },
  });
  for (const signal of ['SIGINT', 'SIGTERM', 'SIGHUP'] as const) process.on(signal, () => void stop());
  log.info('call service started');
}
