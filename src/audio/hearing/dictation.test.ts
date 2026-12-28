import { expect, test } from 'vitest';
import { HEARING_RATE, type TimedWord } from '../engines/engine.ts';
import { FakeEar } from '../fake.ts';
import type { Heard } from '../replies.ts';
import { chunkPolicy, type Pass } from './chunk-policy.ts';
import { dictation } from './dictation.ts';

// The tests of the Mac's `ChunkedPartialsTests.swift`, on the same numbers.

const rate = HEARING_RATE;
const speech = (seconds: number) => new Float32Array(Math.floor(seconds * rate)).fill(0.1);
const silence = (seconds: number) => new Float32Array(Math.floor(seconds * rate));
/** Words `w0`, `w1`... one a second, each lasting 0.8 s. */
const words = (count: number): TimedWord[] => Array.from({ length: count }, (_, at) => ({ text: `w${at}`, start: at, end: at + 0.8 }));
const named = (count: number) => words(count).map((word) => word.text);
const settledTurns = () => new Promise((resolve) => setImmediate(resolve));

test('no pass is asked while the segment has less than 300 ms of speech', () => {
  const policy = chunkPolicy(true);
  policy.add(silence(2));
  expect(policy.nextPass()).toBeUndefined();
  policy.add(speech(0.29));
  expect(policy.nextPass()).toBeUndefined();
  policy.add(speech(0.02));
  expect(policy.nextPass()!.samples.length).toBeGreaterThanOrEqual(4800);
});

test('a voice under the level is given to the model whole, whatever was settled before', () => {
  const policy = chunkPolicy(true);
  let given = 0;
  const run = () => {
    for (let pass = policy.nextPass(); pass; pass = policy.nextPass()) {
      given += pass.samples.length;
      policy.finish(pass, words(1));
    }
  };
  policy.add(speech(0.5));
  policy.add(silence(0.2));
  run();
  for (let second = 0; second < 40; second++) {
    policy.add(new Float32Array(rate).fill(0.001));
    run();
  }
  policy.end();
  run();
  expect(given).toBe(40.7 * rate);
});

test('a segment of 12 s with no pause settles what two passes agree on minus the last two words, and cuts in the middle of the gap', () => {
  const policy = chunkPolicy(true);
  for (let second = 1; second <= 11; second++) {
    policy.add(speech(1));
    policy.finish(policy.nextPass()!, words(second - 1));
    expect(policy.settled).toEqual([]);
  }
  policy.add(speech(1));
  const pass = policy.nextPass()!;
  expect(pass.samples.length).toBe(192_000);
  policy.finish(pass, words(11));
  expect(policy.settled).toEqual(named(8));
  expect(policy.text).toBe(named(11).join(' '));
  policy.add(speech(1));
  expect(policy.nextPass()!.samples.length).toBe(192_000 + 16_000 - 126_400);
});

test('a segment is closed at 15 s whatever the passes say', () => {
  const policy = chunkPolicy(true);
  for (let second = 1; second <= 14; second++) {
    policy.add(speech(1));
    policy.finish(policy.nextPass()!, words(second % 2));
  }
  expect(policy.settled).toEqual([]);
  policy.add(speech(1));
  const closing = policy.nextPass()!;
  expect([closing.kind, closing.samples.length]).toEqual(['closing', 15 * rate]);
  policy.finish(closing, words(3));
  expect(policy.settled).toEqual(named(3));
  policy.add(speech(1));
  expect(policy.nextPass()!.samples.length).toBe(rate);
});

test('a model at the end stops listening after two minutes and gets those two minutes', () => {
  const policy = chunkPolicy(false);
  for (let second = 0; second < 150; second++) policy.add(speech(1));
  const pass = policy.nextPass()!;
  expect([pass.kind, pass.samples.length]).toEqual(['final', 120 * rate]);
});

test('a segment of less than 300 ms is padded so the model never gets less', () => {
  const policy = chunkPolicy(true);
  policy.add(speech(0.1));
  policy.end();
  expect(policy.nextPass()!.samples.length).toBe(4800);
});

test.each([1, 2, 3, 4, 5, 6, 7, 8])('a settled word is never lost whatever the passes say (seed %i)', (seed) => {
  let state = seed;
  const random = () => (state = (state * 48_271) % 2_147_483_647) / 2_147_483_647;
  const policy = chunkPolicy(true);
  let settled: string[] = [];
  const pending: Pass[] = [];
  const check = () => {
    expect(policy.settled.slice(0, settled.length)).toEqual(settled);
    settled = [...policy.settled];
    expect(policy.text.startsWith(settled.join(' '))).toBe(true);
  };
  for (let step = 0; step < 300; step++) {
    const seconds = 0.02 + random() * 1.38;
    policy.add(random() < 0.5 ? speech(seconds) : silence(seconds * 0.4));
    check();
    const next = policy.nextPass();
    if (next) pending.push(next);
    if (pending.length > 0 && random() < 0.33) {
      const pass = pending.shift()!;
      const flip = random() < 0.5;
      policy.finish(pass, words(Math.floor(random() * (pass.samples.length / rate + 1))).map((word) => (flip ? { ...word, text: `x${step}${word.text}` } : word)));
      check();
    }
  }
  policy.end();
  const last = policy.nextPass();
  for (const pass of [...pending, ...(last ? [last] : [])]) policy.finish(pass, words(2));
  check();
});

const run = (ear: FakeEar, partial: 'chunked' | 'atTheEnd' = 'chunked') => {
  const heard: Heard[] = [];
  return { heard, stream: dictation({ ear: Promise.resolve(ear), language: null, partial, tell: (event) => heard.push(event) }) };
};

test('the events say which words are settled and which are still forming', async () => {
  const { heard, stream } = run(new FakeEar());
  stream.hear(speech(1));
  await settledTurns();
  expect(heard.at(-1)).toEqual({ is: 'partial', firm: '', tentative: 'hola mundo' });
  stream.hear(silence(0.2));
  await settledTurns();
  expect(heard.at(-1)).toEqual({ is: 'partial', firm: 'hola mundo', tentative: '' });
  stream.hear(speech(1.1));
  await settledTurns();
  expect(heard.at(-1)).toEqual({ is: 'partial', firm: 'hola mundo ', tentative: 'hola mundo' });
});

test('no sound ends in an empty final and the model is never asked', async () => {
  for (const partial of ['chunked', 'atTheEnd'] as const) {
    const ear = new FakeEar();
    const { heard, stream } = run(ear, partial);
    stream.finish();
    await settledTurns();
    expect(heard).toEqual([{ is: 'final', text: '' }, { is: 'ended' }]);
    expect(ear.passes).toEqual([]);
  }
});

test('passes never run at once, and what arrives before the model waits for it', async () => {
  const ear = new FakeEar();
  let loaded!: (ear: FakeEar) => void;
  const heard: Heard[] = [];
  const stream = dictation({ ear: new Promise<FakeEar>((resolve) => (loaded = resolve)), language: null, partial: 'chunked', tell: (event) => heard.push(event) });
  for (let at = 0; at < 50; at++) stream.hear(speech(0.1));
  stream.finish();
  expect(ear.passes).toEqual([]);
  loaded(ear);
  await settledTurns();
  expect(ear.mostAtOnce).toBe(1);
  expect(ear.passes.length).toBeLessThan(5);
  expect(heard.at(-1)).toEqual({ is: 'ended' });
});

test('a failure of the model is a failure, and leaving says nothing more', async () => {
  const broken = new FakeEar();
  broken.failing = true;
  const failed = run(broken, 'atTheEnd');
  failed.stream.hear(speech(1));
  failed.stream.finish();
  await settledTurns();
  expect(failed.heard).toEqual([{ is: 'failed', code: 'audio.stopped', error: 'The speech model stopped: it failed while hearing', params: { detail: 'it failed while hearing' } }]);

  const left = run(new FakeEar());
  left.stream.hear(speech(1.2));
  left.stream.leave();
  await settledTurns();
  expect(left.heard).toEqual([]);
});

test('a model that never answers fails the stream once 120 s of sound wait for it', () => {
  const heard: Heard[] = [];
  const stream = dictation({ ear: new Promise<never>(() => {}), language: null, partial: 'chunked', tell: (event) => heard.push(event) });
  for (let second = 0; second < 150; second++) stream.hear(speech(1));
  expect(heard).toEqual([{ is: 'failed', code: 'audio.stopped', error: 'The speech model stopped: it cannot keep up with the sound', params: { detail: 'it cannot keep up with the sound' } }]);
});
