import { expect, test, vi } from 'vitest';
import { fakeAudio, fakeDevices, model } from '../audio/fake.ts';
import { settled } from '../base/fake.ts';
import { preferencesStore } from '../preferences/preferences.ts';
import { speechEngine } from './audio-engine.ts';

const models = [model('ears', 'hears'), model('voice', 'speaks')];

async function opening() {
  const audio = fakeAudio();
  const devices = fakeDevices();
  const engine = speechEngine({ client: audio.client, microphone: devices.microphone, speaker: devices.speaker, preferences: preferencesStore({ getItem: () => null, setItem: () => {} }), locale: 'en' });
  const heard = { began: vi.fn(), talking: vi.fn(), nothing: vi.fn(), said: vi.fn(), failed: vi.fn() };
  const opened = engine.open({ language: 'es', voice: 'm1' }, heard);
  await audio.answer('models', { models });
  await audio.answer('models', { models });
  await audio.answer('models', { models });
  await settled();
  const listen = audio.up().take('listen');
  await audio.up().reply(listen, undefined);
  return { ...audio, devices, engine, heard, call: await opened, stream: listen.stream as string, listen };
}

test('a call hears turns, with a murmur as nothing, and follows the person only over the voice', async () => {
  const { up, devices, heard, call, stream, listen } = await opening();
  expect(listen).toMatchObject({ model: 'ears', language: 'es', how: 'call' });
  devices.hear();
  expect(up().sent.map(({ cmd }) => cmd)).toEqual(['hear']);
  up().say({ event: 'heard', stream, heard: { is: 'said', text: 'mmm' } });
  up().say({ event: 'heard', stream, heard: { is: 'said', text: 'hola' } });
  expect([heard.nothing.mock.calls.length, heard.said.mock.calls]).toEqual([1, [['hola']]]);

  const began = vi.fn();
  const said = call.say('Buenas.', began);
  const speak = up().take('speak');
  expect(speak).toMatchObject({ model: 'voice', voice: 'm1', language: 'es', text: 'Buenas.' });
  devices.hear();
  expect(up().take('follow')).toMatchObject({ on: true });
  up().say({ event: 'sound', utterance: speak.utterance, sound: 'AAAAAA==', rate: 24_000 });
  up().say({ event: 'sound', utterance: speak.utterance, sound: 'AAA=', rate: 24_000 });
  await up().reply(speak, { made: true });
  expect([await said, began.mock.calls.length, devices.played]).toEqual([99, 1, [2, 1]]);

  devices.silence();
  devices.hear();
  expect(up().take('follow')).toMatchObject({ on: false });
});

test('a hushed sentence sounds no more, a muted call hears nothing, and closing lets everything go', async () => {
  const { up, devices, heard, call, stream } = await opening();
  const said = call.say('Buenas.', () => {});
  const speak = up().take('speak');
  call.hush();
  expect(up().take('hush').utterance).toBe(speak.utterance);
  up().say({ event: 'sound', utterance: speak.utterance, sound: 'AAA=', rate: 24_000 });
  await up().reply(speak, { made: false });
  await said;
  expect(devices.played).toEqual([]);

  call.mute(true);
  up().take('forget');
  up().sent.length = 0;
  devices.hear();
  up().say({ event: 'heard', stream, heard: { is: 'began' } });
  expect([up().sent, heard.began.mock.calls]).toEqual([[], []]);
  call.close();
  expect([up().take('leave').stream, devices.done]).toEqual([stream, ['microphone', 'speaker']]);
});

test('what a call still lacks is told model by model', async () => {
  const { client, engine, answer } = await opening();
  client.hold();
  const missing = engine.missing('es');
  await answer('models', { models: [model('ears', 'hears', 'absent'), model('voice', 'speaks')] });
  const { name, bytes } = model('ears', 'hears');
  expect(await missing).toEqual([{ name, does: 'hears', bytes }]);
});

test('a call that waits for its models tells how much of them is on the disk', async () => {
  const { client, engine, answer } = await opening();
  client.hold();
  const downloading = vi.fn();
  void engine.ready('es', downloading).catch(() => {});
  const half = { ...model('ears', 'hears'), state: { is: 'downloading' as const, part: 0.5 } };
  await answer('models', { models: [half, { ...model('voice', 'speaks'), bytes: half.bytes }] });
  expect(downloading).toHaveBeenLastCalledWith(0.75);
});
