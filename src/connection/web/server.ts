import { readdirSync, readFileSync } from 'node:fs';
import { createServer, type IncomingMessage, type ServerResponse } from 'node:http';
import type { Socket } from 'node:net';
import { extname, join, sep } from 'node:path';
import type { Duplex } from 'node:stream';
import { createScopedLogger } from '@ashulab/universal-logger';
import { WebSocketServer } from 'ws';
import { joinService, MAX_CONNECTIONS, MAX_MESSAGE_BYTES, serviceOf, serviceReach, type ServiceSockets, type ServiceStarts } from '../join.ts';
import type { WebAccess } from './access.ts';

const log = createScopedLogger('web');

// The web connection: `carrier web` on 127.0.0.1, for a browser on this machine. It serves the page and joins its WebSockets to the services' Unix sockets.
//
//   GET  /...                    the page's files, with no token: they are the same for everyone and hold nothing of the person's
//   POST /access {"code"}        from the page: changes a one-use code for the token
//   POST /code                   from another `carrier web`, with `Authorization: Bearer <key>`: a new code
//   POST /fleet                   from the page, with `Authorization: Bearer <token>`: starts Fleet, which goes on when this ends
//   GET  /engine or /sessions    from the page: upgrades to a WebSocket joined to that service
//
// Any page open in the browser can reach 127.0.0.1, so every request must name this address in `Host` (a name that was made to resolve here does not), and what gives access must come from this page's own `Origin`.
// A browser cannot put a header on a WebSocket, so the token rides as a subprotocol, `token.<token>`, beside `carrier`, the one that is answered.

const HOST = '127.0.0.1';
const MAX_BODY_BYTES = 1024;
/** How a WebSocket that cannot be joined closes: a page cannot read the status of a refused upgrade, so it is accepted and closed with one of these. */
export const closeCodes = { badToken: 4401, noService: 4503 } as const;

const types: Record<string, string> = { '.html': 'text/html; charset=utf-8', '.js': 'text/javascript; charset=utf-8', '.css': 'text/css; charset=utf-8', '.svg': 'image/svg+xml', '.png': 'image/png', '.woff2': 'font/woff2' };

/** The page's files by the path that asks for each: an allowlist read once, so no request ever builds a path. */
function readPage(folder: string): Map<string, { body: Buffer; type: string }> {
  const files = new Map<string, { body: Buffer; type: string }>();
  for (const entry of readdirSync(folder, { recursive: true, withFileTypes: true })) {
    const type = types[extname(entry.name)];
    if (!entry.isFile() || type === undefined) continue;
    const path = join(entry.parentPath, entry.name);
    files.set(path.slice(folder.length).split(sep).join('/'), { body: readFileSync(path), type });
  }
  const index = files.get('/index.html');
  if (index === undefined) throw new Error(`${folder} has no index.html`);
  return files.set('/', index);
}

async function readBody(request: IncomingMessage): Promise<string | null> {
  const chunks: Buffer[] = [];
  let size = 0;
  for await (const chunk of request as AsyncIterable<Buffer>) {
    size += chunk.length;
    if (size > MAX_BODY_BYTES) return null;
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

/** Starts Fleet, or says in words for the person why it cannot. */
export type StartFleet = () => Promise<{ problem?: string }>;

export async function startWebServer({ port, folder, access, sockets, starts, startFleet }: { port: number; folder: string; access: WebAccess; sockets: ServiceSockets; starts?: ServiceStarts; startFleet: StartFleet }) {
  const page = readPage(folder);
  const reach = serviceReach(sockets, starts);
  const upstreams = new Set<Socket>();
  const wss = new WebSocketServer({ noServer: true, maxPayload: MAX_MESSAGE_BYTES, perMessageDeflate: false, handleProtocols: (offered) => (offered.has('carrier') ? 'carrier' : false) });

  let startingFleet: ReturnType<StartFleet> | undefined; // a second click waits for the first
  let host = ''; // `127.0.0.1:<port>`, known once it listens
  const isHere = (request: IncomingMessage) => request.headers.host === host;
  const isOwnPage = (request: IncomingMessage) => isHere(request) && request.headers.origin === `http://${host}`;

  const answer = async (request: IncomingMessage, response: ServerResponse) => {
    const finish = (status: number, body: string | Buffer = '', type = 'application/json') => {
      response.writeHead(status, {
        'Content-Type': type,
        'Content-Length': Buffer.byteLength(body),
        'Cache-Control': 'no-store',
        'Content-Security-Policy': `default-src 'none'; script-src 'self'; style-src 'self'; img-src 'self' data:; font-src 'self'; connect-src 'self' ws://${host}; base-uri 'none'; form-action 'none'; frame-ancestors 'none'`,
        'Cross-Origin-Resource-Policy': 'same-origin',
        'Referrer-Policy': 'no-referrer',
        'X-Content-Type-Options': 'nosniff',
      });
      response.end(body);
    };
    if (!isHere(request)) return finish(403);
    const path = new URL(request.url ?? '/', `http://${host}`).pathname;
    if (request.method === 'GET') {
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
    if (request.method === 'POST' && path === '/fleet') {
      if (!isOwnPage(request)) return finish(403);
      if (!access.isToken(bearer)) return finish(401);
      startingFleet ??= startFleet().finally(() => (startingFleet = undefined));
      return finish(200, JSON.stringify(await startingFleet));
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
    const service = serviceOf(new URL(request.url ?? '/', `http://${host}`).pathname);
    if (service === null) return refuse('404 Not Found');
    const shown = (request.headers['sec-websocket-protocol'] ?? '').split(',').map((name) => name.trim()).find((name) => name.startsWith('token.'));
    if (shown === undefined || !access.isToken(shown.slice('token.'.length))) return wss.handleUpgrade(request, socket, head, (client) => client.close(closeCodes.badToken, 'token refused'));
    const upstream = await reach(service);
    if (upstream === null) return wss.handleUpgrade(request, socket, head, (client) => client.close(closeCodes.noService, 'service not running'));
    upstream.on('error', () => {}); // until the join takes over
    if (socket.destroyed) return void upstream.destroy();
    wss.handleUpgrade(request, socket, head, (client) => {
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
    },
  };
}
