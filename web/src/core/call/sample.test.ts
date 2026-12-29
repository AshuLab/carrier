import { afterEach, beforeEach, expect, test, vi } from 'vitest';
import { fakeAudio, fakeDevices } from '../../../../src/client/audio/fake.ts';
import { preferencesStore } from '../../../../src/client/preferences/preferences.ts';
import { voiceSample } from './sample.ts';

beforeEach(() => void vi.useFakeTimers({ now: 0 }));
afterEach(() => void vi.useRealTimers());

function parts() {
  const audio = fakeAudio();
  const devices = fakeDevices();
  const sample = voiceSample({ client: audio.client, speaker: devices.speaker, preferences: preferencesStore({ getItem: () => null, setItem: () => {} }) });
  return { ...audio, ...devices, sample };
}
const ana = { model: 'm', voice: { id: 'f1', name: 'Ana' }, language: 'en' as const };
const spoken = ({ up }: Pick<ReturnType<typeof parts>, 'up'>) => up().sent.find(({ cmd }) => cmd === 'speak');
const until = (check: () => void) => vi.waitFor(check);

test('a voice says its phrase, and goes quiet when it ends', async () => {
  const { sample, up, played, done } = parts();
  const playing = sample.play(ana);
  await until(() => expect(spoken({ up })).toMatchObject({ voice: 'f1', language: 'en', text: expect.stringContaining('Ana') }));
  expect(sample.state()).toMatchObject({ voice: 'f1', isSounding: false });
  const { utterance } = spoken({ up }) as unknown as { utterance: string };
  up().say({ event: 'sound', utterance, sound: 'AAA=', rate: 24_000 });
  expect([sample.state().isSounding, played.length]).toEqual([true, 1]);
  await up().reply(up().take('speak'), {});
  await playing;
  vi.advanceTimersByTime(99);
  expect([sample.state().voice, done]).toEqual([undefined, ['speaker']]);
});

test('asked again it stops, and what fails is said', async () => {
  const { sample, up, done } = parts();
  void sample.play(ana);
  await until(() => expect(spoken({ up })).toBeDefined());
  up().take('speak');
  await sample.play(ana);
  expect([sample.state().voice, done]).toEqual([undefined, ['speaker']]);
  const next = sample.play({ ...ana, voice: { id: 'm1', name: 'Leo' } });
  await until(() => expect(spoken({ up })).toMatchObject({ voice: 'm1' }));
  up().end('lost');
  await next;
  expect(sample.state()).toMatchObject({ voice: undefined, problem: expect.any(Error) });
});
