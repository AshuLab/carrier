import { readFileSync, writeFileSync } from 'node:fs';
import { fileURLToPath } from 'node:url';
import { expect, test } from 'vitest';
import { qrLines, serverCode, serverCodeAddress, serverCodeLink } from './server-code.ts';
import { duration, serverStatusLines, supervised, type ServerFacts } from './server-status.ts';

const T0 = Date.UTC(2026, 11, 5, 15, 4);
const base: ServerFacts = {
  running: { pid: 7, host: '100.108.58.59', port: 47770, startedAt: T0, serverId: 'abc', version: '0.27.0' },
  job: { installed: true, loaded: true, listen: 'tailscale:47770', pid: 7 },
  tokenFile: '/c/server.token', logFile: '/c/server/logs/server.log',
  tailscale: { installed: true, state: 'Running', ips: ['100.108.58.59'], dnsName: 'mac.tail1.ts.net' },
  now: T0 + (3 * 3600 + 12 * 60 + 5) * 1000,
};

test('a time is said with its two biggest units', () => {
  expect(duration(40_000)).toBe('40s');
  expect(duration(12 * 60_000 + 5000)).toBe('12m 5s');
  expect(duration((3 * 3600 + 12 * 60) * 1000)).toBe('3h 12m');
  expect(duration((2 * 86_400 + 5 * 3600 + 59 * 60) * 1000)).toBe('2d 5h');
  expect(duration(-5)).toBe('0s');
});

test('the process is the supervised one only when launchd keeps the very process that runs', () => {
  expect(supervised(base)).toBe(true);
  expect(supervised({ ...base, job: { ...base.job, pid: 8 } })).toBe(false); // a server by hand beside the job
  expect(supervised({ ...base, job: { ...base.job, loaded: false } })).toBe(false);
  expect(supervised({ ...base, running: undefined })).toBe(false);
});

test('a running server says how long, where, who started it, the token, Tailscale and the log', () => {
  const text = serverStatusLines(base).join('\n');
  expect(text).toContain('Carrier server is running (pid 7, version 0.27.0).');
  expect(text).toContain('3h 12m');
  expect(text).toContain('100.108.58.59:47770');
  expect(text).toContain('yes: the login job starts it at login and again after a crash');
  expect(text).toContain('installed, listens on tailscale:47770');
  expect(text).toContain('mac.tail1.ts.net (100.108.58.59)');
  expect(text).toContain('/c/server.token');
  expect(text).toContain('carrier server logs');
});

test('a server by hand says it is not restarted, and how to have it be', () => {
  const byHand = serverStatusLines({ ...base, job: { installed: false, loaded: false, listen: undefined, pid: undefined } }).join('\n');
  expect(byHand).toContain('no: it was started by hand, so it is not started at login nor after a crash (`carrier server install` does)');
  expect(byHand).toContain('not installed');
  const beside = serverStatusLines({ ...base, job: { ...base.job, pid: 99 } }).join('\n');
  expect(beside).toContain('outside the login job');
});

test('a server that is not running says how to start it, and what the login job is', () => {
  const none = serverStatusLines({ ...base, running: undefined, job: { installed: false, loaded: false, listen: undefined, pid: undefined } }).join('\n');
  expect(none).toContain('Carrier server is not running.');
  expect(none).toContain('carrier server start [--listen');
  expect(none).toContain('carrier server install');
  const withJob = serverStatusLines({ ...base, running: undefined, job: { installed: true, loaded: false, listen: '127.0.0.1:47770', pid: undefined } }).join('\n');
  expect(withJob).toContain('installed, listens on 127.0.0.1:47770, not loaded');
  expect(withJob).not.toContain('install [--listen');
});

test('the devices and the blocked ones are listed, also while the server does not run', () => {
  const device = { dnsName: null, address: null, os: null, token: false };
  const facts = { ...base, devices: [{ ...device, id: 'n1', name: 'phone', connectedAt: base.now - 60_000, lastSeenAt: base.now }, { ...device, id: 'n2', name: 'mini', connectedAt: null, lastSeenAt: base.now - 3_600_000 }, { ...device, id: 'tunnel', name: '', connectedAt: base.now, lastSeenAt: base.now }], blocked: [{ name: 'old mac' }] };
  const text = serverStatusLines(facts).join('\n');
  expect(text).toContain('Devices:    phone, connected for 1m 0s\n              mini, seen 1h 0m ago\n              SSH tunnel, connected for 0s\n  Blocked:    old mac');
  expect(serverStatusLines({ ...facts, running: undefined }).join('\n')).toContain('Blocked:    old mac');
});

test('Tailscale is said in words for each state', () => {
  const words = (tailscale: ServerFacts['tailscale']) => serverStatusLines({ ...base, tailscale }).join('\n');
  expect(words({ installed: false })).toContain('not installed (another device needs the token');
  expect(words({ installed: true, state: 'NeedsLogin', ips: [], dnsName: null })).toContain('signed out: open Tailscale');
  expect(words({ installed: true, state: 'Stopped', ips: [], dnsName: null })).toContain('stopped: open Tailscale');
});

const running = { host: '100.108.58.59', port: 47770, serverId: '0b9f2c1e-1d2a-4c3b-9a8e-123456789abc' };
const tailscale: ServerFacts['tailscale'] = { installed: true, state: 'Running', ips: ['100.108.58.59'], dnsName: 'mac.tail1.ts.net' };
const token = 'ab'.repeat(32);

test('the code gives the address a phone reaches: the tailnet name when the server listens on Tailscale, none on loopback', () => {
  expect(serverCodeAddress(running, tailscale)).toBe('mac.tail1.ts.net:47770');
  expect(serverCodeAddress(running, { ...tailscale, dnsName: null })).toBe('100.108.58.59:47770');
  expect(serverCodeAddress(running, { installed: false })).toBe('100.108.58.59:47770');
  expect(serverCodeAddress(running, { ...tailscale, state: 'Stopped' })).toBe('100.108.58.59:47770');
  expect(serverCodeAddress({ host: '127.0.0.1', port: 47770 }, tailscale)).toBeNull();
  expect(serverCodeAddress({ host: '::1', port: 47770 }, tailscale)).toBeNull();
  expect(serverCode(undefined, tailscale)).toBeNull();
});

test('the link percent-encodes its values and carries the token only when given', () => {
  expect(serverCodeLink('mac.tail1.ts.net:47770', running.serverId)).toBe(`carrier://server?url=ws://mac.tail1.ts.net:47770&id=${running.serverId}`);
  expect(serverCodeLink('mac.tail1.ts.net:47770', running.serverId, token)).toBe(`carrier://server?url=ws://mac.tail1.ts.net:47770&id=${running.serverId}&token=${token}`);
  expect(serverCodeLink('a&b#c', 'x y=z', 't+/%')).toBe('carrier://server?url=ws://a%26b%23c&id=x%20y%3Dz&token=t%2B/%25');
});

test('the QR is half blocks of one width, black on white in color and light blocks without it', () => {
  const link = serverCodeLink('mac.tail1.ts.net:47770', running.serverId);
  const plain = qrLines(link, false);
  expect(plain.length).toBeGreaterThan(10);
  expect(new Set(plain.map((line) => line.length)).size).toBe(1);
  expect(plain.every((line) => /^[ ▀▄█]+$/.test(line))).toBe(true);
  expect(plain[0]).toMatch(/^█+$/); // the quiet zone is light, and light is lit
  const colored = qrLines(link, true);
  expect(colored).toHaveLength(plain.length);
  expect(colored.every((line) => line.startsWith('\x1b[30;107m') && line.endsWith('\x1b[0m'))).toBe(true);
  expect(colored[0]).toBe(`\x1b[30;107m${' '.repeat(plain[0]!.length)}\x1b[0m`); // and dark is drawn
});

test('status prints the code without the token, with it only on --with-token, and says why when no phone reaches the server', () => {
  const without = serverStatusLines(base).join('\n');
  expect(without).toContain('Server code: scan it with Carrier on your iPhone');
  expect(without).toContain(`carrier://server?url=ws://mac.tail1.ts.net:47770&id=abc\n`);
  expect(without).not.toContain('token=');
  expect(without).toContain('--with-token');
  expect(without).toMatch(/[▀▄█]/);
  const withToken = serverStatusLines({ ...base, token }).join('\n');
  expect(withToken).toContain(`&id=abc&token=${token}`);
  expect(withToken).toContain('whoever sees this code can use this server');
  const loopback = serverStatusLines({ ...base, running: { ...base.running!, host: '127.0.0.1' }, token }).join('\n');
  expect(loopback).toContain('a phone cannot reach it');
  expect(loopback).not.toMatch(/[▀▄█]/);
  expect(loopback).not.toContain(token);
  expect(serverStatusLines({ ...base, running: undefined }).join('\n')).not.toContain('Server code');
});

test('the link is the contract fixture that CarrierCoreTests parses', () => {
  // UPDATE_FIXTURES=1 rewrites it (apple/Tests/CarrierCoreTests/Connection/ServerCodeTests.swift)
  const cases = [
    { name: 'tailnet name, no token', address: 'mac.tail1.ts.net:47770', id: running.serverId, token: null },
    { name: 'tailnet name, with token', address: 'mac.tail1.ts.net:47770', id: running.serverId, token },
    { name: 'address only', address: '100.108.58.59:47770', id: running.serverId, token: null },
    { name: 'characters that need percent-encoding', address: 'a&b#c:1', id: 'x y=z', token: "t+/%!*'()~" },
  ].map((one) => ({ ...one, link: serverCodeLink(one.address, one.id, one.token ?? undefined) }));
  const refused = [
    { name: 'another scheme', link: 'http://server?url=ws://mac:47770&id=abc' },
    { name: 'another host', link: 'carrier://session?url=ws://mac:47770&id=abc' },
    { name: 'no url', link: 'carrier://server?id=abc' },
    { name: 'no id', link: 'carrier://server?url=ws://mac:47770' },
    { name: 'an url that is not a WebSocket', link: 'carrier://server?url=http://mac:47770&id=abc' },
    { name: 'not a link', link: 'mac.tail1.ts.net:47770' },
  ];
  const json = `${JSON.stringify({ cases, refused }, null, 2)}\n`;
  const file = fileURLToPath(new URL('../../../../apple/Tests/Fixtures/server-code.json', import.meta.url));
  if (process.env.UPDATE_FIXTURES === '1') writeFileSync(file, json);
  expect(json).toBe(readFileSync(file, 'utf8'));
});
