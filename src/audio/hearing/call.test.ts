import { expect, test } from 'vitest';
import { BLOCK, HEARING_RATE } from '../engines/engine.ts';
import { fakeDetector, FakeEar } from '../fake.ts';
import type { Heard } from '../replies.ts';
import { call } from './call.ts';

const speech = (seconds: number) => new Float32Array(Math.floor(seconds * HEARING_RATE)).fill(0.1);
const silence = (seconds: number) => new Float32Array(Math.floor(seconds * HEARING_RATE));
const settled = () => new Promise((resolve) => setImmediate(resolve));

const run = (ear = new FakeEar()) => {
  const heard: Heard[] = [];
  return { ear, heard, stream: call({ ear: Promise.resolve(ear), detector: fakeDetector(), language: 'es', tell: (event) => heard.push(event) }) };
};
const said: Heard = { is: 'said', text: 'hola mundo' };

test('half a second of silence ends a turn, whatever the size of the pieces that arrive', async () => {
  const { ear, heard, stream } = run();
  const sound = Float32Array.from([...silence(1), ...speech(1), ...silence(0.4)]);
  for (let at = 0; at < sound.length; at += 700) stream.hear(sound.subarray(at, at + 700));
  await settled();
  expect(heard).toEqual([{ is: 'began' }]);
  stream.hear(silence(0.2));
  await settled();
  expect(heard).toEqual([{ is: 'began' }, said]);
  // the second of speech, the half second before it and the silence that ended it
  expect(ear.passes[0]! / HEARING_RATE).toBeCloseTo(2, 0);
  expect(ear.passes[0]! % BLOCK).toBe(0);
});

test('talking comes only while followed, from half a second of voice', async () => {
  const { heard, stream } = run();
  stream.hear(speech(1));
  await settled();
  expect(heard).toEqual([{ is: 'began' }]);
  stream.follow(true);
  stream.hear(speech(0.3));
  await settled();
  expect(heard.at(-1)).toEqual({ is: 'talking', text: 'hola mundo' });
});

test('empty text is nothing', async () => {
  const ear = new FakeEar();
  ear.words = [];
  const { heard, stream } = run(ear);
  stream.hear(speech(0.1));
  stream.hear(silence(0.6));
  await settled();
  expect(heard).toEqual([{ is: 'began' }, { is: 'nothing' }]);
});

test('a turn is at most 60 s', async () => {
  const { ear, stream } = run();
  stream.hear(speech(61));
  await settled();
  expect(ear.passes).toHaveLength(1);
  expect(ear.passes[0]! / HEARING_RATE).toBeCloseTo(60, 0);
});

test('forget drops the open turn and the one being read', async () => {
  const { heard, stream } = run();
  stream.hear(speech(1));
  stream.hear(silence(0.6));
  stream.hear(speech(1));
  stream.forget();
  stream.hear(silence(1));
  await settled();
  expect(heard).toEqual([{ is: 'began' }, { is: 'began' }]);
});

test('finish says the open turn and ends; leave says nothing', async () => {
  const finished = run();
  finished.stream.hear(speech(1));
  finished.stream.finish();
  await settled();
  expect(finished.heard).toEqual([{ is: 'began' }, said, { is: 'ended' }]);

  const left = run();
  left.stream.hear(speech(1));
  left.stream.hear(silence(0.6));
  left.stream.leave();
  await settled();
  expect(left.heard).toEqual([{ is: 'began' }]);
});
