import { createServer, type IncomingMessage, type ServerResponse } from 'node:http';
import type { Socket } from 'node:net';
import type { Duplex } from 'node:stream';
import { createScopedLogger } from '@ashulab/universal-logger';
import { WebSocketServer, type WebSocket } from 'ws';
import { joinService, MAX_CONNECTIONS, MAX_MESSAGE_BYTES, serviceOf, serviceReach, type ServiceName, type ServiceSockets, type ServiceStarts } from '../join.ts';
import type { WebAccess } from './access.ts';
import { frameBody, framePolicy } from './html-frame.ts';
import { readPage } from './page.ts';
import { joinRemote, openRemote, type RemoteHost } from './remote.ts';

const log = createScopedLogger('web');

// The web connection: `carrier web` on 127.0.0.1, for a browser on this machine. It serves the page and joins its WebSockets to the services' Unix sockets.
//
//   GET  /...                    the page's files, with no token: they are the same for everyone and hold nothing of the person's
//   GET  /frame                 the empty document the HTML pages of the agents are drawn in, under a policy of its own
//   POST /access {"code"}        from the page: changes a one-use code for the token
//   POST /code                   from another `carrier web`, with `Authorization: Bearer <key>`: a new code
//   POST /machine {"cmd",...}     from the page, with `Authorization: Bearer <token>`: what it asks of this machine (`src/machine`), answered like a service answers
//   GET  /engine, /sessions or /audio   from the page: upgrades to a WebSocket joined to that service
//                                a service that does not run is started for it, unless it says `?start=no`
//   GET  /hosts/<id>/sessions    from the page: the same, joined to that service of another machine; never its audio core
//
// Any page open in the browser can reach 127.0.0.1, so every request must name this address in `Host` (a name that was made to resolve here does not), and what gives access must come from this page's own `Origin`.
// A browser cannot put a header on a WebSocket, so the token rides as a subprotocol, `token.<token>`, beside `carrier`, the one that is answered.

const HOST = '127.0.0.1';
const MAX_BODY_BYTES = 16 * 1024;
/** What the page asks with its token can hold a long dictation. */
const MAX_MACHINE_BYTES = 1024 * 1024;
/** How a WebSocket that cannot be joined closes: a page cannot read the status of a refused upgrade, so it is accepted and closed with one of these. */
export const closeCodes = { badToken: 4401, unknownHost: 4404, needsToken: 4411, blocked: 4412, unreachable: 4502, noService: 4503 } as const;

async function readBody(request: IncomingMessage, most = MAX_BODY_BYTES): Promise<string | null> {
  const chunks: Buffer[] = [];
  let size = 0;
  for await (const chunk of request as AsyncIterable<Buffer>) {
    size += chunk.length;
    if (size > most) return null;
    chunks.push(chunk);
  }
  return Buffer.concat(chunks).toString('utf8');
}

const codeOf = (body: string | null): string | null => {
  try {
    const value = JSON.parse(body ?? '') as { code?: unknown } | null;
    return typeof value?.code === 'string' ? value.code : null;
  } catch {
    return null;
  }
};

/** The service a path names, and the host it is of when it is another machine's. */
function placeOf(path: string, sockets: ServiceSockets): { service: ServiceName; hostId?: string } | null {
  const [, hostId, rest] = /^\/hosts\/([0-9a-f-]{36})(\/.*)$/.exec(path) ?? [];
  const service = serviceOf(rest ?? path, hostId === undefined ? sockets : { ...sockets, audio: undefined });
  return service === null ? null : { service, ...(hostId !== undefined && { hostId }) };
}

type WebServer = {
  port: number;
  folder: string;
  access: WebAccess;
  sockets: ServiceSockets;
  starts?: ServiceStarts;
  /** Answers what the page asks of this machine. */
  machine: (body: string) => Promise<unknown>;
  /** The other machine a host id names. */
  hosts: (hostId: string) => RemoteHost | undefined;
};

export async function startWebServer({ port, folder, access, sockets, starts, machine, hosts }: WebServer) {
  const page = readPage(folder);
  const reach = serviceReach(sockets, starts);
  const upstreams = new Set<Socket>();
  const remotes = new Set<WebSocket>();
  const wss = new WebSocketServer({ noServer: true, maxPayload: MAX_MESSAGE_BYTES, perMessageDeflate: false, handleProtocols: (offered) => (offered.has('carrier') ? 'carrier' : false) });

  let host = ''; // `127.0.0.1:<port>`, known once it listens
  const isHere = (request: IncomingMessage) => request.headers.host === host;
  const isOwnPage = (request: IncomingMessage) => isHere(request) && request.headers.origin === `http://${host}`;

  const answer = async (request: IncomingMessage, response: ServerResponse) => {
    const finish = (status: number, body: string | Buffer = '', type = 'application/json', policy = `default-src 'none'; script-src 'self'; style-src 'self'; img-src 'self' data:; font-src 'self'; connect-src 'self' ws://${host}; frame-src http://${host}/frame; base-uri 'none'; form-action 'none'; frame-ancestors 'none'`) => {
      response.writeHead(status, {
        'Content-Type': type,
        'Content-Length': Buffer.byteLength(body),
        'Cache-Control': 'no-store',
        'Content-Security-Policy': policy,
        'Cross-Origin-Resource-Policy': 'same-origin',
        'Referrer-Policy': 'no-referrer',
        'X-DNS-Prefetch-Control': 'off',
        'X-Content-Type-Options': 'nosniff',
      });
      response.end(body);
    };
    if (!isHere(request)) return finish(403);
    const path = new URL(request.url ?? '/', `http://${host}`).pathname;
    if (request.method === 'GET') {
      if (path === '/frame') return finish(200, frameBody, 'text/html; charset=utf-8', framePolicy(host));
      const file = page.get(path);
      return file === undefined ? finish(404) : finish(200, file.body, file.type);
    }
    if (request.method === 'POST' && path === '/access') {
      if (!isOwnPage(request)) return finish(403);
      const code = codeOf(await readBody(request));
      const token = code === null ? null : access.redeem(code);
      return token === null ? finish(401) : finish(200, JSON.stringify({ token }));
    }
    const bearer = /^Bearer (.+)$/.exec(request.headers.authorization ?? '')?.[1] ?? '';
    if (request.method === 'POST' && path === '/machine') {
      if (!isOwnPage(request)) return finish(403);
      if (!access.isToken(bearer)) return finish(401);
      const body = await readBody(request, MAX_MACHINE_BYTES);
      return body === null ? finish(413) : finish(200, JSON.stringify(await machine(body)));
    }
    if (request.method === 'POST' && path === '/code') {
      if (request.headers.origin !== undefined) return finish(403); // a command asks, never a page
      if (!access.isKey(bearer)) return finish(401);
      return finish(200, JSON.stringify({ code: access.newCode() }));
    }
    finish(404);
  };

  const server = createServer((request, response) => {
    answer(request, response).catch((error) => {
      log.error('web request failed', error);
      if (!response.headersSent) response.writeHead(500, { 'Content-Length': 0 });
      response.end();
    });
  });

  const upgrade = async (request: IncomingMessage, socket: Duplex, head: Buffer) => {
    const refuse = (status: string) => void socket.end(`HTTP/1.1 ${status}\r\nConnection: close\r\nContent-Length: 0\r\n\r\n`);
    if (!isOwnPage(request)) {
      log.warn('a WebSocket that is not from this page was refused');
      return refuse('403 Forbidden');
    }
    const { pathname, searchParams } = new URL(request.url ?? '/', `http://${host}`);
    const place = placeOf(pathname, sockets);
    if (place === null) return refuse('404 Not Found');
    const accept = (joined: (client: WebSocket) => void) => wss.handleUpgrade(request, socket, head, joined);
    const close = (why: keyof typeof closeCodes) => accept((client) => client.close(closeCodes[why], why));
    const shown = (request.headers['sec-websocket-protocol'] ?? '').split(',').map((name) => name.trim()).find((name) => name.startsWith('token.'));
    if (shown === undefined || !access.isToken(shown.slice('token.'.length))) return close('badToken');

    if (place.hostId !== undefined) {
      const remote = hosts(place.hostId);
      if (remote === undefined) return close('unknownHost');
      const upstream = await openRemote(remote, place.service);
      if (typeof upstream === 'string') return close(upstream);
      if (socket.destroyed) return upstream.terminate();
      return accept((client) => {
        remotes.add(upstream);
        joinRemote(client, upstream, { ended: () => void remotes.delete(upstream) });
      });
    }
    const upstream = await reach(place.service, searchParams.get('start') !== 'no');
    if (upstream === null) return close('noService');
    upstream.on('error', () => {}); // until the join takes over
    if (socket.destroyed) return void upstream.destroy();
    accept((client) => {
      upstreams.add(upstream);
      joinService(client, upstream, { ended: () => void upstreams.delete(upstream) });
    });
  };
  server.on('upgrade', (request: IncomingMessage, socket: Duplex, head: Buffer) => {
    socket.on('error', (error) => log.debug('web connection error', error));
    upgrade(request, socket, head).catch((error) => {
      log.error('web upgrade failed', error);
      socket.destroy();
    });
  });

  server.maxConnections = MAX_CONNECTIONS;
  await new Promise<void>((resolve, reject) => {
    server.once('error', reject);
    server.listen(port, HOST, resolve);
  });
  server.on('error', (error) => log.error('web server error', error));
  const bound = server.address();
  const boundPort = typeof bound === 'object' && bound !== null ? bound.port : port;
  host = `${HOST}:${boundPort}`;
  return {
    port: boundPort,
    close: () => {
      server.close();
      server.closeAllConnections();
      for (const client of wss.clients) client.terminate();
      for (const upstream of upstreams) upstream.destroy();
      for (const remote of remotes) remote.terminate();
    },
  };
}
