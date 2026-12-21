import { mkdtempSync, readFileSync, rmSync, writeFileSync } from 'node:fs';
import { tmpdir } from 'node:os';
import { join } from 'node:path';
import { afterEach, beforeEach, expect, test, vi } from 'vitest';
import { serverBlockedPathOf, serverDevicesPathOf, serverTokenPathOf } from '../../../config/places.ts';
import { deviceLog, readBlocked } from '../../../connection/access/devices.ts';
import { serverToken } from '../../../connection/access/identity.ts';
import { CliError } from '../cli-error.ts';
import { serverAllow, serverBlock, serverNewToken } from './server-access.ts';

let folder: string;
let printed: string;
beforeEach(() => {
  folder = mkdtempSync(join(tmpdir(), 'sa-'));
  printed = '';
  vi.spyOn(process.stdout, 'write').mockImplementation((text) => {
    printed += String(text);
    return true;
  });
});
afterEach(() => {
  vi.restoreAllMocks();
  rmSync(folder, { recursive: true, force: true });
});

const device = (id: string, name: string) => ({ id, name, dnsName: null, address: '100.64.0.9', os: null, own: true });
const seen = (...devices: ReturnType<typeof device>[]) => {
  const log = deviceLog(serverDevicesPathOf(folder));
  for (const each of devices) log.connected(each)();
};
const refusal = (act: () => unknown) => {
  try {
    act();
  } catch (error) {
    if (error instanceof CliError) return { code: error.code, text: error.lines.join('\n') };
    throw error;
  }
  return undefined;
};

test('a device is blocked by its name or its id, and allowed again after it left the list', () => {
  seen(device('n1', 'phone'), device('n2', 'mini'));
  expect(serverBlock(folder, 'phone')).toBe(0);
  expect(printed).toContain('remove it from Tailscale too');
  expect(serverBlock(folder, 'n2')).toBe(0);
  expect(readBlocked(serverBlockedPathOf(folder)).map((each) => each.id)).toEqual(['n1', 'n2']);
  rmSync(serverDevicesPathOf(folder));
  expect(serverAllow(folder, 'phone')).toBe(0);
  expect(readBlocked(serverBlockedPathOf(folder)).map((each) => each.id)).toEqual(['n2']);
});

test('a name two devices share, one nobody has and the tunnel are refused, and nothing is blocked', () => {
  seen(device('n1', 'mini'), device('n2', 'mini'));
  expect(refusal(() => serverBlock(folder, 'mini'))).toMatchObject({ code: 2, text: expect.stringContaining('n2') });
  expect(refusal(() => serverBlock(folder, 'ghost'))?.code).toBe(1);
  expect(refusal(() => serverBlock(folder, 'tunnel'))?.text).toContain('new-token');
  expect(refusal(() => serverAllow(folder, 'mini'))?.code).toBe(1);
  expect(readBlocked(serverBlockedPathOf(folder))).toEqual([]);
});

test('a blocked file that is wrong is the command\'s error, and stays as it was', () => {
  seen(device('n1', 'phone'));
  writeFileSync(serverBlockedPathOf(folder), 'nope');
  expect(refusal(() => serverBlock(folder, 'phone'))?.text).toContain('blocked.json');
  expect(readFileSync(serverBlockedPathOf(folder), 'utf8')).toBe('nope');
});

test('a new token replaces the old one and is never printed', () => {
  const old = serverToken(serverTokenPathOf(folder));
  expect(serverNewToken(folder)).toBe(0);
  const fresh = serverToken(serverTokenPathOf(folder));
  expect(fresh).not.toBe(old);
  expect(printed).not.toContain(fresh);
});
