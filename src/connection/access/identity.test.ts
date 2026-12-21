import { mkdtempSync, readFileSync, readdirSync, rmSync, statSync, writeFileSync } from 'node:fs';
import { tmpdir } from 'node:os';
import { join } from 'node:path';
import { afterEach, beforeEach, expect, test } from 'vitest';
import { renewServerToken, serverId, serverToken } from './identity.ts';

let dir: string;
beforeEach(() => void (dir = mkdtempSync(join(tmpdir(), 'gi-'))));
afterEach(() => rmSync(dir, { recursive: true, force: true }));

test('the token is made once, user-only, and read back by the next process', () => {
  const file = join(dir, 'server.token');
  const first = serverToken(file);
  expect(first).toMatch(/^[0-9a-f]{64}$/);
  expect(statSync(file).mode & 0o777).toBe(0o600);
  expect(serverToken(file)).toBe(first);
  expect(readFileSync(file, 'utf8').trim()).toBe(first);
});

test('the server id is a UUID that stays the same', () => {
  const file = join(dir, 'server.id');
  const first = serverId(file);
  expect(first).toMatch(/^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$/);
  expect(serverId(file)).toBe(first);
});

test('a file that holds something else is an error and is not overwritten', () => {
  const file = join(dir, 'server.token');
  writeFileSync(file, 'hello\n');
  expect(() => serverToken(file)).toThrow(/does not hold a valid value/);
  expect(readFileSync(file, 'utf8')).toBe('hello\n');
});

test('a renewed token is another one, user-only, and leaves no temporary file; it also replaces a file that holds something else', () => {
  const file = join(dir, 'server.token');
  const first = serverToken(file);
  renewServerToken(file);
  expect(serverToken(file)).not.toBe(first);
  expect(statSync(file).mode & 0o777).toBe(0o600);
  expect(readdirSync(dir)).toEqual(['server.token']);
  writeFileSync(file, 'hello\n');
  renewServerToken(file);
  expect(serverToken(file)).toMatch(/^[0-9a-f]{64}$/);
});
