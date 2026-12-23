import { expect, test } from 'vitest';
import { chmodSync, mkdtempSync, rmSync, writeFileSync } from 'node:fs';
import { networkInterfaces, tmpdir } from 'node:os';
import { join } from 'node:path';
import { deviceLookup, isTailnetAddress, parseTailscaleStatus, tailscaleInfo, tailscaleSelfUser, tailscaleWhois } from './tailscale.ts';

/** Whether the lookup calls a connection the owner's own device. */
const ownDeviceCheck = (options: Parameters<typeof deviceLookup>[0]) => {
  const lookup = deviceLookup(options);
  return async (remote: string | undefined) => (await lookup(remote))?.own === true;
};

const running = JSON.stringify({ BackendState: 'Running', Self: { TailscaleIPs: ['100.101.102.103', 'fd7a:115c:a1e0::1'], DNSName: 'mac-casa.tail1234.ts.net.' } });

test('a signed-out Tailscale has a state and no addresses; text that is not JSON is an unknown state', () => {
  expect(parseTailscaleStatus(JSON.stringify({ BackendState: 'NeedsLogin' }))).toEqual({ installed: true, state: 'NeedsLogin', ips: [], dnsName: null });
  expect(parseTailscaleStatus('nope')).toEqual({ installed: true, state: 'Unknown', ips: [], dnsName: null });
});

test('no Tailscale command line is not installed; the app inside Applications is tried after the PATH', async () => {
  const tried: string[] = [];
  const missing = Object.assign(new Error('no'), { code: 'ENOENT' });
  expect(await tailscaleInfo(async (command) => { tried.push(command); throw missing; })).toEqual({ installed: false });
  expect(tried).toEqual(['tailscale', '/Applications/Tailscale.app/Contents/MacOS/Tailscale']);
  expect((await tailscaleInfo(async (command) => { if (command === 'tailscale') throw missing; return running; })).installed).toBe(true);
});

test('a Tailscale that fails is installed and stopped', async () => {
  expect(await tailscaleInfo(async () => { throw new Error('exit 1'); })).toEqual({ installed: true, state: 'Stopped', ips: [], dnsName: null });
});

const whoisReply = (extra: object = {}) => JSON.stringify({ Node: { ID: 1, User: 7, Name: 'a.tail.ts.net.', Tags: null, ...extra }, UserProfile: { ID: 7, LoginName: 'me@example.com' } });

test('whois says the user of a device and whether it has tags', async () => {
  expect(await tailscaleWhois('100.102.50.69', async () => whoisReply())).toMatchObject({ user: 7, tagged: false });
  expect(await tailscaleWhois('100.102.50.69', async () => whoisReply({ Tags: ['tag:server'] }))).toMatchObject({ user: 7, tagged: true });
  expect(await tailscaleWhois('100.102.50.69', async () => { throw new Error('Command failed: tailscale whois\n2026/12/23 00:45:22 peer not found\n'); })).toBeUndefined();
  await expect(tailscaleWhois('100.102.50.69', async () => { throw new Error('exit 1'); })).rejects.toThrow('exit 1');
  await expect(tailscaleWhois('100.102.50.69', async () => 'not json')).rejects.toThrow();
});

test('a try that hangs or prints no JSON is asked again with a longer time; a real no and no command line are not', async () => {
  for (const bad of [() => { throw Object.assign(new Error('timed out'), { killed: true }); }, () => 'The Tailscale GUI failed to start']) {
    const timeouts: Array<number | undefined> = [];
    expect(await tailscaleWhois('100.102.50.69', async (_command, _args, timeout) => { timeouts.push(timeout); return timeouts.length === 1 ? bad() : whoisReply(); })).toMatchObject({ user: 7 });
    expect(timeouts).toEqual([1500, 3000]);
  }
  let calls = 0;
  expect(await tailscaleWhois('100.102.50.69', async () => { calls += 1; throw new Error('peer not found'); })).toBeUndefined();
  expect(calls).toBe(1);
  calls = 0;
  expect(await tailscaleSelfUser(async () => { calls += 1; throw Object.assign(new Error('x'), { code: 'ENOENT' }); })).toBeUndefined();
  expect(calls).toBe(2); // one for each place it can be
});

test('the command line is run as a command line, and its "peer not found" is read from what it prints', async () => {
  const dir = mkdtempSync(join(tmpdir(), 'ts-'));
  const path = process.env.PATH;
  try {
    writeFileSync(join(dir, 'tailscale'), '#!/bin/sh\nif [ "$1" = whois ]; then echo "2026/12/23 00:45:22 peer not found" >&2; exit 1; fi\necho "{\\"BackendState\\":\\"Running\\",\\"Self\\":{\\"UserID\\":$TAILSCALE_BE_CLI}}"\n');
    chmodSync(join(dir, 'tailscale'), 0o755);
    process.env.PATH = dir;
    expect(await tailscaleSelfUser()).toBe(1);
    expect(await tailscaleWhois('100.64.0.1')).toBeUndefined();
  } finally {
    process.env.PATH = path;
    rmSync(dir, { recursive: true, force: true });
  }
});

test('the user this machine is signed in as is read from status, and only while Tailscale runs', async () => {
  expect(await tailscaleSelfUser(async () => JSON.stringify({ BackendState: 'Running', Self: { UserID: 7 } }))).toBe(7);
  expect(await tailscaleSelfUser(async () => JSON.stringify({ BackendState: 'Stopped', Self: { UserID: 7 } }))).toBeUndefined();
  expect(await tailscaleSelfUser(async () => { throw Object.assign(new Error('x'), { code: 'ENOENT' }); })).toBeUndefined();
  await expect(tailscaleSelfUser(async () => { throw new Error('exit 1'); })).rejects.toThrow('exit 1');
  await expect(tailscaleSelfUser(async () => '{}')).rejects.toThrow('BackendState');
});

test('a device of the same user with no tags is the owner\'s own; any other is not, and a loopback or outside address is never asked', async () => {
  const asked: string[] = [];
  const check = (who: { user: number | undefined; tagged: boolean } | undefined, signedIn = true) => ownDeviceCheck({ whois: async (ip) => { asked.push(ip); return who; }, selfUser: async () => (signedIn ? 7 : undefined) });
  expect(await check({ user: 7, tagged: false })('100.102.50.69')).toBe(true);
  expect(await check({ user: 7, tagged: false })('::ffff:100.102.50.69')).toBe(true);
  expect(await check({ user: 8, tagged: false })('100.102.50.69')).toBe(false); // a device shared in from someone else
  expect(await check({ user: 7, tagged: true })('100.102.50.69')).toBe(false); // a tagged server is not a person's device
  expect(await check(undefined)('100.102.50.69')).toBe(false);
  expect(await check({ user: 7, tagged: false }, false)('100.102.50.69')).toBe(false); // Tailscale not running here
  expect(await check({ user: undefined, tagged: false }, false)('100.102.50.69')).toBe(false);
  asked.length = 0;
  for (const ip of ['127.0.0.1', '::1', '192.168.1.5', undefined]) expect(await check({ user: 7, tagged: false })(ip)).toBe(false);
  expect(asked).toEqual([]);
});

test('a connection from one of this machine\'s own addresses is never the owner\'s other device, even with its tailnet address: it goes to the token', async () => {
  const asked: string[] = [];
  const check = ownDeviceCheck({ whois: async (ip) => { asked.push(ip); return { user: 7, tagged: false }; }, selfUser: async () => 7, own: () => ['127.0.0.1', '::1', '192.168.1.5', '100.100.1.1', 'fd7a:115c:a1e0::1'] });
  expect(await check('100.100.1.1')).toBe(false);
  expect(await check('::ffff:100.100.1.1')).toBe(false); // the same address, as an IPv4-mapped IPv6 one
  expect(asked).toEqual([]);
  expect(await check('100.100.1.2')).toBe(true); // another device of the same user still needs no token
  expect(asked).toEqual(['100.100.1.2']);
});

test('the addresses of this machine are read from its network interfaces by default', async () => {
  const mine = Object.values(networkInterfaces()).flatMap((list) => list ?? []).map((entry) => entry.address).find((address) => isTailnetAddress(address));
  const check = ownDeviceCheck({ whois: async () => ({ user: 7, tagged: false }), selfUser: async () => 7 });
  expect(await check('100.127.255.254')).toBe(true);
  if (mine !== undefined) expect(await check(mine)).toBe(false); // only on a machine that has a tailnet address
});

test('what Tailscale said is kept for 30 seconds, a refusal for 5', async () => {
  let clock = 1_000;
  let calls = 0;
  let user = 7;
  const check = ownDeviceCheck({ whois: async () => { calls += 1; return { user, tagged: false }; }, selfUser: async () => 7, now: () => clock });
  expect(await check('100.64.0.9')).toBe(true);
  clock += 29_000;
  expect(await check('100.64.0.9')).toBe(true);
  expect(calls).toBe(1);
  user = 8; // the device changed hands
  clock += 2_000;
  expect(await check('100.64.0.9')).toBe(false);
  expect(calls).toBe(2);
  user = 7;
  clock += 4_000;
  expect(await check('100.64.0.9')).toBe(false); // still the kept refusal
  clock += 2_000;
  expect(await check('100.64.0.9')).toBe(true);
  expect(calls).toBe(3);
});

test('whois gives the stable id and the name of the machine in Tailscale, never the host name, with no control characters', async () => {
  const reply = whoisReply({ StableID: 'nABC', ComputedName: 'iphone\u001b[31m-13-pro', Name: 'iphone-13-pro.tail1.ts.net.', Hostinfo: { OS: 'iOS', Hostname: 'localhost' } });
  expect(await tailscaleWhois('100.102.50.69', async () => reply)).toEqual({ user: 7, tagged: false, id: 'nABC', name: 'iphone[31m-13-pro', dnsName: 'iphone-13-pro.tail1.ts.net', os: 'iOS' });
  expect((await tailscaleWhois('100.102.50.69', async () => whoisReply({ Name: 'mini.tail1.ts.net.' })))?.name).toBe('mini');
});

test('a device Tailscale does not know goes by its address and is not an own one; a tunnel or a local client is no device', async () => {
  const lookup = deviceLookup({ whois: async () => undefined, selfUser: async () => 7, own: () => [] });
  expect(await lookup('::ffff:100.102.50.69')).toEqual({ id: '100.102.50.69', name: '100.102.50.69', dnsName: null, address: '100.102.50.69', os: null, own: false });
  expect(await lookup('127.0.0.1')).toBeUndefined();
});

test('connections that arrive together from one address ask Tailscale once', async () => {
  let asked = 0;
  const lookup = deviceLookup({ whois: async () => { asked += 1; return undefined; }, selfUser: async () => 7, own: () => [] });
  const devices = await Promise.all(['100.102.50.69', '100.102.50.69', '::ffff:100.102.50.69'].map(lookup));
  expect(asked).toBe(1);
  expect(devices.map((device) => device?.id)).toEqual(['100.102.50.69', '100.102.50.69', '100.102.50.69']);
  await lookup('100.102.50.70');
  expect(asked).toBe(2);
});

test('a check Tailscale did not answer is not an own device, is asked again at once, and never stretches an older yes', async () => {
  let clock = 1_000;
  let hung = false;
  const lookup = deviceLookup({ whois: async () => { if (hung) throw new Error('timed out'); return { user: 7, tagged: false, id: 'nPhone' }; }, selfUser: async () => 7, now: () => clock, own: () => [] });
  expect(await lookup('100.64.0.9')).toMatchObject({ own: true });
  hung = true;
  clock += 31_000;
  expect(await lookup('100.64.0.9')).toMatchObject({ id: '100.64.0.9', own: false, unanswered: true });
  hung = false;
  expect(await lookup('100.64.0.9')).toMatchObject({ id: 'nPhone', own: true });
});

test('one of the two asks failing is unanswered unless the other one already says no', async () => {
  const hung = async (): Promise<never> => { throw new Error('timed out'); };
  const check = (options: Parameters<typeof deviceLookup>[0]) => deviceLookup({ own: () => [], ...options })('100.64.0.9');
  expect(await check({ whois: async () => ({ user: 7, tagged: false, id: 'nPhone' }), selfUser: hung })).toMatchObject({ id: 'nPhone', own: false, unanswered: true });
  expect(await check({ whois: hung, selfUser: async () => 7 })).toMatchObject({ own: false, unanswered: true });
  for (const settled of [{ whois: async () => undefined, selfUser: hung }, { whois: async () => ({ user: 7, tagged: true }), selfUser: hung }, { whois: hung, selfUser: async () => undefined }]) {
    expect((await check(settled))?.unanswered).toBeUndefined();
  }
});
