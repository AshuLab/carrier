import { WebSocket } from 'ws';
import { z } from 'zod';
import { protocolVersion } from '../../protocol/messages.ts';
import { isAllowedHost } from '../access/address.ts';

/** Why another host's sessions service cannot be had, or stopped being had. `unreachable` also covers an answer that is not a Carrier's, and a connection that dropped. */
export type UnreachableReason = 'unreachable' | 'token' | 'blocked' | 'unanswered' | 'down' | 'incompatible';

/** It carries the reason and nothing of what failed underneath, which could hold the token. */
export class HostUnreachable extends Error {
  readonly reason: UnreachableReason;

  constructor(reason: UnreachableReason) {
    super(`host unreachable: ${reason}`);
    this.reason = reason;
  }
}

/** Another host's address as the app writes it (`ws://host:port` or `wss://host`), and its token when it takes one. */
export type HostTarget = { address: string; token?: string };

export type RemoteSocket = {
  serverId: string;
  version: string;
  send(text: string): void;
  /** Resolves when the connection ends, whoever ended it. */
  closed: Promise<void>;
  close(): void;
};

const infoSchema = z.object({ protocol: z.number(), serverId: z.guid(), version: z.string().max(100) });

/** The app's rule (`serverURL` in `CarrierCore`): plain `ws://` only where the token never travels in the clear. */
function baseOf(address: string): URL {
  const url = new URL(address);
  const host = url.hostname.replace(/^\[|\]$/g, '');
  const encrypted = host === 'localhost' || host.endsWith('.ts.net') || host.startsWith('fd7a:115c:a1e0:') || isAllowedHost(host);
  if ((url.protocol !== 'wss:' && (url.protocol !== 'ws:' || encrypted === false)) || url.username !== '' || url.password !== '') throw new HostUnreachable('unreachable');
  return url;
}

async function readInfo(base: URL, headers: Record<string, string>, timeoutMs: number) {
  const url = new URL('/info', base);
  url.protocol = base.protocol === 'wss:' ? 'https:' : 'http:';
  const response = await fetch(url, { headers, redirect: 'error', signal: AbortSignal.timeout(timeoutMs) });
  if (response.status !== 200) {
    await response.body?.cancel();
    const refusal = response.headers.get('x-carrier-refusal');
    if (response.status === 401) throw new HostUnreachable('token');
    if (response.status === 403 && refusal === 'blocked') throw new HostUnreachable('blocked');
    if (response.status === 503 && refusal === 'unanswered') throw new HostUnreachable('unanswered');
    throw new HostUnreachable('unreachable');
  }
  const info = infoSchema.parse(await response.json());
  if (info.protocol !== protocolVersion) throw new HostUnreachable('incompatible');
  return info;
}

/**
 * The other end of `remote/gateway.ts`: reads `GET /info`, then opens the WebSocket to the sessions service and gives each frame to `message`.
 * A connection that says nothing, not even a pong, for a whole `heartbeatMs` after a ping is ended (ADR 0111).
 * Rejects with a `HostUnreachable`.
 */
export async function openRemoteSocket({ address, token, message, timeoutMs, heartbeatMs }: HostTarget & { message: (text: string) => void; timeoutMs: number; heartbeatMs: number }): Promise<RemoteSocket> {
  try {
    const base = baseOf(address);
    const headers: Record<string, string> = token ? { Authorization: `Bearer ${token}` } : {};
    const { serverId, version } = await readInfo(base, headers, timeoutMs);

    const socket = new WebSocket(new URL('/sessions', base), { headers });
    const closed = new Promise<void>((resolve) => socket.once('close', () => resolve()));
    socket.on('error', () => {}); // `close` follows, and the error could hold the token
    let alive = true;
    const hear = () => void (alive = true);
    socket.on('pong', hear);
    socket.on('ping', hear);
    socket.on('message', (data) => {
      hear();
      message(data.toString());
    });
    const late = setTimeout(() => socket.terminate(), timeoutMs); // not `ws`'s `handshakeTimeout`: Bun's has none
    const opened = await Promise.race([new Promise<true>((resolve) => socket.once('open', () => resolve(true))), closed.then(() => false)]);
    clearTimeout(late);
    if (opened === false) {
      // the status of a refused upgrade is not told by every runtime's `ws` (Bun's), so it is asked again: what still lets this in has no sessions service
      await readInfo(base, headers, timeoutMs);
      throw new HostUnreachable('down');
    }
    const beat = setInterval(() => {
      if (alive === false) return socket.terminate();
      alive = false;
      socket.ping();
    }, heartbeatMs);
    void closed.then(() => clearInterval(beat));
    return { serverId, version, closed, send: (text) => socket.send(text), close: () => socket.terminate() };
  } catch (error) {
    throw error instanceof HostUnreachable ? error : new HostUnreachable('unreachable');
  }
}
