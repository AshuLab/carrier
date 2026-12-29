import { readFileSync, statSync, writeFileSync } from 'node:fs';
import { expect, test } from 'vitest';
import { disallow, usersOf } from '../src/core/app/host-users.ts';
import { hostForNewSession, hostsStore, LOCAL, shownHosts } from '../src/core/app/hosts.ts';
import { moveNewSession } from '../src/core/new-session/move.ts';
import { agentsOf } from '../src/core/onboarding/agents.ts';
import { checksStore, toolRows } from '../src/core/machine/checks.ts';
import { keptState, sharedAddress, sharingStore, tunnel } from '../src/core/machine/sharing.ts';
import { serverIdPathOf, webHostsPathOf } from '../../src/config/places.ts';
import { serverId } from '../../src/connection/access/identity.ts';
import { startGateway } from '../../src/connection/remote/gateway.ts';
import { carrier, ends, eventually, root } from './carrier.fixture.ts';

test('another machine: added once it answers with its token, connected like this one, and known as the same server', async () => {
  const { ask, openAt, sessionsSocket } = await carrier();
  let token = 'a'.repeat(64);
  const id = serverId(serverIdPathOf(root)); // the other machine is this same service, reached through `carrier server`
  const gateway = await startGateway({ address: { host: '127.0.0.1', port: 0 }, token: () => token, serverId: id, version: '1', sockets: { engine: `${root}/none`, sessions: sessionsSocket } });
  ends.push(gateway.close);
  const address = `127.0.0.1:${gateway.port}`;

  const hosts = hostsStore({ ask, openLocal: openAt(''), openHost: (hostId) => openAt(`/hosts/${hostId}`), memory: { getItem: () => null, setItem: () => {}, removeItem: () => {} } });
  await hosts.start();
  ends.push(hosts.stop);
  const refusal = async (fields: Parameters<typeof hosts.add>[0]) => {
    expect(await hosts.add(fields)).toBeUndefined();
    return (hosts.changes.state().problems.add as { code?: string }).code;
  };
  expect(await refusal({ address: 'example.com' })).toBe('host.addressInsecure');
  expect(await refusal({ address })).toBe('host.needsToken');
  expect(await refusal({ address, token: 'wrong' })).toBe('host.wrongToken');
  const added = await hosts.add({ address, name: 'Studio', token });
  expect(added).toMatchObject({ name: 'Studio', url: `ws://${address}`, hasToken: true });
  expect(JSON.stringify(added)).not.toContain(token);
  expect(statSync(webHostsPathOf(root)).mode & 0o777).toBe(0o600);
  expect(await refusal({ address, token })).toBe('host.taken');

  const studio = () => hosts.find(added!.id)!;
  await eventually(() => expect(studio()?.sessions.state().loaded).toBe(true));
  await eventually(() => expect(studio().sameAs).toBe(LOCAL));
  const file = () => JSON.parse(readFileSync(webHostsPathOf(root), 'utf8'));
  const { serverId: _, ...older } = file().hosts[0]; // one kept before its id was
  writeFileSync(webHostsPathOf(root), JSON.stringify({ hosts: [older] }));
  await hosts.refresh();
  studio().connection.again();
  await eventually(() => expect(studio().record?.serverId).toBe(id));
  expect(file().hosts[0]).toMatchObject({ serverId: id, token });
  expect(shownHosts(hosts.state().hosts).map((host) => host.id)).toEqual([LOCAL]);

  token = 'b'.repeat(64);
  gateway.recheck();
  await eventually(() => expect(studio().connection.state().status).toBe('needsToken'));
  await hosts.edit(added!.id, { token });
  await eventually(() => expect(studio().connection.state().status).toBe('connected'));

  await hosts.remove(added!.id);
  await eventually(() => expect(hosts.state().hosts.map((host) => host.id)).toEqual([LOCAL]));
});

test('a host is allowed with the token the page never has, on this machine and on another, and taken back when it is removed', async () => {
  const { ask, openAt, sessionsSocket } = await carrier();
  const token = 'a'.repeat(64);
  const serverIds = ['0b3c7a4e-5d6f-4a1b-8c9d-0e1f2a3b4c5d', '1c4d8b5f-6e70-4b2c-9dae-1f2a3b4c5d6e'];
  const addresses = await Promise.all(serverIds.map(async (id) => {
    const gateway = await startGateway({ address: { host: '127.0.0.1', port: 0 }, token: () => token, serverId: id, version: '1', sockets: { engine: `${root}/none`, sessions: sessionsSocket } });
    ends.push(gateway.close);
    return `127.0.0.1:${gateway.port}`;
  }));
  const hosts = hostsStore({ ask, openLocal: openAt(''), openHost: (hostId) => openAt(`/hosts/${hostId}`), memory: { getItem: () => null, setItem: () => {}, removeItem: () => {} } });
  await hosts.start();
  ends.push(hosts.stop);
  const [linux, studio] = [(await hosts.add({ address: addresses[0]!, name: 'Linux box', token }))!, (await hosts.add({ address: addresses[1]!, name: 'Studio', token }))!];
  expect(linux.serverId).toBe(serverIds[0]);
  const local = hosts.find(LOCAL)!;
  await eventually(() => expect(local.connection.state().status).toBe('connected'));

  await hosts.allow(LOCAL, linux.id, serverIds[0]!);
  await hosts.allow(linux.id, studio.id, serverIds[1]!); // both are this same service, reached another way
  const listed = await local.connection.ask('allowedHosts', {});
  expect(listed.hosts).toEqual([{ serverId: serverIds[0], name: 'Linux box', address: linux.url, hasToken: true }, { serverId: serverIds[1], name: 'Studio', address: studio.url, hasToken: true }]);
  await expect(hosts.allow(LOCAL, linux.id, serverIds[1]!)).rejects.toMatchObject({ code: 'host.otherServer' });
  await expect(hosts.allow(LOCAL, serverIds[0]!, serverIds[0]!)).rejects.toMatchObject({ code: 'host.unknown' });

  const users = await usersOf([local], serverIds[0]!);
  expect(users).toEqual({ allowed: [local], unasked: [] });
  await disallow(local, serverIds[0]!);
  expect((await usersOf([local], serverIds[0]!)).allowed).toEqual([]);
});

test('a new session starts on the host that is wanted when it answers, and what is written goes with it to another', async () => {
  const { ask, openAt } = await carrier();
  const memory = { getItem: () => null, setItem: () => {}, removeItem: () => {} };
  const hosts = hostsStore({ ask, openLocal: openAt(''), openHost: () => openAt(''), memory });
  await hosts.start();
  ends.push(hosts.stop);
  const [local] = hosts.state().hosts;
  await eventually(() => expect(local!.connection.state().status).toBe('connected'));
  const other = { ...local!, id: 'other' };
  const asleep = { ...other, id: 'asleep', connection: { ...local!.connection, state: () => ({ status: 'unreachable' as const, answers: [] }) } };
  expect(hostForNewSession([local!, other, asleep], 'other')).toBe('other');
  expect(hostForNewSession([local!, other, asleep], 'asleep')).toBe(LOCAL);
  expect(hostForNewSession([asleep], LOCAL)).toBeUndefined();

  const second = hostsStore({ ask, openLocal: openAt(''), openHost: () => openAt(''), memory });
  await second.start();
  ends.push(second.stop);
  const to = second.state().hosts[0]!;
  await eventually(() => expect(to.connection.state().status).toBe('connected'));
  local!.newSession.setText('hello');
  local!.newSession.files.attach([{ name: 'a.txt', size: 2, read: async () => new TextEncoder().encode('hi') }]);
  await local!.newSession.files.settle();
  await moveNewSession(local!.newSession, to.newSession);
  await to.newSession.files.settle();
  expect([local!.newSession.state().text, to.newSession.state().text, to.newSession.state().files.map(({ name, copy }) => [name, copy !== undefined])]).toEqual(['', 'hello', [['a.txt', true]]]);
});

test('sharing and the checks, as the page asks for them', async () => {
  const { ask, host } = await carrier();
  const sharing = sharingStore(ask);
  sharing.start();
  ends.push(sharing.stop);
  await eventually(() => expect(sharing.state().value?.running).toBe(false));
  expect(sharedAddress(sharing.state().value!)).toBeUndefined();
  await sharing.turnOn();
  await eventually(() => expect(sharing.state().value?.running).toBe(true));
  expect(sharedAddress(sharing.state().value!)).toBe('here.tail1.ts.net:47770');
  const way = tunnel(sharing.state().value!)!;
  expect(way.test('secret')).toBe('curl -i --oauth2-bearer secret http://127.0.0.1:47771/info');
  expect(way).toMatchObject({ command: 'ssh -N -L 47771:100.64.0.1:47770 me@here.local', address: '127.0.0.1:47771' });
  await sharing.keep(true);
  await eventually(() => expect(keptState(sharing.state().value!)).toBe('on'));
  await sharing.keep(false);
  await eventually(() => expect(keptState(sharing.state().value!)).toBe('off'));
  expect(sharing.state().value?.running).toBe(true);
  expect(await sharing.tokenToCopy()).toBe('secret');
  expect(sharing.token.state().shown).toBeUndefined();
  await sharing.token.show();
  expect(sharing.token.state().shown?.token).toBe('secret');
  sharing.stop();
  expect(sharing.token.state().shown).toBeUndefined();

  const checks = checksStore(ask, host);
  expect(toolRows(checks.state()).map(({ state }) => state)).toEqual(['checking', 'checking']);
  await checks.look();
  const rows = toolRows(checks.state());
  expect(rows.map(({ tool, state }) => [tool, state])).toEqual([['git', 'ready'], ['gh', 'missing']]);
  expect(rows.at(-1)!.command).toBeUndefined(); // there is no one command for every Linux
  expect(agentsOf(checks.state().providers).ready.slice(0, 3).map(({ harness }) => harness)).toEqual(['claude', 'codex', 'agy']);
});
