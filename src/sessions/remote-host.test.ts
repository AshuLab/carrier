import { mkdirSync, mkdtempSync, rmSync } from 'node:fs';
import { createServer as createHttpServer } from 'node:http';
import { connect, createServer, type AddressInfo, type Server, type Socket } from 'node:net';
import { tmpdir } from 'node:os';
import { join } from 'node:path';
import { inspect } from 'node:util';
import { afterEach, beforeEach, expect, test, vi } from 'vitest';
import type { RemoteDevice } from '../connection/access/tailscale.ts';
import { startGateway } from '../connection/remote/gateway.ts';
import { FakeClock } from '../orchestration/fake.ts';
import { protocolVersion } from '../protocol/messages.ts';
import { connectControl } from '../terminal/cli/control-client.ts';
import type { ChangeNotice } from './changes.ts';
import { FakeChatRunner, FakeGit, FakeRemoteHost } from './fake.ts';
import { startSessionsHost } from './host.ts';
import { hostConnector, HostUnreachable, RequestRefused, type HostConnection, type UnreachableReason } from './remote-host.ts';

const token = 'a'.repeat(64);
const serverId = '0b3c7a4e-5d6f-4a1b-8c9d-0e1f2a3b4c5d';

let root: string;
let cleanups: (() => unknown)[];
let logged: string[];
beforeEach(() => {
  root = mkdtempSync(join(tmpdir(), 'rh-')); // short: a socket path holds 103 bytes on macOS
  vi.stubEnv('CARRIER_HOME', root);
  cleanups = [];
  logged = [];
  for (const level of ['log', 'info', 'warn', 'error', 'debug'] as const) vi.spyOn(console, level).mockImplementation((...args) => void logged.push(inspect(args)));
});
afterEach(async () => {
  for (const cleanup of cleanups.reverse()) await cleanup();
  expect(logged.join('\n')).not.toContain(token);
  vi.restoreAllMocks();
  vi.unstubAllEnvs();
  rmSync(root, { recursive: true, force: true });
});

const sessionsSocket = () => join(root, 'sessions', 'state', 'sessions.sock');

async function sessionsService() {
  const host = await startSessionsHost({ installLogging: () => {}, clock: new FakeClock(), exit: vi.fn(), signals: false, runners: { claude: new FakeChatRunner() }, git: new FakeGit(), binaryFound: () => true });
  cleanups.push(host.stop);
}

async function gateway(access: Partial<Pick<Parameters<typeof startGateway>[0], 'device' | 'blocked'>> = {}) {
  const started = await startGateway({ address: { host: '127.0.0.1', port: 0 }, token: () => token, serverId, version: '9.9.9', sockets: { engine: join(root, 'engine.sock'), sessions: sessionsSocket() }, ...access });
  cleanups.push(started.close);
  return { ...started, address: `ws://127.0.0.1:${started.port}` };
}

/** A server on loopback that is ended with the test, and every connection it took with it. */
async function listening(server: Server, at: number | string = 0) {
  const sockets = new Set<Socket>();
  server.on('connection', (socket) => {
    sockets.add(socket);
    socket.on('error', () => {});
  });
  cleanups.push(() => {
    server.close();
    for (const socket of sockets) socket.destroy();
  });
  await new Promise<void>((resolve) => (typeof at === 'string' ? server.listen(at, resolve) : server.listen(at, '127.0.0.1', resolve)));
  return server.address() as AddressInfo;
}

/** A sessions socket that says `hello` and never answers. */
async function silentService(hello: object = { event: 'hello', protocol: protocolVersion }) {
  mkdirSync(join(root, 'sessions', 'state'), { recursive: true });
  await listening(
    createServer((socket) => socket.write(`${JSON.stringify(hello)}\n`)),
    sessionsSocket(),
  );
}

async function connected(address: string, options: Parameters<typeof hostConnector>[0] = {}, notice?: (notice: ChangeNotice) => void) {
  const connection = await hostConnector(options)({ address, token }, notice);
  cleanups.push(connection.close);
  return connection;
}

/** That connecting fails for `reason`, and that nothing of the error says the token. */
async function failsWith(reason: UnreachableReason, address: string, given: string | undefined = token) {
  const error = await hostConnector({ timeoutMs: 2000 })({ address, token: given }).then(
    (connection) => connection.close(),
    (e: unknown) => e,
  );
  expect(error).toBeInstanceOf(HostUnreachable);
  expect((error as HostUnreachable).reason).toBe(reason);
  expect(inspect(error, { depth: 5 })).not.toContain(given || token);
}

test('it reads the other server id and version and gives each reply to the request that waits for it', async () => {
  await sessionsService();
  const { address } = await gateway();
  const host = await connected(address);
  expect(host).toMatchObject({ serverId, version: '9.9.9' });
  const [list, agents, refused] = await Promise.all([host.request('list'), host.request('agents'), host.request('rename', { sessionId: crypto.randomUUID(), title: 'x' }).catch((error: unknown) => error)]);
  expect(list).toEqual({ sessions: [], newDrafts: [] });
  expect(agents).toBeInstanceOf(Array);
  expect(refused).toBeInstanceOf(RequestRefused);
  expect((refused as RequestRefused).code).toEqual(expect.any(String));
});

test('an own device needs no token', async () => {
  await sessionsService();
  const own: RemoteDevice = { id: 'n1', name: 'studio', dnsName: null, address: '100.64.0.9', os: 'macOS', own: true };
  const { address } = await gateway({ device: async () => own });
  const host = await hostConnector()({ address });
  cleanups.push(host.close);
  expect(await host.request('list')).toMatchObject({ sessions: [] });
});

test('it receives the change notices it subscribes to', async () => {
  await sessionsService();
  const { address } = await gateway();
  let heard!: (notice: ChangeNotice) => void;
  const notice = new Promise<ChangeNotice>((resolve) => (heard = resolve));
  const host = await connected(address, {}, heard);
  await host.request('subscribe', { projects: true });
  const local = await connectControl(sessionsSocket());
  cleanups.push(local.close);
  mkdirSync(join(root, 'work'));
  await local.request('addProject', { folder: join(root, 'work') });
  expect(await notice).toMatchObject({ event: 'changed', topic: 'projects' });
});

test('a refused token, a blocked device, no answer from Tailscale and no sessions service are told apart', async () => {
  const none = await gateway();
  await failsWith('down', none.address);
  await failsWith('token', none.address, 'b'.repeat(64));
  await failsWith('token', none.address, '');
  const device: RemoteDevice = { id: 'n1', name: 'studio', dnsName: null, address: '100.64.0.9', os: 'macOS', own: true };
  await failsWith('blocked', (await gateway({ device: async () => device, blocked: () => true })).address);
  await failsWith('unanswered', (await gateway({ device: async () => ({ ...device, own: false, unanswered: true }) })).address, 'b'.repeat(64));
});

test('a server whose sessions service never answers the upgrade, or never says hello, does not hold the caller', async () => {
  const stuck = createHttpServer((_request, response) => response.end(JSON.stringify({ protocol: protocolVersion, serverId, version: '1.0.0' }))).on('upgrade', () => {});
  const { port } = await listening(stuck);
  await expect(hostConnector({ timeoutMs: 200 })({ address: `ws://127.0.0.1:${port}` })).rejects.toMatchObject({ reason: 'down' });
  await silentService({ event: 'changed' });
  await failsWith('incompatible', (await gateway()).address);
});

test('a request with no reply in its time is rejected', async () => {
  await silentService();
  const host = await connected((await gateway()).address, { requestTimeoutMs: 100 });
  await expect(host.request('list')).rejects.toMatchObject({ reason: 'unreachable' });
});

test('nothing another host says throws in the listener: a null, a notice of another shape, words that are no text', async () => {
  const notice = { event: 'changed', topic: 'sessions', rev: 1 };
  const said = [null, 7, { event: 'changed' }, { event: 'changed', topic: 'session', sessionId: {} }, notice, { id: 1, ok: false, error: { toString: 1, valueOf: 1 } }];
  mkdirSync(join(root, 'sessions', 'state'), { recursive: true });
  await listening(
    createServer((socket) => {
      socket.write(`${JSON.stringify({ event: 'hello', protocol: protocolVersion })}\n`);
      // the gateway's line about the device comes first, alone or with the request
      socket.on('data', (chunk) => {
        if (chunk.includes('"cmd"')) socket.write(said.map((line) => `${JSON.stringify(line)}\n`).join(''));
      });
    }),
    sessionsSocket(),
  );
  const notices: ChangeNotice[] = [];
  const host = await connected((await gateway()).address, { requestTimeoutMs: 2000 }, (heard) => notices.push(heard));
  await expect(host.request('list')).rejects.toMatchObject({ message: 'refused with no reason' });
  expect(notices).toEqual([notice]);
});

test('another protocol version is incompatible, whether the server or its sessions service says it', async () => {
  const other = await listening(createHttpServer((_request, response) => response.end(JSON.stringify({ protocol: protocolVersion + 1, serverId, version: '1.0.0' }))));
  await failsWith('incompatible', `ws://127.0.0.1:${other.port}`);
  await silentService({ event: 'hello', protocol: protocolVersion + 1 });
  await failsWith('incompatible', (await gateway()).address);
});

test('an address with nothing there, one that is no Carrier and one that would send the token in the clear are unreachable', async () => {
  const closed = createServer();
  await new Promise<void>((resolve) => closed.listen(0, '127.0.0.1', resolve));
  const { port } = closed.address() as AddressInfo;
  await new Promise((resolve) => closed.close(resolve));
  await failsWith('unreachable', `ws://127.0.0.1:${port}`);
  const web = await listening(createHttpServer((_request, response) => response.end('<html>')));
  await failsWith('unreachable', `ws://127.0.0.1:${web.port}`);
  await failsWith('unreachable', 'ws://example.com:47770');
  await failsWith('unreachable', 'not an address');
});

test('a request that is pending when the connection drops is rejected, and so is one made after', async () => {
  await silentService();
  const server = await gateway();
  const host = await connected(server.address);
  const pending = expect(host.request('list')).rejects.toMatchObject({ reason: 'unreachable' });
  server.close();
  await pending;
  await host.closed;
  await expect(host.request('list')).rejects.toBeInstanceOf(HostUnreachable);
});

test('a quiet connection stays open while the other side answers, and one that died without saying so is noticed', async () => {
  await silentService();
  const { port } = await gateway();
  // what a sleep or a change of network does: nothing is closed and nothing arrives any more
  let cut = false;
  const proxy = await listening(
    createServer((client) => {
      const upstream = connect(port, '127.0.0.1');
      upstream.on('error', () => {});
      client.on('data', (chunk) => void (cut || upstream.write(chunk)));
      upstream.on('data', (chunk) => void (cut || client.write(chunk)));
      client.once('close', () => upstream.destroy());
      upstream.once('close', () => client.destroy());
    }),
  );
  const host: HostConnection = await connected(`ws://127.0.0.1:${proxy.port}`, { heartbeatMs: 100 });
  let ended = false;
  void host.closed.then(() => (ended = true));
  await new Promise((resolve) => setTimeout(resolve, 500));
  expect(ended).toBe(false);
  cut = true;
  await expect(host.request('list')).rejects.toBeInstanceOf(HostUnreachable);
  expect(ended).toBe(true);
});

test('the fake answers, refuses, sends a notice and drops', async () => {
  const fake = new FakeRemoteHost();
  fake.answers.list = () => ({ sessions: [] });
  fake.answers.open = () => new Promise(() => {});
  const notices: ChangeNotice[] = [];
  const host = await fake.connect({ address: 'ws://127.0.0.1:1', token }, (notice) => notices.push(notice));
  expect(await host.request('list')).toEqual({ sessions: [] });
  await expect(host.request('nope')).rejects.toBeInstanceOf(RequestRefused);
  fake.notice({ event: 'changed', topic: 'sessions', rev: 1 });
  expect(notices).toHaveLength(1);
  const pending = expect(host.request('open')).rejects.toBeInstanceOf(HostUnreachable);
  fake.drop();
  await pending;
  await host.closed;
  expect(fake.connections).toBe(0);
  fake.unreachable = 'token';
  await expect(fake.connect({ address: 'ws://127.0.0.1:1' })).rejects.toMatchObject({ reason: 'token' });
});
