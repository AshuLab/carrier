import { chmodSync, mkdirSync, mkdtempSync, readFileSync, realpathSync, rmSync, symlinkSync, writeFileSync } from 'node:fs';
import { tmpdir } from 'node:os';
import { join } from 'node:path';
import { afterEach, beforeEach, expect, test, vi } from 'vitest';
import { machineAnswers, type MachinePorts } from './answer.ts';
import { hostName, hostUrl } from './host-address.ts';
import { githubPictures } from './github-picture.ts';
import { hostsFile } from './hosts.ts';
import { lookAtPrograms } from './programs.ts';
import { MachineRefused } from './refused.ts';
import { sshWays } from './sharing.ts';
import { openFile } from './open-file.ts';
import { showFile } from './show-file.ts';

let dir: string;
beforeEach(() => void (dir = mkdtempSync(join(tmpdir(), 'machine-'))));
afterEach(() => rmSync(dir, { recursive: true, force: true }));

const codeOf = (run: () => unknown) => {
  try {
    run();
  } catch (error) {
    return (error as MachineRefused).code;
  }
  return undefined;
};

test('an address is made whole, and a token never travels in the clear outside Tailscale', () => {
  expect(['mac.tail1.ts.net', ' 100.101.102.103:9 ', 'wss://home.example', 'wss://home.example:8443/', 'ws://[::1]', 'localhost:80'].map(hostUrl)).toEqual([
    'ws://mac.tail1.ts.net:47770', 'ws://100.101.102.103:9', 'wss://home.example', 'wss://home.example:8443', 'ws://[::1]:47770', 'ws://localhost',
  ]);
  for (const address of ['home.example', '192.168.1.4', '100.128.0.1', 'ws://ts.net.evil.example', 'evilts.net']) expect(codeOf(() => hostUrl(address)), address).toBe('host.addressInsecure');
  for (const address of ['', 'http://127.0.0.1', '127.0.0.1/path', 'user:pass@127.0.0.1', '127.0.0.1?x=1', 'a b']) expect(codeOf(() => hostUrl(address)), address).toBe('host.addressInvalid');
  expect([hostName('ws://mac.tail1.ts.net:47770'), hostName('wss://home.example')]).toEqual(['mac', 'home.example']);
});

test('a token stays with the address it was given for, and a file that cannot be read is never written over', async () => {
  const path = join(dir, 'web', 'hosts.json');
  const hosts = hostsFile(path, async () => ({ serverId: 'x', version: '1' }));
  const { id } = await hosts.add({ address: '100.64.0.1', token: ' secret ' });
  expect(hosts.edit({ hostId: id, name: 'Studio' })).toMatchObject({ name: 'Studio', hasToken: true });
  expect(hosts.reach(id)).toEqual({ name: 'Studio', url: 'ws://100.64.0.1:47770', token: 'secret' });
  expect(hosts.list()[0]).toMatchObject({ serverId: 'x' });
  expect(hosts.edit({ hostId: id, address: '100.64.0.2' })).toMatchObject({ hasToken: false, serverId: undefined });
  const serverId = '1c4d8b5f-6e70-4b2c-9dae-1f2a3b4c5d6e';
  expect(hosts.edit({ hostId: id, serverId })).toMatchObject({ name: 'Studio', serverId });
  expect(codeOf(() => hosts.remove({ hostId: '0b3c7a4e-5d6f-4a1b-8c9d-0e1f2a3b4c5d' }))).toBe('host.unknown');
  writeFileSync(path, '{"hosts": secret');
  await expect(hosts.add({ address: '100.64.0.3' })).rejects.toMatchObject({ code: 'host.fileInvalid' });
  expect(readFileSync(path, 'utf8')).toBe('{"hosts": secret');
});

test('two clicks are one start, a refusal keeps its code, and nothing else is a request', async () => {
  let end!: () => void;
  const startFleet = vi.fn(() => new Promise<void>((_, reject) => (end = () => reject(new MachineRefused('no config', 'x', { path: 'p' })))));
  const answer = machineAnswers({ startFleet, sharing: {}, hosts: {}, dictations: {}, cleanup: {} } as unknown as MachinePorts);
  const clicks = [answer('{"cmd":"startFleet"}'), answer('{"cmd":"startFleet"}')];
  end();
  expect(await Promise.all(clicks)).toEqual(Array(2).fill({ ok: false, error: 'no config', code: 'x', params: { path: 'p' } }));
  expect(startFleet).toHaveBeenCalledTimes(1);
  for (const body of ['', '{}', '{"cmd":"constructor"}', '{"cmd":"startFleet","folder":"/"}', '{"cmd":"removeHost","hostId":"../x"}']) expect(await answer(body), body).toMatchObject({ ok: false, code: 'request.invalid' });
});

test('git behind the shim of macOS and gh with no connection are told from missing and signed out', async () => {
  const look = (system: NodeJS.Platform, codes: Record<string, [number | undefined, string]>) => lookAtPrograms({ system, self: { carrier: { path: '/opt/carrier', version: '1' }, path: '/usr/bin' }, resolve: (name) => `/usr/bin/${name}`, run: async (command) => ({ code: codes[command]![0], output: codes[command]![1] }) });
  const git: [number, string] = [0, 'git version 2.50.1 (Apple Git-155)'];
  expect(await look('darwin', { '/usr/bin/xcode-select': [2, ''], '/usr/bin/git': git, '/usr/bin/gh': [1, 'not logged in'] })).toMatchObject({ git: { found: false }, gh: { found: true, signedIn: false } });
  const linux = await look('linux', { '/usr/bin/git': git, '/usr/bin/gh': [1, 'error connecting to api.github.com'] });
  expect(linux.git).toEqual({ found: true, path: '/usr/bin/git', version: '2.50.1' });
  expect(linux.gh).toEqual({ found: true, path: '/usr/bin/gh' });
  expect([linux.carrier.path, linux.path]).toEqual(['/opt/carrier', '/usr/bin']);
});

test('the names for SSH: this machine on the network, its address there and in Tailscale', () => {
  const entry = (address: string, internal = false) => ({ address, internal, family: 'IPv4' as const, netmask: '', mac: '', cidr: null });
  const interfaces = { lo: [entry('127.0.0.1', true)], tail: [entry('100.64.0.1')], en0: [entry('192.168.1.4')] };
  expect(sshWays({ installed: true, state: 'Running', ips: [], dnsName: 'm.t.ts.net' }, { name: 'studio', interfaces, user: 'me' })).toEqual({ user: 'me', hosts: ['studio.local', '192.168.1.4', 'm.t.ts.net'] });
});

test('a file is shown where it is and never opened, and only by its whole path', async () => {
  const file = join(dir, 'tool.sh');
  writeFileSync(file, '');
  const ran: string[][] = [];
  const machine = (system: NodeJS.Platform, code = 0) => ({ system, run: async (command: string, args: string[]) => (ran.push([command, ...args]), { code, output: '' }) });
  await showFile(machine('darwin'), file);
  await showFile(machine('linux'), file);
  await showFile(machine('linux'), dir);
  expect(ran).toEqual([['/usr/bin/open', '-R', file], ['xdg-open', dir], ['xdg-open', dir]]);
  await expect(showFile(machine('darwin'), join(dir, 'gone'))).rejects.toMatchObject({ code: 'file.missing' });
  await expect(showFile(machine('linux', 3), file)).rejects.toMatchObject({ code: 'file.notShown' });
  const show = vi.fn(async () => {});
  const answer = machineAnswers({ showFile: show, sharing: {}, hosts: {}, dictations: {}, cleanup: {} } as unknown as MachinePorts);
  for (const path of ['-a Calculator', 'https://example.com', './x', '/a\0b']) expect(await answer(JSON.stringify({ cmd: 'showFile', path })), path).toMatchObject({ ok: false, code: 'request.invalid' });
  expect(show).not.toHaveBeenCalled();
  expect(await answer(JSON.stringify({ cmd: 'showFile', path: file }))).toMatchObject({ ok: true });
});

test('a file opens in its program only when it cannot run, whatever its name or a link to it says', async () => {
  const at = realpathSync(dir);
  const make = (name: string, mode = 0o644) => (writeFileSync(join(at, name), ''), chmodSync(join(at, name), mode), join(at, name));
  const [notes, script, tool, app] = [make('Notes.MD'), make('run.command'), make('data.json', 0o755), join(at, 'Calculator.app')];
  mkdirSync(app);
  mkdirSync(join(at, 'src'));
  const disguised = join(at, 'readme.txt');
  symlinkSync(script, disguised);
  const ran: string[][] = [];
  const machine = (system: NodeJS.Platform, code = 0) => ({ system, run: async (command: string, args: string[]) => (ran.push([command, ...args]), { code, output: '' }) });
  const opened = async (path: string) => (await openFile(machine('darwin'), path)).opened;
  expect([await opened(notes), await opened(join(at, 'src'))]).toEqual([true, true]);
  expect(ran.splice(0)).toEqual([['/usr/bin/open', notes], ['/usr/bin/open', join(at, 'src')]]);
  for (const path of [script, tool, app, disguised]) expect(await opened(path), path).toBe(false);
  expect(ran.splice(0)).toEqual([script, tool, app, disguised].map((path) => ['/usr/bin/open', '-R', path]));
  expect(await openFile(machine('linux'), notes)).toEqual({ opened: true });
  expect(ran).toEqual([['xdg-open', notes]]);
  await expect(openFile(machine('linux', 3), notes)).rejects.toMatchObject({ code: 'file.notOpened' });
  await expect(openFile(machine('darwin'), join(at, 'gone'))).rejects.toMatchObject({ code: 'file.missing' });
});

test('a picture is asked once, a failed one again after ten minutes, and only an image is one', async () => {
  let at = 0;
  const replies = [new Response('no', { status: 404 }), new Response('<svg/>', { headers: { 'Content-Type': 'image/svg+xml' } }), new Response('x', { headers: { 'Content-Type': 'image/png' } })];
  const asked = vi.spyOn(globalThis, 'fetch').mockImplementation(async () => replies.shift()!);
  const picture = githubPictures(() => at);
  const appId = '15368';
  expect([await picture({ appId }), await picture({ appId })]).toEqual([null, null]);
  expect(asked).toHaveBeenCalledTimes(1);
  at = 600_000;
  expect(await picture({ appId })).toBeNull();
  at = 1_200_000;
  expect([await picture({ appId }), await picture({ appId })]).toEqual(Array(2).fill('data:image/png;base64,eA=='));
  expect(asked.mock.calls.map(([url]) => url)).toEqual(Array(3).fill('https://avatars.githubusercontent.com/in/15368?s=192'));
  asked.mockRestore();
  const answer = machineAnswers({ sharing: {}, hosts: {}, dictations: {}, cleanup: {} } as unknown as MachinePorts);
  for (const of of [{ login: '../in/1' }, { login: '-a' }, { appId: '1/2' }, {}]) expect(await answer(JSON.stringify({ cmd: 'githubPicture', of }))).toMatchObject({ code: 'request.invalid' });
});
