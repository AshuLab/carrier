import { mkdirSync } from 'node:fs';
import { dirname } from 'node:path';
import { createScopedLogger, LogLevel } from '@ashulab/universal-logger';
import { sessionsPlacesOf, sessionsSocketIn, controlSocketIn, enginePlacesOf, serverIdPathOf, serverLogPathOf, serverStatePathOf, serverTokenPathOf } from '../../../config/places.ts';
import { version } from '../../../protocol/version.ts';
import { defaultListen, type ListenAddress } from '../../../connection/access/address.ts';
import { resolveListen } from '../../../connection/access/listen.ts';
import { serverId, serverToken } from '../../../connection/access/identity.ts';
import { ownDeviceCheck } from '../../../connection/access/tailscale.ts';
import { removeServerState, writeServerState } from '../../../connection/access/state.ts';
import { startGateway } from '../../../connection/remote/gateway.ts';
import { installFileLogging } from '../../../logging/logger.ts';
import { join } from 'node:path';
import { CliError } from '../cli-error.ts';
import { startDetached } from '../detached.ts';
import type { Flags } from '../args.ts';

/**
 * `carrier server`: the server's remote connection in the foreground, from the Carrier folder alone, until a signal. It listens on `--listen` (this machine's loopback by
 * default; a Tailscale address to be reached from another machine) for WebSockets, checks a token and joins each client to the engine's or the sessions service's Unix socket. It starts the
 * sessions service when a client asks for it and it is not running (the service leaves a minute after its last client), and never the engine, which needs a config. It says of itself in `server.json`
 * while it listens, which is what `carrier server start|stop|status` and the app read.
 */
export async function serverCommand(folder: string, flags: Flags) {
  let address: ListenAddress;
  try {
    // `tailscale` waits for Tailscale to run, which is what lets launchd start the server at login before it is up
    address = await resolveListen(flags.listen ?? defaultListen, { say: (text) => process.stdout.write(`${text}\n`) });
  } catch (error) {
    throw new CliError(2, `--listen: ${error instanceof Error ? error.message : String(error)}`);
  }
  const tokenFile = serverTokenPathOf(folder);
  const idFile = serverIdPathOf(folder);
  let token: string;
  let id: string;
  try {
    mkdirSync(dirname(serverLogPathOf(folder)), { recursive: true, mode: 0o700 });
    token = serverToken(tokenFile);
    id = serverId(idFile);
  } catch (error) {
    throw new CliError(1, error instanceof Error ? error.message : String(error));
  }
  installFileLogging(serverLogPathOf(folder), LogLevel.INFO);
  const log = createScopedLogger('server');
  const sockets = { engine: controlSocketIn(enginePlacesOf(folder).state), sessions: sessionsSocketIn(sessionsPlacesOf(folder).state) };
  let gateway: Awaited<ReturnType<typeof startGateway>>;
  try {
    gateway = await startGateway({
      address, token, serverId: id, version, sockets, identity: ownDeviceCheck(),
      start: { sessions: async () => void (await startDetached({ label: 'The sessions service', args: ['sessions-host'], socketPath: sockets.sessions, logPath: join(sessionsPlacesOf(folder).logs, 'start.log') })) },
    });
  } catch (error) {
    log.error('the front door could not open', error);
    throw new CliError(1, `could not listen on ${address.host}:${address.port}: ${error instanceof Error ? error.message : String(error)}`);
  }
  log.info(`front door open on ${address.host}:${gateway.port}, server ${id}`);
  const statePath = serverStatePathOf(folder);
  writeServerState(statePath, { pid: process.pid, host: address.host, port: gateway.port, startedAt: Date.now(), serverId: id, version });
  let closing = false;
  for (const signal of ['SIGINT', 'SIGTERM', 'SIGHUP'] as const) {
    process.on(signal, () => {
      if (closing) return;
      closing = true;
      removeServerState(statePath);
      gateway.close();
      process.exit(0);
    });
  }
  process.stdout.write(`Carrier server listening on ${address.host}:${gateway.port} (pid ${process.pid}).\nServer id ${id}. A remote client opens ws://${address.host}:${gateway.port}/sessions or /engine with the header Authorization: Bearer <the token in ${tokenFile}>, or with no token from another device of the same Tailscale user.\n`);
}
