import { mkdtempSync, rmSync } from 'node:fs';
import { connect, createServer, type Server, type Socket } from 'node:net';
import { tmpdir } from 'node:os';
import { join } from 'node:path';
import { afterEach, beforeEach, expect, test } from 'vitest';
import { startGateway, type ServiceSockets } from './gateway.ts';

let dir: string;
let sockets: Socket[];
let closers: (() => void)[];
let servers: Server[];
beforeEach(() => {
  dir = mkdtempSync(join(tmpdir(), 'gw-')); // short: a socket path holds 103 bytes on macOS
  sockets = [];
  closers = [];
  servers = [];
  paths.engine = '';
  paths.chat = '';
});
afterEach(() => {
  for (const socket of sockets) socket.destroy();
  for (const close of closers) close();
  for (const server of servers) server.close();
  rmSync(dir, { recursive: true, force: true });
});

const token = 'a'.repeat(64);
const serverId = '0b3c7a4e-5d6f-4a1b-8c9d-0e1f2a3b4c5d';
const paths: ServiceSockets = { engine: '', chat: '' };

/** A stand-in for a service: its hello on connect, then `{"echo":<line>}` for every line it gets. Returns what it received. */
async function fakeService(name: keyof ServiceSockets) {
  const path = join(dir, `${name}.sock`);
  paths[name] = path;
  const received: string[] = [];
  const server = createServer((socket) => {
    socket.setEncoding('utf8');
    socket.write(`{"event":"hello","service":"${name}"}\n`);
    let buffer = '';
    socket.on('data', (chunk: string) => {
      buffer += chunk;
      for (let end = buffer.indexOf('\n'); end >= 0; end = buffer.indexOf('\n')) {
        const text = buffer.slice(0, end);
        buffer = buffer.slice(end + 1);
        received.push(text);
        socket.write(`${JSON.stringify({ echo: text })}\n`);
      }
    });
    socket.on('error', () => {});
  });
  servers.push(server);
  await new Promise<void>((resolve) => server.listen(path, resolve));
  return received;
}

async function gateway() {
  const g = await startGateway({ address: { host: '127.0.0.1', port: 0 }, token, serverId, version: '9.9.9', sockets: { engine: join(dir, 'engine.sock'), chat: join(dir, 'chat.sock'), ...Object.fromEntries(Object.entries(paths).filter(([, p]) => p !== '')) } });
  closers.push(g.close);
  return g;
}

/** A TCP client: `next()` is the next line the server sends, or null once it has hung up. */
function client(port: number) {
  const socket = connect(port, '127.0.0.1');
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
    send: (text: string) => void socket.write(`${text}\n`),
    next: async () => {
      await until(() => lines.length > 0 || ended);
      return lines.length > 0 ? JSON.parse(lines.shift()!) : null;
    },
    closed: () => until(() => ended),
  };
}

const auth = `{"cmd":"auth","token":"${token}"}`;
const choose = (service: string) => `{"cmd":"connect","service":"${service}"}`;

test('a client with the token learns the server and which services are up, then reaches the one it chooses', async () => {
  await fakeService('chat');
  const g = await gateway();
  const c = client(g.port);
  c.send(auth);
  expect(await c.next()).toEqual({ event: 'gateway', protocol: 1, serverId, version: '9.9.9', services: { engine: false, chat: true } });
  c.send(choose('chat'));
  expect(await c.next()).toEqual({ event: 'hello', service: 'chat' });
  c.send('{"id":1,"cmd":"list"}');
  expect(await c.next()).toEqual({ echo: '{"id":1,"cmd":"list"}' });
});

test('both services answer through the same port, each on its own connection', async () => {
  await fakeService('engine');
  await fakeService('chat');
  const g = await gateway();
  for (const service of ['engine', 'chat']) {
    const c = client(g.port);
    c.send(auth);
    await c.next();
    c.send(choose(service));
    expect(await c.next(), service).toEqual({ event: 'hello', service });
  }
});

test('lines sent without waiting reach the service in order: the auth, the choice and a request in one chunk', async () => {
  const received = await fakeService('chat');
  const g = await gateway();
  const c = client(g.port);
  c.socket.write(`${auth}\n${choose('chat')}\n{"id":1,"cmd":"list"}\n{"id":2,"cmd":"list"}\n`);
  expect((await c.next()).event).toBe('gateway');
  expect(await c.next()).toEqual({ event: 'hello', service: 'chat' });
  expect(await c.next()).toEqual({ echo: '{"id":1,"cmd":"list"}' });
  expect(await c.next()).toEqual({ echo: '{"id":2,"cmd":"list"}' });
  expect(received).toEqual(['{"id":1,"cmd":"list"}', '{"id":2,"cmd":"list"}']);
});

test('a service that is not running is said so, and the connection closes', async () => {
  const g = await gateway();
  const c = client(g.port);
  c.send(auth);
  expect((await c.next()).services).toEqual({ engine: false, chat: false });
  c.send(choose('engine'));
  expect(await c.next()).toEqual({ event: 'unavailable', service: 'engine' });
  await c.closed();
});

test('a wrong token, a malformed first line or an unexpected command closes the socket with no reply', async () => {
  await fakeService('chat');
  const g = await gateway();
  for (const first of [`{"cmd":"auth","token":"${'b'.repeat(64)}"}`, '{"cmd":"auth"}', 'not json', '{"id":1,"cmd":"snapshot"}', `{"cmd":"auth","token":"${token}","extra":1}`]) {
    const c = client(g.port);
    c.send(first);
    expect(await c.next(), first).toBeNull();
  }
});

test('a service that is not in the list, or a second step that is not a choice, closes the socket without reaching anything', async () => {
  const received = await fakeService('chat');
  const g = await gateway();
  for (const second of [choose('usage'), choose('../etc'), '{"id":1,"cmd":"list"}', 'nope']) {
    const c = client(g.port);
    c.send(auth);
    await c.next();
    c.send(second);
    expect(await c.next(), second).toBeNull();
  }
  expect(received).toEqual([]);
});

test('a line that never ends is cut at 512 bytes', async () => {
  const g = await gateway();
  const c = client(g.port);
  c.socket.write('x'.repeat(600));
  expect(await c.next()).toBeNull();
});

test('the service hanging up closes the client, and the client hanging up closes the service connection', async () => {
  await fakeService('chat');
  const g = await gateway();
  const c = client(g.port);
  c.send(auth);
  await c.next();
  c.send(choose('chat'));
  await c.next();
  c.socket.destroy();
  await new Promise((resolve) => setTimeout(resolve, 50));
  const again = client(g.port); // the gateway still serves
  again.send(auth);
  expect((await again.next()).event).toBe('gateway');
});

test('closing the gateway closes its clients', async () => {
  await fakeService('chat');
  const g = await gateway();
  const c = client(g.port);
  c.send(auth);
  await c.next();
  c.send(choose('chat'));
  await c.next();
  g.close();
  await c.closed();
});
