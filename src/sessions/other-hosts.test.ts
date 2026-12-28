import { mkdirSync, mkdtempSync, realpathSync, rmSync, writeFileSync } from 'node:fs';
import { tmpdir } from 'node:os';
import { join } from 'node:path';
import { afterEach, expect, test, vi } from 'vitest';
import { projectsPathOf, providersPathOf, sessionsPlacesOf } from '../config/places.ts';
import { startGateway } from '../connection/remote/gateway.ts';
import { FakeClock } from '../orchestration/fake.ts';
import { FakeChatRunner, FakeGit } from './fake.ts';
import { startSessionsHost } from './host.ts';
import { accountList } from './mcp/accounts.ts';
import { hostList } from './mcp/host.ts';
import { projectList } from './mcp/projects.ts';
import { createOtherHosts } from './other-hosts.ts';
import { hostConnector } from './remote-host.ts';

// What the fakes of `mcp.test.ts` claim another host answers, checked against a real one: a sessions service behind a real gateway on loopback.
const token = 'a'.repeat(64);
const serverId = '0b3c7a4e-5d6f-4a1b-8c9d-0e1f2a3b4c5d';
let cleanups: (() => unknown)[] = [];
afterEach(async () => {
  for (const cleanup of cleanups.reverse()) await cleanup();
  cleanups = [];
  vi.unstubAllEnvs();
});

test('the tools read the accounts, models and projects of a real sessions service', async () => {
  const root = realpathSync(mkdtempSync(join(tmpdir(), 'oh-'))); // short: a socket path holds 103 bytes on macOS
  cleanups.push(() => rmSync(root, { recursive: true, force: true }));
  vi.stubEnv('CARRIER_HOME', root);
  mkdirSync(join(root, 'app'));
  writeFileSync(projectsPathOf(root), JSON.stringify({ projects: [{ path: join(root, 'app'), origin: 'added', tags: ['work'] }] }));
  writeFileSync(providersPathOf(root), JSON.stringify({ providers: { claude: { harness: 'claude' } } }));
  const claude = new FakeChatRunner();
  const service = await startSessionsHost({ installLogging: () => {}, clock: new FakeClock(), exit: vi.fn(), signals: false, runners: { claude }, git: new FakeGit(), binaryFound: () => true });
  cleanups.push(service.stop);
  const gateway = await startGateway({ address: { host: '127.0.0.1', port: 0 }, token: () => token, serverId, version: '9.9.9', sockets: { engine: join(root, 'engine.sock'), sessions: sessionsPlacesOf(root).socket } });
  cleanups.push(gateway.close);

  const hosts = createOtherHosts({ clock: new FakeClock(), name: 'box', connect: hostConnector(), allowed: () => [{ serverId, name: 'Mini', address: `ws://127.0.0.1:${gateway.port}`, token }] });
  const ctx = { sessionId: 's1', invocationId: 'i1', sessions: { host: 'box', hosts, agents: () => [] } as any };

  expect((await hostList.handler({}, ctx) as any).hosts[1]).toEqual({ name: 'Mini', id: serverId, answers: true, versionFits: true, accounts: [{ name: 'claude', harness: 'claude', found: true }] });
  expect(await accountList.handler({ host: 'Mini', models: true }, ctx)).toEqual({ accounts: [{ name: 'claude', harness: 'claude', found: true, models: expect.any(Array), efforts: expect.any(Array) }] });
  expect(await projectList.handler({ host: 'Mini' }, ctx)).toEqual({ projects: [{ name: 'app', folder: join(root, 'app'), tags: ['work'], repository: false, folderPresent: true }] });
});
