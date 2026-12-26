import { afterEach, expect, test, vi } from 'vitest';
import { openSpeaker } from './speaker.ts';

afterEach(() => {
  vi.useRealTimers();
  vi.unstubAllGlobals();
});

test('pieces play one after another, with the time each will have sounded, and a hush drops them', async () => {
  vi.useFakeTimers({ now: 1000 });
  const starts: number[] = [];
  const stop = vi.fn();
  vi.stubGlobal('AudioContext', class {
    currentTime = 2;
    outputLatency = 0.1;
    createGain = () => ({ gain: { value: 1 }, connect: () => {} });
    createBuffer = (_: number, length: number, rate: number) => ({ duration: length / rate, getChannelData: () => new Float32Array(length) });
    createBufferSource = () => ({ connect: () => {}, start: (at: number) => starts.push(at), stop, onended: null });
    resume = async () => {};
    close = async () => {};
  });
  const speaker = await openSpeaker(undefined);
  speaker.play(new Float32Array(24_000), 24_000);
  speaker.play(new Float32Array(12_000), 24_000);
  expect(starts).toEqual([2, 3]);
  expect([speaker.soundingSince(), Math.round(speaker.endsAt())]).toEqual([1100, 2600]);
  speaker.hush();
  expect([stop.mock.calls.length, speaker.soundingSince()]).toEqual([2, undefined]);
});
