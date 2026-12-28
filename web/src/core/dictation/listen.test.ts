import { expect, test, vi } from 'vitest';
import { fakeAudio, fakeDevices, model } from '../../../../src/client/audio/fake.ts';
import { settled } from '../../../../src/client/base/fake.ts';
import { preferencesStore } from '../../../../src/client/preferences/preferences.ts';
import { speechRecognizer } from './listen.ts';

function listening() {
  const audio = fakeAudio();
  const devices = fakeDevices();
  const recognizer = speechRecognizer({ client: audio.client, microphone: devices.microphone, preferences: preferencesStore({ getItem: () => null, setItem: () => {} }), locale: 'es-AR' });
  const on = { heard: vi.fn(), sound: vi.fn(), loud: vi.fn(), ready: vi.fn(), text: vi.fn(), ended: vi.fn(), failed: vi.fn() };
  return { ...audio, devices, recognizer, on };
}

test('what is heard before the model is known is sent after asking to listen', async () => {
  const { recognizer, on, devices, up, answer } = listening();
  const one = recognizer.listen(on);
  await settled();
  devices.hear();
  await answer('models', { models: [model('ears', 'hears')] });
  const listen = up().take('listen');
  expect(listen).toMatchObject({ model: 'ears', language: null, how: 'dictation' });
  expect(up().take('hear').stream).toBe(listen.stream);
  await up().reply(listen, undefined);
  expect([one.model(), on.ready.mock.calls.length, on.heard.mock.lastCall]).toEqual(['ears', 1, [0.1]]);

  up().say({ event: 'heard', stream: listen.stream, heard: { is: 'partial', firm: 'hola ', tentative: 'mun' } });
  one.stop();
  await settled();
  up().take('finish');
  up().say({ event: 'heard', stream: listen.stream, heard: { is: 'final', text: 'hola mundo' } });
  up().say({ event: 'heard', stream: listen.stream, heard: { is: 'ended' } });
  one.cancel();
  expect([on.text.mock.calls, on.ended.mock.calls.length, devices.done]).toEqual([[[{ firm: 'hola ', tentative: 'mun' }], [{ final: 'hola mundo' }]], 1, ['microphone']]);
  expect(up().sent.some(({ cmd }) => cmd === 'leave')).toBe(false);
});

test('with no model downloaded it fails and says so, and the box knows from then on', async () => {
  const { recognizer, on, answer } = listening();
  expect(recognizer.noModel()).toBe(false);
  recognizer.listen(on);
  await answer('models', { models: [model('ears', 'hears', 'absent')] });
  await settled();
  expect([on.failed.mock.lastCall?.[0].message, recognizer.noModel()]).toEqual(['No hay ningún modelo de voz disponible', true]);
});

test('the model is loaded before it is asked for, and let go after the minutes chosen', async () => {
  vi.useFakeTimers();
  const { recognizer, answer, up, client, opened } = listening();
  recognizer.start();
  await answer('models', { models: [model('ears', 'hears')] });
  await answer('prepare');
  vi.advanceTimersByTime(15 * 60_000);
  void client.refresh().catch(() => {});
  expect(opened).toHaveLength(2);
  expect(up().sent.map(({ cmd }) => cmd)).toEqual(['models']);
  vi.useRealTimers();
});
