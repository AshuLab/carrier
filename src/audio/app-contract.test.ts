import { mkdtempSync, readFileSync, rmSync, writeFileSync } from 'node:fs';
import { tmpdir } from 'node:os';
import { join } from 'node:path';
import { expect, test } from 'vitest';
import { catalog, speechDetector } from './models/catalog.ts';
import { diskModelStore } from './models/disk-store.ts';
import type { ModelState } from './models/model.ts';
import { decodeSound, encodeSound } from './pcm.ts';
import type { AudioNotice, AudioReplies } from './replies.ts';
import { audioRequest, type AudioRequest } from './requests.ts';

// The contract with the macOS app, which speaks to the audio core and keeps the list of its models in Swift (`CarrierCore/Audio`).
// `AudioContractTests.swift` reads this file and fails when its own shapes differ. UPDATE_FIXTURES=1 rewrites it.
const fixture = new URL('../../apple/Tests/Fixtures/audio-contract.json', import.meta.url);

test('the fixture of the macOS app is what the core says and takes', () => {
  const folder = mkdtempSync(join(tmpdir(), 'carrier-audio-contract-'));
  try {
    const store = diskModelStore({ models: catalog, detector: speechDetector, folder, inUse: () => false });
    const models = { models: store.list() } satisfies AudioReplies['models'];
    store.close();
    const states: ModelState[] = [
      { is: 'absent' },
      { is: 'downloading', part: 0.25 },
      { is: 'failed', error: 'There is not enough space on the disk', code: 'audio.noSpace', params: {} },
      { is: 'ready' },
    ];
    const heard = [
      { is: 'partial', firm: 'one ', tentative: 'two' },
      { is: 'final', text: 'one two' },
      { is: 'ended' },
      { is: 'began' },
      { is: 'talking', text: 'one' },
      { is: 'nothing' },
      { is: 'said', text: 'one two' },
      { is: 'failed', error: 'The speech model stopped: it failed while hearing', code: 'audio.stopped', params: { detail: 'it failed while hearing' } },
    ] as const;
    const samples = [0, 0.25, -0.25, 1, -1];
    const notices: AudioNotice[] = [
      { event: 'models', models: states.map((state) => ({ ...models.models[0]!, state })) },
      ...heard.map((one): AudioNotice => ({ event: 'heard', stream: 's', heard: one })),
      { event: 'sound', utterance: 'u', sound: encodeSound(Float32Array.from(samples)), rate: 44_100 },
    ];
    const requests: AudioRequest[] = [
      { id: 1, cmd: 'models' },
      { id: 2, cmd: 'download', model: 'parakeet-ultra' },
      { id: 3, cmd: 'cancelDownload', model: 'parakeet-ultra' },
      { id: 4, cmd: 'deleteModel', model: 'parakeet-ultra' },
      { id: 5, cmd: 'prepare', model: 'parakeet-ultra' },
      { id: 6, cmd: 'listen', stream: 's', model: 'parakeet-ultra', language: null, how: 'dictation' },
      { id: 7, cmd: 'listen', stream: 's', model: 'parakeet-ultra', language: 'es', how: 'call' },
      { id: 8, cmd: 'hear', stream: 's', sound: encodeSound(Float32Array.from(samples)) },
      { id: 9, cmd: 'follow', stream: 's', on: true },
      { id: 10, cmd: 'forget', stream: 's' },
      { id: 11, cmd: 'finish', stream: 's' },
      { id: 12, cmd: 'leave', stream: 's' },
      { id: 13, cmd: 'speak', utterance: 'u', model: 'supertonic-3', voice: 'f1', language: 'es', text: 'Hola.' },
      { id: 14, cmd: 'hush', utterance: 'u' },
    ];
    for (const request of requests) expect(audioRequest.parse(request)).toEqual(request);
    const decoded = [...decodeSound(encodeSound(Float32Array.from(samples)))];
    const json = `${JSON.stringify({ models, notices, requests, samples, decoded }, null, 2)}\n`;
    if (process.env.UPDATE_FIXTURES === '1') writeFileSync(fixture, json);
    expect(readFileSync(fixture, 'utf8')).toBe(json);
  } finally {
    rmSync(folder, { recursive: true, force: true });
  }
});
