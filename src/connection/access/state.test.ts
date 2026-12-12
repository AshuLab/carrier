import { mkdtempSync, rmSync, writeFileSync } from 'node:fs';
import { tmpdir } from 'node:os';
import { join } from 'node:path';
import { afterEach, beforeEach, expect, test } from 'vitest';
import { isAlive, readServerState, removeServerState, runningServer, writeServerState } from './state.ts';

let dir: string;
beforeEach(() => void (dir = mkdtempSync(join(tmpdir(), 'ss-'))));
afterEach(() => rmSync(dir, { recursive: true, force: true }));

const state = (pid: number) => ({ pid, host: '100.64.0.1', port: 47770, startedAt: 1, serverId: 'id', version: '1.0.0' });

test('the state written is the state read, and a running process is a running server', () => {
  const path = join(dir, 'server', 'server.json');
  writeServerState(path, state(process.pid));
  expect(readServerState(path)).toEqual(state(process.pid));
  expect(runningServer(path)?.port).toBe(47770);
});

test('a state left by a process that is gone is not a running server', () => {
  const path = join(dir, 'server.json');
  writeServerState(path, state(2 ** 22 + 1));
  expect(isAlive(2 ** 22 + 1)).toBe(false);
  expect(runningServer(path)).toBeUndefined();
});

test('a file that is not a state reads as none and is left alone', () => {
  const path = join(dir, 'server.json');
  writeFileSync(path, '{"pid":"x"}');
  expect(readServerState(path)).toBeUndefined();
  removeServerState(path);
  expect(readServerState(path)).toBeUndefined();
});

test('only the process that wrote the state removes it', () => {
  const path = join(dir, 'server.json');
  writeServerState(path, state(process.pid));
  removeServerState(path, process.pid + 1);
  expect(readServerState(path)).toBeDefined();
  removeServerState(path);
  expect(readServerState(path)).toBeUndefined();
});
