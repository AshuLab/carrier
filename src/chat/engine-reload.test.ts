import { mkdirSync, mkdtempSync, rmSync } from 'node:fs';
import { createServer } from 'node:net';
import { tmpdir } from 'node:os';
import { join } from 'node:path';
import { afterEach, beforeEach, expect, test } from 'vitest';
import { enginePlacesOf } from '../config/places.ts';
import { fakeEngine } from './fake-engine.ts';
import { reloadEngine, withEngineOutcome } from './engine-reload.ts';

let folder: string;
let closers: (() => void)[];
beforeEach(() => {
  folder = mkdtempSync(join(tmpdir(), 'er-')); // short: a socket path holds 103 bytes on macOS
  closers = [];
});
afterEach(() => {
  for (const close of closers) close();
  rmSync(folder, { recursive: true, force: true });
});

const reason = { error: 'repos[0]: tilde is not a repo', code: 'config.problem', params: { path: 'repos[0]', problem: 'notARepo' } };

/** An engine socket that says hello (with `capabilities`) and then drops each connection on its first request. */
async function silentEngine(capabilities: string[]) {
  mkdirSync(enginePlacesOf(folder).state, { recursive: true });
  const server = createServer((socket) => {
    socket.on('error', () => {});
    socket.write(`${JSON.stringify({ event: 'hello', protocol: 1, pid: process.pid, startedAt: 0, version: 'test', capabilities })}\n`);
    socket.on('data', () => socket.destroy());
  });
  await new Promise<void>((resolve) => server.listen(enginePlacesOf(folder).socket, resolve));
  closers.push(() => void server.close());
}

test('an engine that applied the files is applied, and nobody listening is notRunning', async () => {
  expect(await reloadEngine(folder)).toEqual({ engine: 'notRunning' });
  const engine = await fakeEngine(folder, 'applied');
  closers.push(engine.close);
  expect(await reloadEngine(folder)).toEqual({ engine: 'applied' });
  expect(engine.reloads).toBe(1);
});

test('an engine that kept its settings is refused with its reason, as it gave it', async () => {
  closers.push((await fakeEngine(folder, reason)).close);
  expect(await reloadEngine(folder)).toEqual({ engine: 'refused', engineReason: reason });
});

test('an engine that answers its hello and then not the reload is refused with the words that say it may not have applied the change', async () => {
  await silentEngine(['reload']);
  expect(await reloadEngine(folder)).toEqual({ engine: 'refused', engineReason: { error: 'The engine did not answer, so it may not have applied the change', code: 'providers.engineNoAnswer', params: {} } });
});

test('an engine that does not list reload reads the files when it restarts, so it is notRunning', async () => {
  await silentEngine([]);
  expect(await reloadEngine(folder)).toEqual({ engine: 'notRunning' });
});

test('withEngineOutcome puts what the engine did beside what was saved, in the shape the engine own socket gave: a refusal is `reason` with its code, params and words', async () => {
  const written = { saved: { logLevel: 'debug' } };
  expect(await withEngineOutcome(written, folder)).toEqual({ saved: { logLevel: 'debug' }, engine: 'notRunning' });
  const engine = await fakeEngine(folder, 'applied');
  expect(await withEngineOutcome(written, folder)).toEqual({ saved: { logLevel: 'debug' }, engine: 'applied' });
  engine.close();
  rmSync(join(folder, 'engine'), { recursive: true });
  closers.push((await fakeEngine(folder, reason)).close);
  expect(await withEngineOutcome(written, folder)).toEqual({ saved: { logLevel: 'debug' }, engine: 'refused', reason });
});

test('an engine that refused without a code (it predates them) still answers a reason with a code', async () => {
  closers.push((await fakeEngine(folder, { error: 'no good', code: undefined as never, params: {} })).close);
  expect(await withEngineOutcome({ saved: {} }, folder)).toEqual({ saved: {}, engine: 'refused', reason: { code: 'request.refused', params: {}, error: 'no good' } });
});
