import { createHash, timingSafeEqual } from 'node:crypto';
import { existsSync } from 'node:fs';
import { connect, createServer, type Socket } from 'node:net';
import { createScopedLogger } from '@ashulab/universal-logger';
import { z } from 'zod';
import type { ListenAddress } from './address.ts';
import { readLine } from './lines.ts';

const log = createScopedLogger('gateway');

// The server's one door for a client on another machine: a TCP port that checks a token and then joins the client to the engine's or the chat host's own
// socket. What flows after that is those sockets' protocol, untouched: the engine and the chat host do not know the client is not local.
//
//   client -> {"cmd":"auth","token":"..."}
//   server -> {"event":"gateway","protocol":1,"serverId":"...","version":"...","services":{"engine":true,"chat":false}}
//   client -> {"cmd":"connect","service":"chat"}
//   server -> the service's own hello, and from here its protocol; or {"event":"unavailable","service":"chat"} and the connection closes
//
// One connection joins one service, as one Unix connection does today. A client that fails a step is closed with no reply, so a wrong token and a malformed line look alike.

const STEP_TIMEOUT_MS = 5_000;
const MAX_STEP_BYTES = 512;
const MAX_CONNECTIONS = 64;

export const serviceNames = ['engine', 'chat'] as const;
export type ServiceName = (typeof serviceNames)[number];
/** Each service's Unix socket. */
export type ServiceSockets = Record<ServiceName, string>;

const authLine = z.strictObject({ cmd: z.literal('auth'), token: z.string() });
const connectLine = z.strictObject({ cmd: z.literal('connect'), service: z.enum(serviceNames) });

const digest = (value: string) => createHash('sha256').update(value).digest();
const line = (message: unknown) => `${JSON.stringify(message)}\n`;

function parse<T>(schema: z.ZodType<T>, text: string): T | null {
  try {
    const result = schema.safeParse(JSON.parse(text));
    return result.success ? result.data : null;
  } catch {
    return null;
  }
}

/** Joins the client to the service's socket; null when nothing answers there (the service is not running). */
function reach(path: string): Promise<Socket | null> {
  return new Promise((resolve) => {
    const upstream = connect(path);
    upstream.once('connect', () => {
      upstream.removeAllListeners('error');
      resolve(upstream);
    });
    upstream.once('error', () => {
      upstream.destroy();
      resolve(null);
    });
  });
}

export async function startGateway({ address, token, serverId, version, sockets }: { address: ListenAddress; token: string; serverId: string; version: string; sockets: ServiceSockets }): Promise<{ port: number; close: () => void }> {
  const expected = digest(token);
  const open = new Set<Socket>();

  const serve = async (client: Socket) => {
    open.add(client);
    client.setNoDelay(true);
    client.on('error', (error) => log.debug('gateway connection error', error));
    client.once('close', () => open.delete(client));
    const refuse = (why: string) => {
      log.warn(`client refused (${why}): ${client.remoteAddress ?? '?'}`);
      client.destroy();
    };

    const first = await readLine(client, { maxBytes: MAX_STEP_BYTES, timeoutMs: STEP_TIMEOUT_MS });
    if (first === null) return refuse('no auth line');
    const auth = parse(authLine, first.line);
    if (auth === null) return refuse('not an auth line');
    if (timingSafeEqual(digest(auth.token), expected) === false) return refuse('wrong token');
    client.write(line({ event: 'gateway', protocol: 1, serverId, version, services: { engine: existsSync(sockets.engine), chat: existsSync(sockets.chat) } }));

    const second = await readLine(client, { maxBytes: MAX_STEP_BYTES, timeoutMs: STEP_TIMEOUT_MS, initial: first.rest });
    if (second === null) return refuse('no service chosen');
    const choice = parse(connectLine, second.line);
    if (choice === null) return refuse('not a connect line');

    const upstream = await reach(sockets[choice.service]);
    if (upstream === null || client.destroyed) {
      upstream?.destroy();
      client.end(line({ event: 'unavailable', service: choice.service }));
      return;
    }
    open.add(upstream);
    upstream.on('error', (error) => log.debug('gateway upstream error', error));
    upstream.once('close', () => {
      open.delete(upstream);
      client.destroy();
    });
    client.once('close', () => upstream.destroy());
    if (second.rest.length > 0) upstream.write(second.rest); // a request sent without waiting for the hello
    client.pipe(upstream);
    upstream.pipe(client);
  };

  const server = createServer((client) => void serve(client).catch((error) => (log.error('gateway connection failed', error), client.destroy())));
  server.maxConnections = MAX_CONNECTIONS;
  server.on('error', (error) => log.error('gateway error', error));
  await new Promise<void>((resolve, reject) => {
    server.once('error', reject);
    server.listen(address.port, address.host, resolve);
  });
  const bound = server.address();
  return {
    port: typeof bound === 'object' && bound !== null ? bound.port : address.port,
    close: () => {
      server.close();
      for (const socket of open) socket.destroy();
    },
  };
}
