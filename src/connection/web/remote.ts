import { createScopedLogger } from '@ashulab/universal-logger';
import { WebSocket } from 'ws';
import { BUFFER_HIGH, BUFFER_LOW, HEARTBEAT_MS, type ServiceName } from '../join.ts';

const log = createScopedLogger('web-remote');

// The page's way to another machine: `carrier web` opens the connection to that `carrier server`, with a token the page never has, and joins it to the page's.

/** Where a host is and what lets this machine in. */
export type RemoteHost = { url: string; token?: string };
/** Why a remote host could not be joined. */
export type RemoteRefusal = 'needsToken' | 'blocked' | 'unreachable' | 'noService';

const HANDSHAKE_MS = 15_000;
/** A service of the host sends more in one message than it takes: a page of a transcript, a file. */
const MAX_REPLY_BYTES = 64 * 1024 * 1024;

export function openRemote({ url, token }: RemoteHost, service: ServiceName): Promise<WebSocket | RemoteRefusal> {
  return new Promise((resolve) => {
    const upstream = new WebSocket(`${url}/${service}`, { handshakeTimeout: HANDSHAKE_MS, maxPayload: MAX_REPLY_BYTES, perMessageDeflate: false, headers: token === undefined ? {} : { Authorization: `Bearer ${token}` } });
    upstream.once('open', () => {
      upstream.pause(); // its hello waits for the join; before the opening a pause does nothing
      resolve(upstream);
    });
    upstream.on('error', (error) => {
      log.debug('remote host error', error);
      resolve('unreachable');
    });
    upstream.once('unexpected-response', (_request, response) => {
      const said = response.headers['x-carrier-refusal'];
      const { statusCode } = response;
      resolve(statusCode === 401 ? 'needsToken' : statusCode === 403 && said === 'blocked' ? 'blocked' : statusCode === 503 && said === undefined ? 'noService' : 'unreachable');
      upstream.terminate();
    });
  });
}

/** Two WebSockets, each ending the other. The host checks its client; this checks the host, which can go to sleep and say nothing. */
export function joinRemote(client: WebSocket, upstream: WebSocket, { heartbeatMs = HEARTBEAT_MS, ended }: { heartbeatMs?: number; ended: () => void }): void {
  let alive = true;
  const beat = setInterval(() => {
    if (alive === false) return upstream.terminate();
    alive = false;
    upstream.ping();
  }, heartbeatMs);
  upstream.on('pong', () => void (alive = true));
  client.once('close', () => upstream.terminate());
  client.on('error', (error) => log.debug('client error', error));
  upstream.once('close', () => {
    clearInterval(beat);
    ended();
    client.close(1001, 'host gone');
  });
  upstream.on('message', (data) => {
    alive = true;
    client.send(data.toString(), () => {
      if (client.bufferedAmount < BUFFER_LOW) upstream.resume();
    });
    if (client.bufferedAmount > BUFFER_HIGH) upstream.pause();
  });
  client.on('message', (data, isBinary) => {
    if (isBinary) return client.close(1003, 'text frames only');
    upstream.send(data.toString());
  });
  upstream.resume();
}
