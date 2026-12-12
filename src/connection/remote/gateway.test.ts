import { mkdtempSync, rmSync } from 'node:fs';
import { createServer, type Server, type Socket } from 'node:net';
import { request } from 'node:http';
import { tmpdir } from 'node:os';
import { join } from 'node:path';
import { afterEach, beforeEach, expect, test } from 'vitest';
import { WebSocket } from 'ws';
import { startGateway, type ServiceSockets } from './gateway.ts';

let dir: string;
let closers: (() => void)[];
let servers: Server[];
let clients: WebSocket[];
let serviceSockets: Socket[];
beforeEach(() => {
  dir = mkdtempSync(join(tmpdir(), 'gw-')); // short: a socket path holds 103 bytes on macOS
  closers = [];
  servers = [];
  clients = [];
  serviceSockets = [];
  paths.engine = '';
  paths.sessions = '';
});
afterEach(() => {
  for (const client of clients) client.terminate();
  for (const close of closers) close();
  for (const socket of serviceSockets) socket.destroy();
  for (const server of servers) server.close();
  rmSync(dir, { recursive: true, force: true });
});

const token = 'a'.repeat(64);
const serverId = '0b3c7a4e-5d6f-4a1b-8c9d-0e1f2a3b4c5d';
const paths: ServiceSockets = { engine: '', sessions: '' };

/** A stand-in for a service: its hello on connect, then `{"echo":<line>}` for every line it gets. Returns what it received. */
async function fakeService(name: keyof ServiceSockets) {
  const path = join(dir, `${name}.sock`);
  paths[name] = path;
  const received: string[] = [];
  const server = createServer((socket) => {
    serviceSockets.push(socket);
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

async function gateway(heartbeatMs?: number, start?: Parameters<typeof startGateway>[0]['start'], identity?: Parameters<typeof startGateway>[0]['identity']) {
  const g = await startGateway({ address: { host: '127.0.0.1', port: 0 }, token, serverId, version: '9.9.9', heartbeatMs, start, identity, sockets: { engine: join(dir, 'engine.sock'), sessions: join(dir, 'sessions.sock'), ...Object.fromEntries(Object.entries(paths).filter(([, p]) => p !== '')) } });
  closers.push(g.close);
  return g;
}

const bearer = (value = token) => ({ Authorization: `Bearer ${value}` });

/** The status of a plain request, and its body. */
function get(port: number, path: string, headers: Record<string, string> = {}): Promise<{ status: number; body: string }> {
  return new Promise((resolve, reject) => {
    const req = request({ host: '127.0.0.1', port, path, headers }, (res) => {
      let body = '';
      res.setEncoding('utf8');
      res.on('data', (chunk: string) => (body += chunk));
      res.on('end', () => resolve({ status: res.statusCode ?? 0, body }));
    });
    req.on('error', reject);
    req.end();
  });
}

/** Opens a WebSocket: the client and its messages so far, or the HTTP status the upgrade was refused with. */
function open(port: number, path: string, headers: Record<string, string> = bearer(), options: ConstructorParameters<typeof WebSocket>[2] = {}) {
  const client = new WebSocket(`ws://127.0.0.1:${port}${path}`, { headers, ...options });
  clients.push(client);
  const messages: unknown[] = [];
  const waiting: (() => void)[] = [];
  client.on('message', (data) => {
    messages.push(JSON.parse(data.toString()));
    waiting.splice(0).forEach((wake) => wake());
  });
  const closedWith = new Promise<number>((resolve) => client.on('close', (code) => resolve(code)));
  const refused = new Promise<number>((resolve) => {
    client.on('unexpected-response', (_req, res) => resolve(res.statusCode ?? 0));
    client.on('error', () => {});
  });
  return {
    client,
    refused,
    closedWith,
    opened: new Promise<void>((resolve) => client.once('open', () => resolve())),
    next: async () => {
      while (messages.length === 0) await new Promise<void>((resolve) => waiting.push(resolve));
      return messages.shift();
    },
  };
}

test('GET /info says which server it is and which services have a socket, to a client with the token', async () => {
  await fakeService('sessions');
  const g = await gateway();
  const reply = await get(g.port, '/info', bearer());
  expect(reply.status).toBe(200);
  expect(JSON.parse(reply.body)).toEqual({ protocol: 1, serverId, version: '9.9.9', services: { engine: false, sessions: true } });
});

test('a client reaches the service it asks for, the service speaks first and each line is one message', async () => {
  const received = await fakeService('sessions');
  const g = await gateway();
  const c = open(g.port, '/sessions');
  await c.opened;
  expect(await c.next()).toEqual({ event: 'hello', service: 'sessions' });
  c.client.send('{"id":1,"cmd":"list"}');
  c.client.send('{"id":2,"cmd":"list"}');
  expect(await c.next()).toEqual({ echo: '{"id":1,"cmd":"list"}' });
  expect(await c.next()).toEqual({ echo: '{"id":2,"cmd":"list"}' });
  expect(received).toEqual(['{"id":1,"cmd":"list"}', '{"id":2,"cmd":"list"}']);
});

test('a line the service says on its own, with no request before it, is a frame like the hello, and two in one write are two frames', async () => {
  await fakeService('sessions');
  const g = await gateway();
  const c = open(g.port, '/sessions');
  await c.opened;
  await c.next(); // the hello
  for (const socket of serviceSockets) socket.write('{"event":"changed","topic":"sessions","rev":1}\n{"event":"changed","topic":"session","sessionId":"s","cursor":4}\n');
  expect(await c.next()).toEqual({ event: 'changed', topic: 'sessions', rev: 1 });
  expect(await c.next()).toEqual({ event: 'changed', topic: 'session', sessionId: 's', cursor: 4 });
});

test('both services answer through the same port, each on its own connection', async () => {
  await fakeService('engine');
  await fakeService('sessions');
  const g = await gateway();
  for (const service of ['engine', 'sessions']) {
    const c = open(g.port, `/${service}`);
    expect(await c.next(), service).toEqual({ event: 'hello', service });
  }
});

test('a wrong, missing or malformed token is a 401 with no body, on /info and on an upgrade, whatever the path', async () => {
  await fakeService('sessions');
  const g = await gateway();
  for (const headers of [{}, bearer('b'.repeat(64)), { Authorization: token }, { Authorization: `Basic ${token}` }, { Authorization: 'Bearer ' }]) {
    expect(await get(g.port, '/info', headers), JSON.stringify(headers)).toEqual({ status: 401, body: '' });
    expect(await open(g.port, '/sessions', headers).refused, JSON.stringify(headers)).toBe(401);
    expect(await open(g.port, '/nothing', headers).refused, JSON.stringify(headers)).toBe(401); // an unknown path tells nothing to one without the token
  }
});

test('a device the identity check lets in needs no token, on /info and on an upgrade; one it does not is a 401', async () => {
  await fakeService('sessions');
  const asked: Array<string | undefined> = [];
  let own = true;
  const g = await gateway(undefined, undefined, async (remote) => { asked.push(remote); return own; });
  expect((await get(g.port, '/info', {})).status).toBe(200);
  const c = open(g.port, '/sessions', {});
  await c.opened;
  expect(await c.next()).toEqual({ event: 'hello', service: 'sessions' });
  expect(asked.length).toBe(2);
  expect(asked[0]).toMatch(/127\.0\.0\.1$/);
  own = false;
  expect(await get(g.port, '/info', {})).toEqual({ status: 401, body: '' });
  expect(await open(g.port, '/sessions', {}).refused).toBe(401);
  expect(await open(g.port, '/sessions', bearer('b'.repeat(64))).refused).toBe(401);
});

test('the token is enough and the identity is not asked; a browser is refused even when the identity would let it in', async () => {
  await fakeService('sessions');
  let asked = 0;
  const g = await gateway(undefined, undefined, async () => { asked += 1; return true; });
  expect((await get(g.port, '/info', bearer())).status).toBe(200);
  expect(asked).toBe(0);
  expect((await get(g.port, '/info', { Origin: 'http://evil.example' })).status).toBe(403);
  expect(asked).toBe(0);
});

test('a service that is not in the list is a 404, and nothing reaches the services', async () => {
  const received = await fakeService('sessions');
  const g = await gateway();
  for (const path of ['/usage', '/../etc', '/sessions/extra', '/']) expect(await open(g.port, path).refused, path).toBe(404);
  expect((await get(g.port, '/other', bearer())).status).toBe(404);
  expect(received).toEqual([]);
});

test('a service that is not running is a 503', async () => {
  const g = await gateway();
  expect(await open(g.port, '/engine').refused).toBe(503);
});

test('a browser (a request with an Origin) is refused with a 403, token or not', async () => {
  await fakeService('sessions');
  const g = await gateway();
  expect(await open(g.port, '/sessions', { ...bearer(), Origin: 'https://evil.example' }).refused).toBe(403);
  expect(await open(g.port, '/sessions', { Origin: 'https://evil.example' }).refused).toBe(403);
  expect((await get(g.port, '/info', { ...bearer(), Origin: 'https://evil.example' })).status).toBe(403);
});

test('a frame that is not one text message ends the connection: binary is 1003, two lines in one frame is 1008', async () => {
  const received = await fakeService('sessions');
  const g = await gateway();
  const binary = open(g.port, '/sessions');
  await binary.opened;
  binary.client.send(Buffer.from([1, 2, 3]));
  expect(await binary.closedWith).toBe(1003);
  const twoLines = open(g.port, '/sessions');
  await twoLines.opened;
  twoLines.client.send('{"id":1}\n{"id":2}');
  expect(await twoLines.closedWith).toBe(1008);
  expect(received).toEqual([]);
});

test('a frame over the cap ends the connection (1009)', async () => {
  await fakeService('sessions');
  const g = await gateway();
  const c = open(g.port, '/sessions');
  await c.opened;
  c.client.send('x'.repeat(1024 * 1024 + 1)); // one byte over the 1 MiB a line may weigh on the sessions socket
  expect(await c.closedWith).toBe(1009);
});

test('a frame of the most a request can carry, 64,000 characters of 3 bytes each as a message, crosses whole', async () => {
  const received = await fakeService('sessions');
  const g = await gateway();
  const c = open(g.port, '/sessions');
  await c.opened;
  await c.next();
  const line = JSON.stringify({ id: 1, cmd: 'send', text: '字'.repeat(64_000) });
  expect(Buffer.byteLength(line)).toBeGreaterThan(64 * 1024);
  c.client.send(line);
  expect(await c.next()).toEqual({ echo: line });
  expect(received).toEqual([line]);
});

test('the service hanging up closes the client, and the client hanging up closes the service connection', async () => {
  await fakeService('sessions');
  const g = await gateway();
  const first = open(g.port, '/sessions');
  await first.next();
  for (const socket of serviceSockets) socket.destroy();
  expect(await first.closedWith).toBe(1001);
  const second = open(g.port, '/sessions');
  await second.next();
  second.client.close();
  await second.closedWith;
  const third = open(g.port, '/sessions'); // the gateway still serves
  expect(await third.next()).toEqual({ event: 'hello', service: 'sessions' });
});

test('a client that stops answering pings is ended', async () => {
  await fakeService('sessions');
  const g = await gateway(40);
  const silent = open(g.port, '/sessions', bearer(), { autoPong: false });
  await silent.next();
  expect(await silent.closedWith).toBe(1006);
});

test('closing the gateway closes its clients', async () => {
  await fakeService('sessions');
  const g = await gateway();
  const c = open(g.port, '/sessions');
  await c.next();
  g.close();
  await c.closedWith;
});

test('a service that is not running is started when a client asks, once for clients that ask together, and then reached', async () => {
  let starts = 0;
  const g = await gateway(undefined, {
    sessions: async () => {
      starts++;
      await new Promise((resolve) => setTimeout(resolve, 50));
      await fakeService('sessions');
    },
  });
  const [a, b] = [open(g.port, '/sessions'), open(g.port, '/sessions')];
  expect(await a.next()).toEqual({ event: 'hello', service: 'sessions' });
  expect(await b.next()).toEqual({ event: 'hello', service: 'sessions' });
  expect(starts).toBe(1);
});

test('a service that cannot be started is still a 503, and a service with no way to start is not started', async () => {
  const failing = await gateway(undefined, { sessions: async () => { throw new Error('no node'); } });
  expect(await open(failing.port, '/sessions').refused).toBe(503);
  expect(await open(failing.port, '/engine').refused).toBe(503);
});
