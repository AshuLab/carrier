import { rmSync } from 'node:fs';
import { createServer, type Socket } from 'node:net';
import { createScopedLogger } from '@ashulab/universal-logger';
import type { Hello } from '../../protocol/messages.ts';
import { refused } from '../../protocol/messages.ts';

/** What a service sees of one client: it writes lines and learns when the client has left. It never sees the socket. */
export type LineConnection = {
  /** One message as one line; `written` runs when it is flushed, or when the write failed. */
  send(message: unknown, written?: () => void): void;
  /** The client is gone: a write would fail. */
  readonly destroyed: boolean;
  /** Aborted when the client leaves. */
  readonly gone: AbortSignal;
};

/** What a service does for one client: `line` for each line the client sends, `closed` when it leaves. */
export type LineHandler = { line(text: string): void; closed?(): void };

export type LocalListenerOptions = {
  /** The Unix socket's path; the caller has checked it fits (`socketPathFits`). */
  path: string;
  /** The service's name, for its log lines. */
  name: string;
  /** The longest line a client may send; a longer one is answered `request.tooLong` and the connection ends. */
  maxLineBytes: number;
  /** Sent first on every connection. */
  hello: Hello;
  /** Called for each new client: the service keeps what it needs for that client in the closure it returns. */
  connect(connection: LineConnection): LineHandler;
};

/**
 * Opens the Unix socket of a service, the local connection: newline-delimited JSON, a hello on connect, owner-only (mode 0600).
 * The caller must hold the service's lock: that is what makes any socket file already there a leftover of a crash, safe to replace.
 * It carries lines and knows no request: what a line asks, and in what order the replies leave, is the service's.
 * Rejects when the socket cannot open. `close()` is synchronous and removes the file.
 */
export async function openLocalListener({ path, name, maxLineBytes, hello, connect }: LocalListenerOptions): Promise<{ close: () => void }> {
  const log = createScopedLogger(name);
  const sockets = new Set<Socket>();

  const tooLong = (socket: Socket) => {
    socket.removeAllListeners('data'); // nothing more is read from this client
    socket.end(`${JSON.stringify(refused(null, 'request.tooLong', 'line too long'))}\n`);
  };

  const server = createServer((socket) => {
    sockets.add(socket);
    const gone = new AbortController();
    const connection: LineConnection = {
      send: (message, written) => void socket.write(`${JSON.stringify(message)}\n`, written),
      get destroyed() {
        return socket.destroyed;
      },
      gone: gone.signal,
    };
    const handler = connect(connection);
    socket.setEncoding('utf8');
    // a client that goes away mid-write is routine, not a failure
    socket.on('error', (error) => log.debug(`${name} connection error`, error));
    socket.on('close', () => {
      gone.abort();
      sockets.delete(socket);
      handler.closed?.();
    });
    connection.send(hello);
    let pending = '';
    socket.on('data', (chunk: string) => {
      pending += chunk;
      for (let end = pending.indexOf('\n'); end >= 0; end = pending.indexOf('\n')) {
        const line = pending.slice(0, end);
        pending = pending.slice(end + 1);
        if (Buffer.byteLength(line) > maxLineBytes) return tooLong(socket);
        handler.line(line);
      }
      if (Buffer.byteLength(pending) > maxLineBytes) tooLong(socket);
    });
  });
  server.on('error', (error) => log.error(`${name} socket error`, error));

  rmSync(path, { force: true });
  await new Promise<void>((resolve, reject) => {
    server.once('error', reject);
    // bind is synchronous: with this umask the file is born 0600, and the umask is back before anything else runs
    const umask = process.umask(0o177);
    try {
      server.listen(path, resolve);
    } finally {
      process.umask(umask);
    }
  });
  return {
    close: () => {
      server.close();
      for (const socket of sockets) socket.destroy();
      rmSync(path, { force: true });
    },
  };
}
