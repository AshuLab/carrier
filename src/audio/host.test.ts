import { mkdtempSync, rmSync } from 'node:fs';
import { connect } from 'node:net';
import { tmpdir } from 'node:os';
import { join } from 'node:path';
import { createInterface } from 'node:readline';
import { afterEach, beforeEach, expect, test, vi } from 'vitest';
import { audioPlacesOf } from '../config/places.ts';
import { FakeClock } from '../orchestration/fake.ts';
import { fakeDetector, fakeEngine, FakeStore } from './fake.ts';
import { AudioHostBusy, startAudioHost } from './host.ts';

let home: string;
let stop: (() => Promise<void>) | undefined;
beforeEach(() => {
  home = mkdtempSync(join(tmpdir(), 'au-')); // short: a socket path holds 103 bytes on macOS
  vi.stubEnv('CARRIER_HOME', home);
  stop = undefined;
});
afterEach(async () => {
  await stop?.();
  vi.unstubAllEnvs();
  rmSync(home, { recursive: true, force: true });
});

const host = async () => {
  const fakes = fakeEngine();
  const clock = new FakeClock();
  const exits: number[] = [];
  const deps = { engines: fakes.engines, detectorFrom: fakeDetector, clock, store: () => new FakeStore(), installLogging: () => {}, exit: (code: number) => void exits.push(code), signals: false };
  stop = (await startAudioHost(deps)).stop;
  return { ...fakes, clock, exits, deps };
};

function client() {
  const socket = connect(audioPlacesOf(home).socket);
  const lines: Record<string, unknown>[] = [];
  createInterface({ input: socket }).on('line', (line) => lines.push(JSON.parse(line)));
  const until = (match: (line: Record<string, unknown>) => boolean) => vi.waitFor(() => expect(lines.find(match)).toBeDefined()).then(() => lines.find(match)!);
  return { socket, lines, until, send: (message: unknown) => socket.write(`${typeof message === 'string' ? message : JSON.stringify(message)}\n`) };
}

test('it says hello, answers, refuses with a code, and a slow reply does not hold the next', async () => {
  const { mouth } = await host();
  let go!: () => void;
  mouth.gate = new Promise((resolve) => (go = resolve));
  const one = client();
  expect(await one.until((line) => line.event === 'hello')).toMatchObject({ pid: process.pid });
  one.send({ id: 1, cmd: 'speak', utterance: 'u', model: 'supertonic-3', voice: 'f1', language: 'es', text: 'hola' });
  one.send({ id: 2, cmd: 'models' });
  one.send('nonsense');
  one.send({ id: 3, cmd: 'nope' });
  one.send({ id: 4, cmd: 'leave', stream: 'x' });
  expect(await one.until((line) => line.id === 4)).toMatchObject({ ok: false, code: 'audio.unknownStream' });
  expect(await one.until((line) => line.id === 2)).toMatchObject({ ok: true });
  expect(await one.until((line) => line.id === 3)).toMatchObject({ ok: false, code: 'request.invalid' });
  expect(one.lines.some((line) => line.code === 'request.invalidJson')).toBe(true);
  expect(one.lines.some((line) => line.id === 1)).toBe(false);
  go();
  expect(await one.until((line) => line.id === 1)).toMatchObject({ ok: true, data: { made: true } });
  one.socket.destroy();
});

test('one host a folder; it exits when nobody is connected and on a stop request', async () => {
  const { deps, clock, exits } = await host();
  await expect(startAudioHost(deps)).rejects.toThrow(AudioHostBusy);
  const one = client();
  await one.until((line) => line.event === 'hello');
  await clock.advance(120_000);
  expect(exits).toEqual([]);
  one.send({ id: 1, cmd: 'stop' });
  expect(await one.until((line) => line.id === 1)).toMatchObject({ ok: true });
  await vi.waitFor(() => expect(exits).toEqual([0]));
  one.socket.destroy();
});

test('with no client it ends after the idle time', async () => {
  const { clock, exits } = await host();
  await clock.advance(60_000);
  expect(exits).toEqual([0]);
});
