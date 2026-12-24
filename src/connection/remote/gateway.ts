import { createHash, timingSafeEqual } from 'node:crypto';
import { existsSync } from 'node:fs';
import { createServer, type IncomingMessage, type ServerResponse } from 'node:http';
import { connect, type Socket } from 'node:net';
import type { Duplex } from 'node:stream';
import { createScopedLogger } from '@ashulab/universal-logger';
import { WebSocketServer, type WebSocket } from 'ws';
import { protocolVersion } from '../../protocol/messages.ts';
import type { ListenAddress } from '../access/address.ts';
import type { RemoteDevice } from '../access/tailscale.ts';

const log = createScopedLogger('gateway');

// The server's remote connection: a WebSocket a client on another machine opens, which this joins to the engine's or the sessions service's own Unix socket.
// A client on the same machine never comes through here: it opens the Unix socket itself. What flows after the join is that service's protocol, untouched:
// one JSON message per text frame here, one line on the socket.
//
//   GET  /info              the server's identity: {"protocol":3,"serverId":"...","version":"...","services":{"engine":true,"sessions":false}}
//   GET  /engine or /sessions  upgrades to a WebSocket joined to that service; its own hello is the first message
//
// Every request carries `Authorization: Bearer <token>`. A wrong or missing token is a 401 with no body, whatever else is wrong with the request;
// a browser (a request with an Origin) is refused with a 403, since a page must never be able to drive this machine; a device the person blocked is a 403 too, even with the token, with `X-Carrier-Refusal: blocked`;
// a service with no socket is a 503, and so is a caller with no valid token whose device Tailscale did not answer about, with `X-Carrier-Refusal: unanswered`: it passes, so the client tries again instead of blaming its token. The token and the blocked devices are read again while it runs (`recheck`), so a change ends the connections that no longer have a way in.

const MAX_CONNECTIONS = 64;
// the most a request line may weigh on the longest of the services' sockets (MAX_LINE_BYTES of the sessions service in src/sessions/server.ts, 1 MiB): a `send` of 64,000 characters is 192,000 bytes of
// UTF-8 and more once JSON-escaped, so a smaller frame cap would close the connection (1009) before the service could refuse it with its own code. The engine's socket is stricter (16 KiB) and answers for itself.
const MAX_MESSAGE_BYTES = 1024 * 1024;
const HEARTBEAT_MS = 30_000;
const BUFFER_HIGH = 1024 * 1024;
const BUFFER_LOW = 256 * 1024;

export const serviceNames = ['engine', 'sessions'] as const;
export type ServiceName = (typeof serviceNames)[number];
/** Each service's Unix socket. */
export type ServiceSockets = Record<ServiceName, string>;

const digest = (value: string) => createHash('sha256').update(value).digest();

const serviceOf = (path: string): ServiceName | null => {
  const name = path.slice(1);
  return (serviceNames as readonly string[]).includes(name) ? (name as ServiceName) : null;
};

/** Joins to the service's socket; null when nothing answers there (the service is not running). */
function reach(path: string): Promise<Socket | null> {
  return new Promise((resolve) => {
    const upstream = connect(path);
    upstream.once('connect', () => resolve(upstream));
    upstream.once('error', () => {
      upstream.destroy();
      resolve(null);
    });
  });
}

/** Goes with the 403 of a blocked device and the 503 of a check Tailscale did not answer, so a client tells them from another 403 (a browser's, a proxy's in the middle) or 503 (a service that is not running). */
const refusalHeaders = (status: 401 | 403 | 503): Record<string, string> => (status === 401 ? {} : { 'X-Carrier-Refusal': status === 403 ? 'blocked' : 'unanswered' });

/** The status line of a refused upgrade, and what the log says of it. */
const refusals = {
  401: ['401 Unauthorized', "wrong or missing token, and not the owner's own device"],
  403: ['403 Forbidden', 'a blocked device'],
  503: ['503 Service Unavailable', 'no valid token, and Tailscale did not say whose device it is'],
} as const;

const refuseUpgrade = (socket: Duplex, status: string, headers: Record<string, string> = {}) => {
  socket.end(`HTTP/1.1 ${status}\r\n${Object.entries(headers).map(([name, value]) => `${name}: ${value}\r\n`).join('')}Connection: close\r\nContent-Length: 0\r\n\r\n`);
};

export async function startGateway({ address, token, serverId, version, sockets, start, device, blocked = () => false, connected, heartbeatMs = HEARTBEAT_MS }: { address: ListenAddress; token: () => string; serverId: string; version: string; sockets: ServiceSockets; start?: Partial<Record<ServiceName, () => Promise<void>>>; device?: (remoteAddress: string | undefined) => Promise<RemoteDevice | undefined>; blocked?: (device: RemoteDevice) => boolean; connected?: (device: RemoteDevice | undefined) => () => void; heartbeatMs?: number }): Promise<{ port: number; recheck: () => void; close: () => void }> {
  const upstreams = new Set<Socket>();
  const starting: Partial<Record<ServiceName, Promise<void>>> = {};

  /** Who asks: the device behind the connection, when there is a way to tell, and the token it showed. */
  type Caller = { device: RemoteDevice | undefined; shown: Buffer | undefined };
  const callerOf = async (request: IncomingMessage): Promise<Caller> => {
    const header = request.headers.authorization ?? '';
    return { device: await device?.(request.socket.remoteAddress), shown: header.startsWith('Bearer ') ? digest(header.slice('Bearer '.length)) : undefined };
  };
  /** 403 for a blocked device, whatever it shows; else the token or being the owner's own device lets it in; else 503 when Tailscale did not say whose it is. */
  const refusal = ({ device, shown }: Caller): 401 | 403 | 503 | null => {
    if (device !== undefined && blocked(device)) return 403;
    if (device?.own === true) return null;
    if (shown !== undefined && timingSafeEqual(shown, digest(token()))) return null;
    return device?.unanswered === true ? 503 : 401;
  };
  const joined = new Map<WebSocket, { caller: Caller; end: () => void }>();

  const wss = new WebSocketServer({ noServer: true, maxPayload: MAX_MESSAGE_BYTES, perMessageDeflate: false });

  /** One WebSocket and one Unix connection, each ending the other. */
  const join = (client: WebSocket, upstream: Socket, caller: Caller) => {
    upstreams.add(upstream);
    const left = connected?.(caller.device);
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
      upstreams.delete(upstream);
      if (joined.delete(client)) left?.();
      upstream.destroy();
    };
    joined.set(client, { caller, end });
    client.once('close', end);
    client.on('error', (error) => log.debug('gateway client error', error));
    upstream.on('error', (error) => log.debug('gateway upstream error', error));
    upstream.once('close', () => {
      clearInterval(beat);
      upstreams.delete(upstream);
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
  };

  const server = createServer((request: IncomingMessage, response: ServerResponse) => void (async () => {
    const finish = (status: number, body?: unknown) => {
      response.writeHead(status, body === undefined ? { 'Content-Length': 0 } : { 'Content-Type': 'application/json' });
      response.end(body === undefined ? undefined : JSON.stringify(body));
    };
    if (request.headers.origin !== undefined) return finish(403);
    const refused = refusal(await callerOf(request));
    if (refused !== null) {
      for (const [name, value] of Object.entries(refusalHeaders(refused))) response.setHeader(name, value);
      return finish(refused);
    }
    if (request.method !== 'GET' || new URL(request.url ?? '/', 'http://x').pathname !== '/info') return finish(404);
    finish(200, { protocol: protocolVersion, serverId, version, services: { engine: existsSync(sockets.engine), sessions: existsSync(sockets.sessions) } });
  })().catch((error) => {
    log.error('gateway request failed', error);
    if (response.headersSent === false) response.writeHead(500, { 'Content-Length': 0 });
    response.end();
  }));

  server.on('upgrade', (request: IncomingMessage, socket: Duplex, head: Buffer) => {
    socket.on('error', (error) => log.debug('gateway connection error', error));
    void (async () => {
      if (request.headers.origin !== undefined) return refuseUpgrade(socket, '403 Forbidden');
      const caller = await callerOf(request);
      const refuse = (status: 401 | 403 | 503) => {
        const [line, why] = refusals[status];
        log.warn(`client refused (${why}): ${request.socket.remoteAddress ?? '?'}`);
        refuseUpgrade(socket, line, refusalHeaders(status));
      };
      const refused = refusal(caller);
      if (refused !== null) return refuse(refused);
      const service = serviceOf(new URL(request.url ?? '/', 'http://x').pathname);
      if (service === null) return refuseUpgrade(socket, '404 Not Found');
      let upstream = await reach(sockets[service]);
      // a service that is not running is started when a client asks for it (one start at a time), so a server with nobody at the other end does not answer 503 for good
      if (upstream === null && start?.[service] !== undefined) {
        starting[service] ??= start[service]!()
          .catch((error) => log.warn(`could not start the ${service} service`, error))
          .finally(() => delete starting[service]);
        await starting[service];
        upstream = await reach(sockets[service]);
      }
      if (upstream === null) return refuseUpgrade(socket, '503 Service Unavailable');
      upstream.on('error', () => {}); // until the join takes over
      if (socket.destroyed) return void upstream.destroy();
      const late = refusal(caller); // it was blocked, or the token renewed, while the service started
      if (late !== null) {
        upstream.destroy();
        return refuse(late);
      }
      wss.handleUpgrade(request, socket, head, (client) => join(client, upstream, caller));
    })().catch((error) => {
      log.error('gateway upgrade failed', error);
      socket.destroy();
    });
  });

  server.maxConnections = MAX_CONNECTIONS;
  server.on('error', (error) => log.error('gateway error', error));
  await new Promise<void>((resolve, reject) => {
    server.once('error', reject);
    server.listen(address.port, address.host, resolve);
  });
  const bound = server.address();
  return {
    port: typeof bound === 'object' && bound !== null ? bound.port : address.port,
    /** Ends the connections whose device is blocked now, or that came in with a token that is no longer the one. */
    recheck: () => {
      for (const [client, { caller, end }] of joined) {
        if (refusal(caller) === null) continue;
        client.close(1008, 'no longer allowed');
        end(); // the service's side now: a client that does not answer the close could go on sending
      }
    },
    close: () => {
      server.close();
      for (const client of wss.clients) client.terminate();
      for (const upstream of upstreams) upstream.destroy();
    },
  };
}
