import { mkdtempSync, readdirSync, rmSync, statSync, writeFileSync } from 'node:fs';
import { tmpdir } from 'node:os';
import { join } from 'node:path';
import { afterEach, beforeEach, expect, test } from 'vitest';
import { allowDevice, blockDevice, deviceLog, isBlockedDevice, readBlocked, readDevices, RECENT_MS, tunnelId } from './devices.ts';
import type { RemoteDevice } from './tailscale.ts';

let dir: string;
let file: string;
beforeEach(() => {
  dir = mkdtempSync(join(tmpdir(), 'dv-'));
  file = join(dir, 'server', 'devices.json');
});
afterEach(() => rmSync(dir, { recursive: true, force: true }));

const phone: RemoteDevice = { id: 'nPhone', name: 'iphone-13-pro', dnsName: 'iphone-13-pro.tail1.ts.net', address: '100.64.0.9', os: 'iOS', own: true };
const read = (now: number, running = true) => readDevices(file, { running, now });

test('a device is connected from its first connection to its last, and seen when the last ended', () => {
  let clock = 1000;
  const log = deviceLog(file, { now: () => clock });
  const first = log.connected(phone);
  clock = 2000;
  const second = log.connected(phone);
  expect(read(clock)).toEqual([{ id: 'nPhone', name: 'iphone-13-pro', dnsName: 'iphone-13-pro.tail1.ts.net', address: '100.64.0.9', os: 'iOS', token: false, connectedAt: 1000, lastSeenAt: 2000 }]);
  first();
  first(); // said twice, it counts once
  expect(read(clock)[0]?.connectedAt).toBe(1000);
  clock = 5000;
  second();
  expect(read(clock)[0]).toMatchObject({ connectedAt: null, lastSeenAt: 5000 });
  expect(statSync(file).mode & 0o777).toBe(0o600);
  expect(readdirSync(join(dir, 'server'))).toEqual(['devices.json']);
});

test('the clients that come through this machine are one entry, there only while one is connected', () => {
  const log = deviceLog(file, { now: () => 1000 });
  const [a, b] = [log.connected(undefined), log.connected(undefined)];
  expect(read(1000)).toMatchObject([{ id: tunnelId, address: null, token: true }]);
  a();
  expect(read(1000)).toHaveLength(1);
  b();
  expect(read(1000)).toEqual([]);
});

test('a device not seen for seven days leaves the list, and what a server left connected when it died is not connected', () => {
  deviceLog(file, { now: () => 1000 }).connected(phone); // it never says it left
  expect(read(2000, false)).toMatchObject([{ id: 'nPhone', connectedAt: null, lastSeenAt: 1000 }]);
  expect(read(1000 + RECENT_MS - 1, false)).toHaveLength(1);
  expect(read(1000 + RECENT_MS, false)).toEqual([]);
});

test('a server that starts after one that died shows nobody connected before anyone comes', () => {
  const died = deviceLog(file, { now: () => 1000 });
  died.connected(phone);
  died.connected(undefined);
  const next = deviceLog(file, { now: () => 2000 });
  expect(read(2000)).toHaveLength(2); // it may not get the port, and then the list is not its own
  next.start();
  expect(read(2000)).toMatchObject([{ id: 'nPhone', connectedAt: null, lastSeenAt: 1000 }]);
});

test('a server that ends says who was connected was seen then, and the next one starts from that', () => {
  let clock = 1000;
  const log = deviceLog(file, { now: () => clock });
  log.connected(phone);
  clock = 9000;
  log.stop();
  deviceLog(file, { now: () => clock }).connected({ ...phone, id: 'nMini', name: 'mini' });
  expect(read(clock)).toMatchObject([{ id: 'nPhone', connectedAt: null, lastSeenAt: 9000 }, { id: 'nMini', connectedAt: 9000 }]);
});

test('a list that is not one is empty, and one that cannot be written does not fail the connection', () => {
  writeFileSync(join(dir, 'x.json'), '{"not":"a list"}');
  expect(readDevices(join(dir, 'x.json'), { running: true })).toEqual([]);
  let failures = 0;
  const log = deviceLog(join(dir, 'x.json', 'devices.json'), { failed: () => void (failures += 1) });
  log.connected(phone)();
  expect(failures).toBe(2);
});

test('blocking keeps a device by its id until it is allowed; blocking it again keeps one', () => {
  const path = join(dir, 'server', 'blocked.json');
  expect(readBlocked(path)).toEqual([]);
  blockDevice(path, phone, 1);
  blockDevice(path, phone, 2);
  expect(readBlocked(path)).toEqual([{ id: 'nPhone', name: 'iphone-13-pro', address: '100.64.0.9', blockedAt: 2 }]);
  expect(isBlockedDevice(readBlocked(path), { ...phone, address: '100.64.0.77' })).toBe(true); // its address changed
  expect(isBlockedDevice(readBlocked(path), { ...phone, id: 'nOther' })).toBe(false); // another device that took its address
  allowDevice(path, 'nPhone');
  expect(readBlocked(path)).toEqual([]);
});

test('with Tailscale not answering a device is told by its address, whichever side has only that', () => {
  const unknown = { ...phone, id: phone.address };
  expect(isBlockedDevice([{ id: 'nPhone', name: '', address: phone.address, blockedAt: 1 }], unknown)).toBe(true);
  expect(isBlockedDevice([{ id: phone.address, name: '', address: phone.address, blockedAt: 1 }], phone)).toBe(true);
});

test('a blocked file that holds something else is an error, never an empty list', () => {
  const path = join(dir, 'blocked.json');
  for (const text of ['', 'nope', '{}', '[{"id":"x"}]']) {
    writeFileSync(path, text);
    expect(() => readBlocked(path), text).toThrow(/does not hold a list of blocked devices/);
    expect(() => blockDevice(path, phone), text).toThrow(); // and it is not overwritten
  }
});
