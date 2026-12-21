import { mkdtempSync, rmSync, writeFileSync } from 'node:fs';
import { tmpdir } from 'node:os';
import { join } from 'node:path';
import { afterEach, beforeEach, expect, test } from 'vitest';
import { accessFiles } from './access-files.ts';
import { allowDevice, blockDevice } from './devices.ts';

let dir: string;
beforeEach(() => void (dir = mkdtempSync(join(tmpdir(), 'af-'))));
afterEach(() => rmSync(dir, { recursive: true, force: true }));

const phone = { id: 'nPhone', name: 'phone', address: '100.64.0.9' };
const open = (failed: (why: string) => void = () => {}) => accessFiles({ blockedFile: join(dir, 'blocked.json'), tokenFile: join(dir, 'server.token'), failed });

test('a server does not start with a blocked file that is wrong', () => {
  writeFileSync(join(dir, 'blocked.json'), 'nope');
  expect(() => open()).toThrow(/does not hold a list of blocked devices/);
});

test('a device blocked or allowed, and a token renewed, hold from the next read', () => {
  const files = open();
  const first = files.token();
  blockDevice(join(dir, 'blocked.json'), phone);
  rmSync(join(dir, 'server.token')); // the next read makes another
  expect(files.blocked()).toEqual([]);
  files.reread();
  expect(files.blocked()).toMatchObject([phone]);
  expect(files.token() === first).toBe(false);
  allowDevice(join(dir, 'blocked.json'), phone.id);
  files.reread();
  expect(files.blocked()).toEqual([]);
});

test('a blocked file that goes wrong while the server runs keeps the last list, and is told once until it is right again', () => {
  const said: string[] = [];
  const files = open((why) => said.push(why));
  blockDevice(join(dir, 'blocked.json'), phone);
  files.reread();
  const token = files.token();
  writeFileSync(join(dir, 'blocked.json'), 'nope');
  files.reread();
  files.reread();
  expect(files.blocked()).toMatchObject([phone]);
  expect(files.token() === token).toBe(true);
  expect(said).toHaveLength(1);
  writeFileSync(join(dir, 'blocked.json'), '[]');
  files.reread();
  expect(files.blocked()).toEqual([]);
  writeFileSync(join(dir, 'blocked.json'), 'nope');
  files.reread();
  expect(said).toHaveLength(2);
});
