import { afterEach, beforeEach, expect, test, vi } from 'vitest';
import { settled } from '../../../../src/client/base/fake.ts';
import { preferencesStore } from '../../../../src/client/preferences/preferences.ts';
import type { DevicesNow } from '../../../../src/client/audio/devices.ts';
import { deviceList } from './device-list.ts';
import { deviceTest, levelOf } from './device-test.ts';
import { fakeDevices } from '../../../../src/client/audio/fake.ts';
import { toneSamples } from './tones.ts';

beforeEach(() => void vi.useFakeTimers({ now: 0 }));
afterEach(() => void vi.useRealTimers());
function preferences() {
  let kept: string | null = null;
  return preferencesStore({ getItem: () => kept, setItem: (_, value) => void (kept = value) });
}

test('a device is picked for both uses or for one, and one that is gone leaves the system\'s', async () => {
  const chosen = preferences();
  let now: DevicesNow = { input: [{ id: 'a', name: 'Built-in' }, { id: 'b', name: 'USB' }], output: [], system: { input: 'Built-in' } };
  let changed = () => {};
  const list = deviceList({ hardware: { read: async () => now, watch: (tell) => void (changed = tell) }, preferences: chosen });
  await list.start();
  expect(list.row('input', 'call')).toEqual({ devices: now.input, picked: undefined, isMissing: false, system: 'Built-in' });
  list.pick('input', 'call', { id: 'b', name: 'USB' });
  expect(list.row('input', 'dictation').picked).toEqual({ id: 'b', name: 'USB' });
  chosen.set('audio.shared', false);
  list.pick('input', 'dictation', undefined);
  expect([list.row('input', 'dictation').picked, list.row('input', 'call').picked?.id]).toEqual([undefined, 'b']);
  now = { ...now, input: [now.input[0]!] };
  changed();
  await settled();
  expect(list.row('input', 'call')).toMatchObject({ picked: { name: 'USB' }, isMissing: true });
});

test('the test of a microphone shows its level until it stops, another is picked, it is lost or it fails', async () => {
  const chosen = preferences();
  const devices = fakeDevices();
  let isBusy = true;
  const opened = vi.fn();
  const tried = deviceTest({ ...devices, preferences: chosen, isBusy: () => isBusy, opened });
  tried.start('call');
  expect(tried.state().use).toBeUndefined();
  isBusy = false;
  tried.start('call');
  await settled();
  devices.hear(100, 0.05);
  expect([tried.state().use, tried.state().level > 0.5, opened.mock.calls.length]).toEqual(['call', true, 1]);
  chosen.set('notify.sound', false);
  expect(tried.state().use).toBe('call');
  chosen.set('audio.input', 'b\nUSB');
  await settled();
  devices.hear(100, 0.05);
  expect([tried.state(), devices.done]).toEqual([{ use: undefined, level: 0, failure: undefined }, ['microphone']]);

  const blocked = deviceTest({ ...devices, microphone: async () => Promise.reject(new Error('blocked')), preferences: chosen, isBusy: () => false, opened });
  blocked.start('dictation');
  await settled();
  expect(blocked.state()).toMatchObject({ use: undefined, failure: { use: 'dictation', cause: { message: 'blocked' } } });
});

test('a sound is heard whole, in its volume, and the speaker is let go', async () => {
  const devices = fakeDevices();
  await deviceTest({ ...devices, preferences: preferences(), isBusy: () => false, opened: () => {} }).play('dictation');
  vi.runAllTimers();
  expect([devices.played, devices.done]).toEqual([[43_200], ['speaker']]);
  for (const name of ['Tink', 'Pop', 'Glass'] as const) {
    const [loud, soft] = [toneSamples(name, 1), toneSamples(name, 0.5)].map((samples) => Math.max(...samples.map(Math.abs))) as [number, number];
    expect(loud).toBeLessThanOrEqual(1);
    expect(soft).toBeCloseTo(loud / 2, 3);
    expect(Math.abs(toneSamples(name, 1).at(-1)!)).toBeLessThan(0.01);
  }
  expect([levelOf(new Float32Array(10)), levelOf(new Float32Array(10).fill(1))]).toEqual([0, 1]);
});
