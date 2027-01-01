import { mkdtempSync, rmSync } from 'node:fs';
import { createServer, type Server, type Socket } from 'node:net';
import { request } from 'node:http';
import { tmpdir } from 'node:os';
import { join } from 'node:path';
import { afterEach, beforeEach, expect, test } from 'vitest';
import { WebSocket } from 'ws';
import { isBlockedDevice } from '../access/devices.ts';
import type { RemoteDevice } from '../access/tailscale.ts';
import type { ServiceSockets } from '../join.ts';
import { startGateway } from './gateway.ts';

let dir: string;
let closers: (() => void)[];
let servers: Server[];
let clients: WebSocket[];
let serviceSockets: Socket[];
/** What the gateway told the services of who connects. */
let devices: unknown[];
beforeEach(() => {
  dir = mkdtempSync(join(tmpdir(), 'gw-')); // short: a socket path holds 103 bytes on macOS
  closers = [];
  servers = [];
  clients = [];
  serviceSockets = [];
  devices = [];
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
        if (text.startsWith('{"event":"device"')) {
          devices.push(JSON.parse(text));
          continue;
        }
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

type Options = Parameters<typeof startGateway>[0];
const phone: RemoteDevice = { id: 'nPhone', name: 'iphone-13-pro', dnsName: null, address: '100.64.0.9', os: 'iOS', own: true };

async function gateway(heartbeatMs?: number, start?: Options['start'], access: Partial<Pick<Options, 'token' | 'device' | 'blocked' | 'connected'>> = {}) {
  const g = await startGateway({ address: { host: '127.0.0.1', port: 0 }, token: () => token, serverId, version: '9.9.9', heartbeatMs, start, ...access, sockets: { engine: join(dir, 'engine.sock'), sessions: join(dir, 'sessions.sock'), ...Object.fromEntries(Object.entries(paths).filter(([, p]) => p !== '')) } });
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
  expect(JSON.parse(reply.body)).toEqual({ protocol: 3, serverId, version: '9.9.9', services: { engine: false, sessions: true } });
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
  const g = await gateway(undefined, undefined, { device: async (remote) => { asked.push(remote); return { ...phone, own }; } });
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

test('the token is enough for a client that is no device; a browser is refused before anything is asked, even from an own device', async () => {
  await fakeService('sessions');
  let asked = 0;
  const g = await gateway(undefined, undefined, { device: async () => { asked += 1; return asked === 1 ? undefined : phone; } });
  expect((await get(g.port, '/info', bearer())).status).toBe(200);
  expect(asked).toBe(1);
  expect((await get(g.port, '/info', { Origin: 'http://evil.example' })).status).toBe(403);
  expect(asked).toBe(1);
});

test('a service that is not in the list is a 404, and nothing reaches the services', async () => {
  const received = await fakeService('sessions');
  const g = await gateway();
  for (const path of ['/usage', '/../etc', '/sessions/extra', '/']) expect(await open(g.port, path).refused, path).toBe(404);
  expect((await get(g.port, '/other', bearer())).status).toBe(404);
  expect(received).toEqual([]);
});

test('the sessions service is told which device connects before anything of the client, the engine is not, and a device nobody can name has no name', async () => {
  await fakeService('sessions');
  await fakeService('engine');
  const own = await gateway(undefined, undefined, { device: async () => phone });
  for (const path of ['/engine', '/sessions']) {
    const connection = open(own.port, path);
    await connection.opened;
    await connection.next(); // the hello
    connection.client.send('{"id":1}');
    expect(await connection.next()).toEqual({ echo: '{"id":1}' }); // what the gateway wrote went before
  }
  expect(devices).toEqual([{ event: 'device', name: 'iphone-13-pro', os: 'iOS' }]);
  const unknown = open((await gateway()).port, '/sessions');
  await unknown.opened;
  await unknown.next();
  unknown.client.send('{"id":1}');
  await unknown.next();
  expect(devices.at(-1)).toEqual({ event: 'device', name: null, os: null });
  const unnamed = open((await gateway(undefined, undefined, { device: async () => ({ ...phone, name: phone.address, os: null }) })).port, '/sessions');
  await unnamed.opened;
  await unnamed.next();
  unnamed.client.send('{"id":1}');
  await unnamed.next();
  expect(devices.at(-1)).toEqual({ event: 'device', name: null, os: null }); // its address says nothing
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

test('a client that stops answering pings is ended', async () => {
  await fakeService('sessions');
  const g = await gateway(40);
  const silent = open(g.port, '/sessions', bearer(), { autoPong: false });
  await silent.next();
  expect(await silent.closedWith).toBe(1006);
});

test('a service that cannot be started is still a 503, and a service with no way to start is not started', async () => {
  const failing = await gateway(undefined, { sessions: async () => { throw new Error('no node'); } });
  expect(await open(failing.port, '/sessions').refused).toBe(503);
  expect(await open(failing.port, '/engine').refused).toBe(503);
});

test('a blocked device is a 403 on /info and on an upgrade, even with the token, and is not noted as connected', async () => {
  await fakeService('sessions');
  let noted = 0;
  const g = await gateway(undefined, undefined, { device: async () => phone, blocked: (device) => device.id === phone.id, connected: () => { noted += 1; return () => {}; } });
  expect(await get(g.port, '/info', bearer())).toEqual({ status: 403, body: '' });
  expect(await open(g.port, '/sessions', {}).refused).toBe(403);
  expect(await open(g.port, '/sessions').refused).toBe(403);
  expect(noted).toBe(0);
});

test('the 403 of a blocked device says so in a header, on /info and on an upgrade, as does the 503 of a check with no answer, and a browser\'s does not', async () => {
  await fakeService('sessions');
  const g = await gateway(undefined, undefined, { device: async () => phone, blocked: () => true });
  const says = (port: number, path: string, headers: Record<string, string>) => new Promise<unknown>((resolve, reject) => {
    const req = request({ host: '127.0.0.1', port, path, headers }, (res) => {
      res.resume();
      resolve(res.headers['x-carrier-refusal']);
    });
    req.on('error', reject);
    req.end();
  });
  const upgrade = { Connection: 'Upgrade', Upgrade: 'websocket', 'Sec-WebSocket-Version': '13', 'Sec-WebSocket-Key': 'dGhlIHNhbXBsZSBub25jZQ==' };
  expect(await says(g.port, '/info', bearer())).toBe('blocked');
  expect(await says(g.port, '/sessions', { ...bearer(), ...upgrade })).toBe('blocked');
  expect(await says(g.port, '/info', { Origin: 'https://evil.example' })).toBeUndefined();
  expect(await says(g.port, '/sessions', { ...upgrade, Origin: 'https://evil.example' })).toBeUndefined();
  const unanswered = await gateway(undefined, undefined, { device: async () => ({ ...phone, own: false, unanswered: true }) });
  expect(await says(unanswered.port, '/info', {})).toBe('unanswered');
  expect(await says(unanswered.port, '/sessions', upgrade)).toBe('unanswered');
});

test('a device blocked while it is connected is ended with its side of the service, and noted as gone once', async () => {
  const received = await fakeService('sessions');
  let isBlocked = false;
  let gone = 0;
  const g = await gateway(undefined, undefined, { device: async () => phone, blocked: () => isBlocked, connected: () => () => void (gone += 1) });
  const c = open(g.port, '/sessions', {});
  await c.next();
  g.recheck();
  c.client.send('still in');
  expect(await c.next()).toEqual({ echo: 'still in' });
  isBlocked = true;
  g.recheck();
  expect(gone).toBe(1);
  c.client.send('too late');
  expect(await c.closedWith).toBe(1008);
  expect(received).toEqual(['still in']);
  expect(gone).toBe(1);
});

test('a new token ends who came in with the old one, and leaves the own devices in', async () => {
  await fakeService('sessions');
  let current = token;
  let device: RemoteDevice | undefined;
  const g = await gateway(undefined, undefined, { token: () => current, device: async () => device });
  const tunnel = open(g.port, '/sessions');
  await tunnel.next();
  device = { ...phone, id: 'nGuest', own: false };
  const guest = open(g.port, '/sessions');
  await guest.next();
  device = phone;
  const own = open(g.port, '/sessions'); // it kept a token it does not need
  await own.next();
  current = 'c'.repeat(64);
  g.recheck();
  expect(await tunnel.closedWith).toBe(1008);
  expect(await guest.closedWith).toBe(1008);
  own.client.send('here');
  expect(await own.next()).toEqual({ echo: 'here' });
  device = undefined;
  expect(await open(g.port, '/sessions').refused).toBe(401);
  expect((await get(g.port, '/info', bearer(current))).status).toBe(200);
});

test('a device blocked while its service was starting does not get in', async () => {
  let isBlocked = false;
  const g = await gateway(undefined, { sessions: async () => { await fakeService('sessions'); isBlocked = true; } }, { device: async () => phone, blocked: () => isBlocked });
  expect(await open(g.port, '/sessions', {}).refused).toBe(403);
});

test('a device Tailscale did not answer about is a 503 without the token and gets in with it', async () => {
  await fakeService('sessions');
  const g = await gateway(undefined, undefined, { device: async () => ({ ...phone, own: false, unanswered: true }) });
  expect(await get(g.port, '/info')).toEqual({ status: 503, body: '' });
  expect(await open(g.port, '/sessions', {}).refused).toBe(503);
  expect(await open(g.port, '/sessions', bearer('b'.repeat(64))).refused).toBe(503);
  expect((await get(g.port, '/info', bearer())).status).toBe(200);
  const c = open(g.port, '/sessions');
  await c.next();
  g.recheck();
  c.client.send('still in');
  expect(await c.next()).toEqual({ echo: 'still in' });
});

test('a blocked device stays a 403 while Tailscale does not answer, when it is known only by its address', async () => {
  const list = [{ id: 'nPhone', name: phone.name, address: phone.address, blockedAt: 0 }];
  const g = await gateway(undefined, undefined, { device: async () => ({ ...phone, id: phone.address, own: false, unanswered: true }), blocked: (device) => isBlockedDevice(list, device) });
  expect((await get(g.port, '/info', bearer())).status).toBe(403);
  expect(await open(g.port, '/sessions', {}).refused).toBe(403);
});

test('a client that sends messages is alive, pong or not', async () => {
  await fakeService('sessions');
  const g = await gateway(200);
  const busy = open(g.port, '/sessions', bearer(), { autoPong: false });
  await busy.opened;
  const sending = setInterval(() => busy.client.send('here'), 20);
  await new Promise((resolve) => setTimeout(resolve, 700));
  clearInterval(sending);
  expect(busy.client.readyState).toBe(WebSocket.OPEN);
});

test('the server does not offer the audio core: its path is unknown', async () => {
  const g = await gateway();
  expect(await open(g.port, '/audio').refused).toBe(404);
});
