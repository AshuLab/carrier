import { existsSync, mkdirSync, mkdtempSync, readFileSync, rmSync, statSync, writeFileSync } from 'node:fs';
import { createServer, type AddressInfo, type Server, type Socket } from 'node:net';
import { tmpdir } from 'node:os';
import { join } from 'node:path';
import { inspect } from 'node:util';
import { afterEach, beforeEach, expect, test, vi } from 'vitest';
import { serverIdPathOf, sessionsPlacesOf } from '../config/places.ts';
import { startGateway } from '../connection/remote/gateway.ts';
import { FakeClock } from '../orchestration/fake.ts';
import { protocolVersion } from '../protocol/messages.ts';
import { connectControl } from '../terminal/cli/control-client.ts';
import { createAllowedHosts } from './allowed-hosts.ts';
import { FakeChatRunner, FakeGit, FakeRemoteHost } from './fake.ts';
import { startSessionsHost } from './host.ts';

// A host is tried before it is kept: the whole sessions service against a real gateway on loopback.
const token = 'a'.repeat(64);
const otherId = '0b3c7a4e-5d6f-4a1b-8c9d-0e1f2a3b4c5d';
const ownId = '9d2e1f0a-7b6c-4d5e-9f80-112233445566';

let root: string;
let cleanups: (() => unknown)[];
let logged: string[];
beforeEach(() => {
  root = mkdtempSync(join(tmpdir(), 'ah-')); // short: a socket path holds 103 bytes on macOS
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

const kept = () => sessionsPlacesOf(root).allowedHosts;

async function listening(server: Server, path?: string) {
  const sockets = new Set<Socket>();
  server.on('connection', (socket) => {
    sockets.add(socket);
    socket.on('error', () => {});
  });
  cleanups.push(() => {
    server.close();
    for (const socket of sockets) socket.destroy();
  });
  await new Promise<void>((resolve) => (path === undefined ? server.listen(0, '127.0.0.1', resolve) : server.listen(path, resolve)));
  return server.address() as AddressInfo;
}

/** Another server: a gateway in front of a socket that says the hello of a sessions service, or in front of nothing. */
async function other({ serverId = otherId, protocol = protocolVersion, service = true, blocked = false } = {}) {
  const sessions = join(root, `s${cleanups.length}.sock`);
  if (service) await listening(createServer((socket) => socket.write(`${JSON.stringify({ event: 'hello', protocol })}\n`)), sessions);
  const gateway = await startGateway({
    address: { host: '127.0.0.1', port: 0 },
    token: () => token,
    serverId,
    version: '9.9.9',
    sockets: { engine: join(root, 'engine.sock'), sessions },
    ...(blocked && { device: async () => ({ id: 'n1', name: 'studio', dnsName: null, address: '100.64.0.9', os: 'macOS', own: true }), blocked: () => true }),
  });
  cleanups.push(gateway.close);
  return `ws://127.0.0.1:${gateway.port}`;
}

/** The sessions service of this server, with the port to other hosts it has in production. */
async function service() {
  writeFileSync(serverIdPathOf(root), `${ownId}\n`);
  const host = await startSessionsHost({ installLogging: () => {}, clock: new FakeClock(), exit: vi.fn(), signals: false, runners: { claude: new FakeChatRunner() }, git: new FakeGit(), binaryFound: () => true });
  cleanups.push(host.stop);
  const client = await connectControl(sessionsPlacesOf(root).socket);
  cleanups.push(client.close);
  return (cmd: string, fields: Record<string, unknown> = {}) => client.request(cmd, fields);
}

async function nothingThere() {
  const server = createServer();
  await new Promise<void>((resolve) => server.listen(0, '127.0.0.1', resolve));
  const { port } = server.address() as AddressInfo;
  await new Promise((resolve) => server.close(resolve));
  return `ws://127.0.0.1:${port}`;
}

test('a host that answers as the server that was named is kept, with its token, in a file of the user only', async () => {
  const request = await service();
  const address = await other();
  const listed = { hosts: [{ serverId: otherId, name: 'Mac mini', address, hasToken: true }] };
  expect(await request('allowHost', { name: 'Mac mini', address, serverId: otherId, token })).toEqual(listed);
  expect(await request('allowedHosts')).toEqual(listed);
  expect(statSync(kept()).mode & 0o777).toBe(0o600);
});

test('an address that does not answer, another server, itself, a refused token and the rest each keep nothing and answer their own code', async () => {
  const request = await service();
  const address = await other();
  const cases: [string, Record<string, unknown>][] = [
    ['host.unreachable', { address: await nothingThere() }],
    ['host.otherServer', { address, serverId: '1b3c7a4e-5d6f-4a1b-8c9d-0e1f2a3b4c5d' }],
    ['host.itself', { address, serverId: ownId }],
    ['host.itself', { address: await other({ serverId: ownId }) }],
    ['host.token', { address, token: 'b'.repeat(64) }],
    ['host.token', { address, token: undefined }],
    ['host.blocked', { address: await other({ blocked: true }) }],
    ['host.down', { address: await other({ service: false }) }],
    ['host.incompatible', { address: await other({ protocol: protocolVersion + 1 }) }],
  ];
  for (const [code, fields] of cases) {
    await expect(request('allowHost', { name: 'Mac mini', serverId: otherId, token, ...fields }), code).rejects.toMatchObject({ code });
  }
  expect(existsSync(kept())).toBe(false);
});

test('the rest of the service reads the hosts with their tokens and hears when they change', async () => {
  const remote = new FakeRemoteHost();
  const hosts = createAllowedHosts({ folder: root, connect: remote.connect });
  let changes = 0;
  const stop = hosts.onChange(() => changes++);
  const host = { serverId: remote.serverId, name: 'Mac mini', address: 'ws://127.0.0.1:1', token };
  await hosts.requests.allowHost(host);
  expect(hosts.read()).toEqual([host]);
  expect(remote.connections).toBe(0);
  hosts.requests.removeAllowedHost({ serverId: ownId }); // not there: nothing changes
  expect(changes).toBe(1);
  hosts.requests.removeAllowedHost(host);
  expect([changes, hosts.read()]).toEqual([2, []]);
  stop();
  await hosts.requests.allowHost(host);
  expect(changes).toBe(2);
});

test('a file that cannot be read is an error that quotes nothing of it, and is never written over nor taken as empty', async () => {
  const remote = new FakeRemoteHost();
  const hosts = createAllowedHosts({ folder: root, connect: remote.connect });
  const host = { serverId: remote.serverId, name: 'Mac mini', address: 'ws://127.0.0.1:1' };
  mkdirSync(sessionsPlacesOf(root).state, { recursive: true });
  for (const text of [`{"hosts":[{"token":"${token}"`, `{"hosts":[{"token":"${token}"}]}`, '[]']) {
    writeFileSync(kept(), text);
    for (const ask of [() => hosts.read(), () => hosts.requests.removeAllowedHost(host)]) expect(ask).toThrow(expect.objectContaining({ code: 'host.listUnreadable', params: { path: kept() } }));
    const refused = await hosts.requests.allowHost(host).catch((error: unknown) => error);
    expect(refused).toMatchObject({ code: 'host.listUnreadable' });
    expect(inspect(refused, { depth: 5 })).not.toContain(token);
    expect(readFileSync(kept(), 'utf8')).toBe(text);
  }
});

test('a host that is removed while it is being tried is not kept when it answers', async () => {
  let answer!: () => void;
  const answered = new Promise<void>((resolve) => (answer = resolve));
  const fake = new FakeRemoteHost();
  const { requests, read } = createAllowedHosts({ folder: root, connect: async (target) => (await answered, { ...(await fake.connect(target)), serverId: otherId }) });
  const allowing = requests.allowHost({ name: 'Studio', address: 'ws://127.0.0.1:1', serverId: otherId, token });
  requests.removeAllowedHost({ serverId: otherId });
  answer();
  expect(await allowing).toEqual({ hosts: [] });
  expect(read()).toEqual([]);
  await requests.allowHost({ name: 'Studio', address: 'ws://127.0.0.1:1', serverId: otherId, token });
  expect(read()).toHaveLength(1);
});
