import { connect, type Socket } from 'node:net';
import { createScopedLogger } from '@ashulab/universal-logger';
import type { WebSocket } from 'ws';

const log = createScopedLogger('join');

// A WebSocket joined to a service's Unix socket, for the remote connection (`remote/`) and the web one (`web/`): who may open it is theirs to decide, before this.
// What flows after the join is that service's protocol, untouched: one JSON message per text frame on one side, one line on the other.

export const MAX_CONNECTIONS = 64;
// the most a request line may weigh on the longest of the services' sockets (MAX_LINE_BYTES of the sessions service in src/sessions/server.ts, 1 MiB): a `send` of 64,000 characters is 192,000 bytes of
// UTF-8 and more once JSON-escaped, so a smaller frame cap would close the connection (1009) before the service could refuse it with its own code. The engine's socket is stricter (16 KiB) and answers for itself.
export const MAX_MESSAGE_BYTES = 1024 * 1024;
export const HEARTBEAT_MS = 30_000;
export const BUFFER_HIGH = 1024 * 1024;
export const BUFFER_LOW = 256 * 1024;

const serviceNames = ['engine', 'sessions'] as const;
export type ServiceName = (typeof serviceNames)[number];
/** Each service's Unix socket. */
export type ServiceSockets = Record<ServiceName, string>;
/** How to start a service that is not running. */
export type ServiceStarts = Partial<Record<ServiceName, () => Promise<void>>>;

/** The service a path names; an allowlist, since the name picks a socket and never builds a path. */
export const serviceOf = (path: string): ServiceName | null => {
  const name = path.slice(1);
  return (serviceNames as readonly string[]).includes(name) ? (name as ServiceName) : null;
};

/** Joins to the service's socket; null when nothing answers there (the service is not running). */
function open(path: string): Promise<Socket | null> {
  return new Promise((resolve) => {
    const upstream = connect(path);
    upstream.once('connect', () => resolve(upstream));
    upstream.once('error', () => {
      upstream.destroy();
      resolve(null);
    });
  });
}

/** Opens a service's socket. One that is not running is started when a client asks for it, when `starts` says how (one start at a time); null when it is still not there. */
export function serviceReach(sockets: ServiceSockets, starts: ServiceStarts = {}) {
  const starting: Partial<Record<ServiceName, Promise<void>>> = {};
  return async (service: ServiceName): Promise<Socket | null> => {
    const upstream = await open(sockets[service]);
    const start = starts[service];
    if (upstream !== null || start === undefined) return upstream;
    starting[service] ??= start()
      .catch((error) => log.warn(`could not start the ${service} service`, error))
      .finally(() => delete starting[service]);
    await starting[service];
    return open(sockets[service]);
  };
}

/** One WebSocket and one Unix connection, each ending the other. Returns what ends the service's side at once; `ended` is told whenever it ends. */
export function joinService(client: WebSocket, upstream: Socket, { ended, heartbeatMs = HEARTBEAT_MS }: { ended: () => void; heartbeatMs?: number }): () => void {
  let alive = true;
  client.on('pong', () => void (alive = true));
  // a client that stops answering is gone: ending it ends the service's connection, which is how a half-open one never lingers
  const beat = setInterval(() => {
    if (alive === false) return client.terminate();
    alive = false;
    client.ping();
  }, heartbeatMs);
  const end = () => {
    clearInterval(beat);
    ended();
    upstream.destroy();
  };
  client.once('close', end);
  client.on('error', (error) => log.debug('client error', error));
  upstream.on('error', (error) => log.debug('upstream error', error));
  upstream.once('close', () => {
    clearInterval(beat);
    client.close(1001, 'service closed');
  });

  // the service's lines go out one per text frame
  upstream.setEncoding('utf8');
  let pending = '';
  const sent = () => {
    if (client.bufferedAmount < BUFFER_LOW) upstream.resume();
  };
  upstream.on('data', (chunk: string) => {
    pending += chunk;
    for (let at = pending.indexOf('\n'); at >= 0; at = pending.indexOf('\n')) {
      client.send(pending.slice(0, at), sent);
      pending = pending.slice(at + 1);
    }
    if (client.bufferedAmount > BUFFER_HIGH) upstream.pause(); // a slow client does not make the host's replies pile up here
  });

  // the client's frames come in one per line
  client.on('message', (data, isBinary) => {
    alive = true; // a pong can wait behind what the client is sending
    if (isBinary) return client.close(1003, 'text frames only');
    const text = data.toString('utf8');
    if (text.includes('\n')) return client.close(1008, 'one message per frame');
    upstream.write(`${text}\n`);
  });
  return end;
}
