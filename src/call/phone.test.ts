import { afterEach, expect, test, vi } from 'vitest';
import { encodeSound } from '../audio/pcm.ts';
import { phoneAudio } from './phone.ts';
import type { CallNotice } from './requests.ts';

afterEach(() => void vi.useRealTimers());

test('what sounds on the phone is reckoned from what it was given, and ends when it is hushed', async () => {
  vi.useFakeTimers({ now: 1000 });
  const told: CallNotice[] = [];
  const speaker = await phoneAudio((notice) => told.push(notice)).speaker(undefined);
  expect(speaker.soundingSince()).toBeUndefined();
  speaker.play(new Float32Array(500), 1000);
  speaker.play(new Float32Array(500), 1000);
  expect([speaker.soundingSince(), speaker.endsAt()]).toEqual([1000, 2000]);
  vi.advanceTimersByTime(1000);
  expect(speaker.soundingSince()).toBeUndefined();
  speaker.play(new Float32Array(500), 1000);
  expect(speaker.soundingSince()).toBe(2000);
  speaker.hush();
  expect(speaker.soundingSince()).toBeUndefined();
  expect(told.map(({ event }) => event)).toEqual(['sound', 'sound', 'sound', 'hush']);
});

test('what the phone hears reaches the call while its microphone is open', async () => {
  const phone = phoneAudio(() => {});
  const heard: number[] = [];
  const sound = encodeSound(new Float32Array(160));
  phone.hear(sound);
  const microphone = await phone.microphone(undefined, { sound: (samples) => heard.push(samples.length), lost: () => {} });
  phone.hear(sound);
  microphone.close();
  phone.hear(sound);
  expect(heard).toEqual([160]);
});
