import { mkdtempSync, rmSync, statSync, writeFileSync } from 'node:fs';
import { connect, type Socket } from 'node:net';
import { tmpdir } from 'node:os';
import { join } from 'node:path';
import { afterEach, beforeEach, expect, test } from 'vitest';
import type { Hello } from '../../protocol/messages.ts';
import { openLocalListener, type LineConnection } from './listener.ts';

let dir: string;
let path: string;
let sockets: Socket[];
let closers: (() => void)[];
beforeEach(() => {
  dir = mkdtempSync(join(tmpdir(), 'll-')); // short: a socket path holds 103 bytes on macOS
  path = join(dir, 'x.sock');
  sockets = [];
  closers = [];
});
afterEach(() => {
  for (const socket of sockets) socket.destroy();
  for (const close of closers) close();
  rmSync(dir, { recursive: true, force: true });
});

const hello: Hello = { event: 'hello', protocol: 1, pid: 1, startedAt: 2, version: '3.0.0', capabilities: ['a'] };

/** A service that answers each line with `{"echo":<line>}` and records who connected and left. */
async function open(maxLineBytes = 64) {
  const seen = { lines: [] as string[], connections: [] as LineConnection[], closed: 0 };
  const listener = await openLocalListener({
    path,
    name: 'test',
    maxLineBytes,
    hello,
    connect: (connection) => {
      seen.connections.push(connection);
      return {
        line: (text) => {
          seen.lines.push(text);
          connection.send({ echo: text });
        },
        closed: () => void seen.closed++,
      };
    },
  });
  closers.push(listener.close);
  return { listener, seen };
}

/** The lines the server sends, as they come; `ended()` resolves when it hangs up. */
function client() {
  const socket = connect(path);
  sockets.push(socket);
  socket.setEncoding('utf8');
  const lines: string[] = [];
  let buffer = '';
  let ended = false;
  const waiting: (() => void)[] = [];
  const wake = () => waiting.splice(0).forEach((resolve) => resolve());
  socket.on('data', (chunk: string) => {
    buffer += chunk;
    for (let end = buffer.indexOf('\n'); end >= 0; end = buffer.indexOf('\n')) {
      lines.push(buffer.slice(0, end));
      buffer = buffer.slice(end + 1);
    }
    wake();
  });
  socket.on('error', () => {});
  socket.on('close', () => {
    ended = true;
    wake();
  });
  const until = async (done: () => boolean) => {
    while (done() === false) await new Promise<void>((resolve) => waiting.push(resolve));
  };
  return {
    socket,
    next: async () => {
      await until(() => lines.length > 0 || ended);
      return lines.length > 0 ? JSON.parse(lines.shift()!) : null;
    },
    ended: () => until(() => ended),
  };
}

test('the hello comes first, then a reply for each line, also for lines that arrive in one chunk', async () => {
  const { seen } = await open();
  const c = client();
  expect(await c.next()).toEqual(hello);
  c.socket.write('one\ntwo\nthr');
  c.socket.write('ee\n');
  expect(await c.next()).toEqual({ echo: 'one' });
  expect(await c.next()).toEqual({ echo: 'two' });
  expect(await c.next()).toEqual({ echo: 'three' });
  expect(seen.lines).toEqual(['one', 'two', 'three']);
});

test('the socket is owner-only', async () => {
  await open();
  expect(statSync(path).mode & 0o777).toBe(0o600);
});

test('a line over the limit, or one that never ends, is answered request.tooLong and the connection ends', async () => {
  const { seen } = await open(16);
  const long = client();
  await long.next();
  long.socket.write(`${'x'.repeat(17)}\n`);
  expect(await long.next()).toMatchObject({ ok: false, code: 'request.tooLong' });
  await long.ended();
  const endless = client();
  await endless.next();
  endless.socket.write('y'.repeat(40));
  expect(await endless.next()).toMatchObject({ ok: false, code: 'request.tooLong' });
  await endless.ended();
  expect(seen.lines).toEqual([]);
});

test('a line at the limit is served', async () => {
  const { seen } = await open(16);
  const c = client();
  await c.next();
  c.socket.write(`${'z'.repeat(16)}\n`);
  expect(await c.next()).toEqual({ echo: 'z'.repeat(16) });
  expect(seen.lines).toHaveLength(1);
});

test('the service learns when a client leaves: its signal aborts and its handler is told, once', async () => {
  const { seen } = await open();
  const c = client();
  await c.next();
  expect(seen.connections[0]!.gone.aborted).toBe(false);
  expect(seen.connections[0]!.destroyed).toBe(false);
  c.socket.destroy();
  while (seen.closed === 0) await new Promise((resolve) => setTimeout(resolve, 5));
  expect(seen.connections[0]!.gone.aborted).toBe(true);
  expect(seen.closed).toBe(1);
});

test('close() ends the clients and removes the socket file, and a leftover file does not stop a new listener', async () => {
  writeFileSync(path, 'a leftover of a crash');
  const { listener } = await open();
  const c = client();
  await c.next();
  listener.close();
  await c.ended();
  expect(() => statSync(path)).toThrow();
});

test('opening rejects when the path cannot be bound', async () => {
  path = join(dir, 'missing', 'x.sock');
  await expect(open()).rejects.toThrow();
});
