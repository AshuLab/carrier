import { afterEach, expect, test, vi } from 'vitest';
import { settled } from '../../../../src/client/base/fake.ts';
import { preferencesStore } from '../../../../src/client/preferences/preferences.ts';
import { fakeAudio, model } from '../../../../src/client/audio/fake.ts';
import { lease } from '../../../../src/client/audio/lease.ts';
import { audioModels, callEar, callNeeds, callVoiceModel, dictationModel, downloaded } from '../../../../src/client/audio/models.ts';
import { decodeSound, encodeSound } from '../../../../src/client/audio/pcm.ts';
import { resampler } from './resample.ts';

afterEach(() => void vi.useRealTimers());

const preferences = () => {
  let kept: string | null = null;
  return preferencesStore({ getItem: () => kept, setItem: (_, value) => void (kept = value) });
};

test('it connects when something is asked, and leaves when nothing holds it', async () => {
  const { client, opened, answer } = fakeAudio();
  const release = client.hold();
  expect(opened).toHaveLength(0);
  const read = client.refresh();
  await answer('models', { models: [model('a', 'hears')] });
  await read;
  expect(client.state().models).toHaveLength(1);
  release();
  void client.refresh().catch(() => {});
  expect(opened).toHaveLength(2);
});

test('each notice goes to whom it is of, and a connection that drops fails every stream', async () => {
  const { client, up } = fakeAudio();
  client.hold();
  const heard: unknown[] = [];
  const lost: Error[] = [];
  const sounds: unknown[] = [];
  const stream = client.stream({ heard: (what) => heard.push(what), lost: (cause) => lost.push(cause) });
  const utterance = client.utterance((sound, rate) => sounds.push([sound, rate]));
  const asked = client.ask('listen', { stream: stream.name, model: 'a', language: null, how: 'call' });
  up().say({ event: 'heard', stream: stream.name, heard: { is: 'began' } });
  up().say({ event: 'heard', stream: 'another', heard: { is: 'nothing' } });
  up().say({ event: 'sound', utterance: utterance.name, sound: 'AAA=', rate: 24_000 });
  up().say({ event: 'models', models: [model('a', 'hears')] });
  expect([heard, sounds, client.state().models?.length]).toEqual([[{ is: 'began' }], [['AAA=', 24_000]], 1]);
  up().end('lost');
  await expect(asked).rejects.toThrow();
  expect([lost.length, client.state().lost !== undefined]).toEqual([1, true]);
});

test('a download keeps the connection, and ends when the model is on the disk', async () => {
  const { client, up, answer, opened } = fakeAudio();
  const done = downloaded(client, 'a', 'en');
  await answer('models', { models: [model('a', 'hears', 'absent')] });
  await answer('download');
  await answer('models', { models: [{ ...model('a', 'hears'), state: { is: 'downloading', part: 0.5 } }] });
  up().say({ event: 'models', models: [model('a', 'hears')] });
  await done;
  await settled();
  void client.refresh().catch(() => {});
  expect(opened).toHaveLength(2); // nothing held the first one any more
});

test('a model that is not of the core gives way to the first that serves', () => {
  const models = [model('first', 'hears', 'absent'), model('second', 'hears'), model('voice', 'speaks')];
  expect(dictationModel(models, undefined)?.id).toBe('second');
  expect(dictationModel(models, 'first')?.id).toBe('second');
  expect(dictationModel([models[0]!], 'first')).toBeUndefined();
  expect([callEar(models, 'fluidaudio.parakeet-ultra', 'es')?.id, callEar(models, 'second', 'es')?.id, callEar(models, 'second', 'ja')]).toEqual(['first', 'second', undefined]);
  expect(callVoiceModel(models, 'kokoro', 'en')?.id).toBe('voice');
});

test('the models of Settings are read, chosen and refused by their code', async () => {
  const { client, up, answer } = fakeAudio();
  const chosen = preferences();
  const models = audioModels(client, chosen);
  models.start();
  await answer('models', { models: [model('a', 'hears'), model('b', 'hears'), model('v', 'speaks')] });
  expect(models.chosen('es')).toEqual({ dictation: 'a', callEar: 'a', callVoice: 'v' });
  expect(chosen.state()['call.voiceModel']).toBe('kokoro'); // not rewritten by itself
  models.choose('dictation', 'b');
  expect(models.chosen('es').dictation).toBe('b');
  void models.remove('a');
  await settled();
  await up().refuse(up().take('deleteModel'), 'audio.modelInUse');
  expect(models.changes.state().problems.a).toMatchObject({ code: 'audio.modelInUse' });
  models.stop();
});

test('a lease lets the core go some minutes after its last use, or never', () => {
  vi.useFakeTimers();
  let minutes = 5;
  let held = 0;
  const one = lease({ hold: () => (held++, () => void held--) } as never, () => minutes);
  one.renew();
  one.renew();
  vi.advanceTimersByTime(4 * 60_000);
  expect(held).toBe(1);
  minutes = 3;
  one.arm();
  vi.advanceTimersByTime(0);
  expect(held).toBe(0);
  minutes = 0;
  one.renew();
  vi.advanceTimersByTime(24 * 3_600_000);
  expect(held).toBe(1);
});

test('sound goes as 16-bit samples, and a lower rate keeps the voice and drops what it cannot hold', () => {
  expect([...decodeSound(encodeSound(Float32Array.of(0, 0.5, -1, 2)))].map((one) => Math.round(one * 100) / 100)).toEqual([0, 0.5, -1, 1]);
  const loudest = (hertz: number) => {
    const resample = resampler(48_000, 16_000);
    const tone = Float32Array.from({ length: 48_000 }, (_, at) => Math.sin((2 * Math.PI * hertz * at) / 48_000));
    const out = [0, 1, 2, 3, 4, 5, 6, 7, 8, 9].flatMap((piece) => [...resample(tone.slice(piece * 4800, (piece + 1) * 4800))]);
    expect(Math.abs(out.length - 16_000)).toBeLessThan(100);
    return Math.max(...out.slice(1000, -1000).map(Math.abs));
  };
  expect(loudest(1000)).toBeCloseTo(1, 1);
  expect(loudest(12_000)).toBeLessThan(0.02);
});

test('what a call lacks is what its two models lack together', () => {
  const [ear, voice] = [model('ear', 'hears'), model('voice', 'speaks', 'absent')];
  const needs = (...models: (typeof ear)[]) => callNeeds(models, { ear: '', voice: '' }, 'es');
  expect(needs(ear, model('voice', 'speaks'))).toBeUndefined();
  expect(needs(ear, voice)).toEqual({ is: 'absent', bytes: 2_500_000, ids: ['voice'] });
  expect(needs(ear, { ...voice, state: { is: 'downloading', part: 0.5 } })).toEqual({ is: 'downloading', part: 0.75 });
  expect(needs(ear, { ...voice, state: { is: 'failed', error: 'no network', code: 'x', params: {} } } as typeof ear)).toEqual({ is: 'failed', error: 'no network', ids: ['voice'] });
});
