import { mkdirSync, mkdtempSync, rmSync } from 'node:fs';
import { createServer, type Server } from 'node:net';
import { tmpdir } from 'node:os';
import { join } from 'node:path';
import { afterEach, beforeEach, expect, test, vi } from 'vitest';
import { chatCommand } from './chat.ts';
import { controlCommand } from './control.ts';

// A process left running from before an upgrade: it says hello with protocol 1, answers `stop` and goes away.
let root: string;
let server: Server | undefined;
let written: string[];
beforeEach(() => {
  root = mkdtempSync(join(tmpdir(), 'op-')); // short: a socket path holds 103 bytes on macOS
  vi.stubEnv('CARRIER_HOME', root);
  written = [];
  vi.spyOn(process.stdout, 'write').mockImplementation((text) => (written.push(String(text)), true));
});
afterEach(() => {
  server?.close();
  server = undefined;
  rmSync(root, { recursive: true, force: true });
  vi.restoreAllMocks();
  vi.unstubAllEnvs();
});

async function oldProcess(socket: string) {
  mkdirSync(join(socket, '..'), { recursive: true });
  const requests: string[] = [];
  server = createServer((connection) => {
    connection.write(`${JSON.stringify({ event: 'hello', protocol: 1, pid: 1, startedAt: 0, version: '0.0.1', capabilities: [] })}\n`);
    connection.on('data', (chunk) => {
      for (const line of String(chunk).split('\n').filter(Boolean)) {
        const { id, cmd } = JSON.parse(line);
        requests.push(cmd);
        connection.write(`${JSON.stringify({ id, ok: true })}\n`);
        if (cmd === 'stop') {
          server?.close();
          connection.end();
        }
      }
    });
  });
  await new Promise<void>((resolve) => server!.listen(socket, resolve));
  return requests;
}

test('carrier stop reaches an engine that speaks protocol 1', async () => {
  const requests = await oldProcess(join(root, 'engine', 'state', 'control.sock'));
  expect(await controlCommand('stop', root)).toBe(0);
  expect(requests).toEqual(['stop']);
  expect(written.join('')).toBe('Carrier stopped\n');
});

test('carrier chat --stop reaches a sessions service that speaks protocol 1', async () => {
  const requests = await oldProcess(join(root, 'sessions', 'state', 'sessions.sock'));
  expect(await chatCommand({ stop: true })).toBe(0);
  expect(requests).toEqual(['stop']);
  expect(written.join('')).toBe('Sessions service stopped\n');
});

test('any other command refuses an engine of another protocol and says how to stop it', async () => {
  const requests = await oldProcess(join(root, 'engine', 'state', 'control.sock'));
  await expect(controlCommand('pause', root)).rejects.toMatchObject({ code: 2, lines: [expect.stringMatching(/is older than this carrier .*Stop it with carrier stop/)] });
  expect(requests).toEqual([]);
});
