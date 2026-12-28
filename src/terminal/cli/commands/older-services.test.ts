import { mkdirSync, mkdtempSync, rmSync } from 'node:fs';
import { createServer, type Server } from 'node:net';
import { tmpdir } from 'node:os';
import { dirname, join } from 'node:path';
import { afterEach, beforeEach, expect, test, vi } from 'vitest';
import { isOlder, olderServices, replaceOlder } from './older-services.ts';

let root: string;
const servers = new Set<Server>();
beforeEach(() => void (root = mkdtempSync(join(tmpdir(), 'os-')))); // short: a socket path holds 103 bytes on macOS
afterEach(() => {
  for (const server of servers) server.close();
  servers.clear();
  rmSync(root, { recursive: true, force: true });
});

/** A service of another version and protocol: it answers with `says`, and goes away when it is told to stop. */
async function service(path: string, version: string, says: Record<string, () => unknown> = {}) {
  mkdirSync(dirname(path), { recursive: true });
  const asked: string[] = [];
  const server = createServer((connection) => {
    connection.on('error', () => {});
    connection.write(`${JSON.stringify({ event: 'hello', protocol: 1, pid: 1, startedAt: 0, version, capabilities: [] })}\n`);
    connection.on('data', (chunk) => {
      for (const line of String(chunk).split('\n').filter(Boolean)) {
        const { id, cmd } = JSON.parse(line) as { id: number; cmd: string };
        asked.push(cmd);
        connection.write(`${JSON.stringify({ id, ok: true, data: says[cmd]?.() })}\n`);
        if (cmd === 'stop') server.close(() => servers.delete(server));
      }
    });
  });
  servers.add(server);
  await new Promise<void>((resolve) => server.listen(path, resolve));
  return asked;
}

test('a version is older only when both are numbers', () => {
  expect([isOlder('0.9.0', '0.10.0'), isOlder('1.2', '1.2.1')]).toEqual([true, true]);
  expect([isOlder('1.2.0', '1.2'), isOlder('0.10.0', '0.9.9'), isOlder('unknown', '1.0'), isOlder('1.2-beta', '1.3')]).toEqual([false, false, false, false]);
});

test('an older sessions service is stopped once no session works, and one that is not older is left', async () => {
  const socket = join(root, 'sessions', 'state', 'sessions.sock');
  let state = 'waiting_approval';
  const asked = await service(socket, '1.0.0', { list: () => ({ sessions: [{ state: 'idle' }, { state }] }) });
  expect(await olderServices(root, { installed: '1.0.0' }).sessions()).toBe(true);
  expect(asked).toEqual([]);
  const { sessions } = olderServices(root, { installed: '1.0.1' });
  expect(await sessions()).toBe(false);
  state = 'idle';
  expect(await sessions()).toBe(true);
  expect(asked).toEqual(['list', 'list', 'stop']);
  expect(await sessions()).toBe(true); // nothing answers there
});

test('an older Fleet takes no new work until it is free, then starts again, paused only if the person had it so', async () => {
  const socket = join(root, 'engine', 'state', 'control.sock');
  for (const byPerson of [false, true]) {
    let [paused, working] = [byPerson, [{}]];
    const asked = await service(socket, '1.0.0', { snapshot: () => ({ paused, sessions: working, runningEpics: 0 }), pause: () => void (paused = true) });
    let next: string[] = [];
    const start = vi.fn(async () => void (next = await service(socket, '1.0.1')));
    const { fleet } = olderServices(root, { installed: '1.0.1', start });
    expect([await fleet(), await fleet()]).toEqual([false, false]);
    expect(asked).toEqual(byPerson ? ['snapshot', 'snapshot'] : ['snapshot', 'pause', 'snapshot']);
    expect(start).not.toHaveBeenCalled();
    working = [];
    expect(await fleet()).toBe(true);
    expect(asked.at(-1)).toBe('stop');
    expect(next).toEqual(byPerson ? ['pause'] : []);
    for (const server of servers) server.close();
    servers.clear();
  }
});

test('what is not free, or fails, is looked at again, and what is done is not', async () => {
  const [done, busy, broken] = [vi.fn(async () => true), vi.fn().mockResolvedValueOnce(false).mockResolvedValue(true), vi.fn().mockRejectedValueOnce(new Error('no answer')).mockResolvedValue(true)];
  await replaceOlder({ done, busy, broken }, 5);
  await vi.waitFor(() => expect(broken).toHaveBeenCalledTimes(2));
  await new Promise((resolve) => setTimeout(resolve, 20));
  expect([done, busy, broken].map(({ mock }) => mock.calls.length)).toEqual([1, 2, 2]);
});
