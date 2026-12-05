import { mkdirSync } from 'node:fs';
import { dirname } from 'node:path';
import { createScopedLogger, LogLevel } from '@ashulab/universal-logger';
import { sessionsPlacesOf, sessionsSocketIn, controlSocketIn, enginePlacesOf, serverIdPathOf, serverLogPathOf, serverTokenPathOf } from '../../../config/places.ts';
import { version } from '../../../protocol/version.ts';
import { defaultListen, parseListen, type ListenAddress } from '../../../connection/access/address.ts';
import { serverId, serverToken } from '../../../connection/access/identity.ts';
import { startGateway } from '../../../connection/remote/gateway.ts';
import { installFileLogging } from '../../../logging/logger.ts';
import { CliError } from '../cli-error.ts';
import type { Flags } from '../args.ts';

/**
 * `carrier server`: the server's remote connection in the foreground, from the Carrier folder alone, until a signal. It listens on `--listen` (this machine's loopback by
 * default; a Tailscale address to be reached from another machine) for WebSockets, checks a token and joins each client to the engine's or the sessions service's Unix socket. It starts neither.
 */
export async function serverCommand(folder: string, flags: Flags) {
  let address: ListenAddress;
  try {
    address = parseListen(flags.listen ?? defaultListen);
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
    gateway = await startGateway({ address, token, serverId: id, version, sockets });
  } catch (error) {
    log.error('the front door could not open', error);
    throw new CliError(1, `could not listen on ${address.host}:${address.port}: ${error instanceof Error ? error.message : String(error)}`);
  }
  log.info(`front door open on ${address.host}:${gateway.port}, server ${id}`);
  let closing = false;
  for (const signal of ['SIGINT', 'SIGTERM', 'SIGHUP'] as const) {
    process.on(signal, () => {
      if (closing) return;
      closing = true;
      gateway.close();
      process.exit(0);
    });
  }
  process.stdout.write(`Carrier server listening on ${address.host}:${gateway.port} (pid ${process.pid}).\nServer id ${id}. A remote client opens ws://${address.host}:${gateway.port}/sessions or /engine with the header Authorization: Bearer <the token in ${tokenFile}>.\n`);
}
