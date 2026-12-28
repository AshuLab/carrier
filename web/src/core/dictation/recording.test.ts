import { afterEach, beforeEach, expect, test, vi } from 'vitest';
import type { AskMachine } from '../../connection/machine.ts';
import { fakeDevices } from '../../../../src/client/audio/fake.ts';
import { encodeSound } from '../../../../src/client/audio/pcm.ts';
import { settled } from '../../../../src/client/base/fake.ts';
import { preferencesStore } from '../../../../src/client/preferences/preferences.ts';
import { ANYWHERE, dictation } from './dictation.ts';
import { recordingPlayer, sendRecording } from './recording.ts';
import type { Listen } from './session.ts';
import { dictationSounds } from './sounds.ts';

beforeEach(() => void vi.useFakeTimers({ now: 0 }));
afterEach(() => void vi.useRealTimers());

const ID = '0b4f6c7e-1111-4222-8333-444455556666';
/** The machine, which has a recording of so many seconds. */
function machine(seconds = 0) {
  const asked: [string, Record<string, unknown>][] = [];
  const replies: Record<string, (fields: { from: number }) => unknown> = {
    recordDictation: () => ({ dictationId: ID }),
    dictations: () => ({ entries: [], counts: [], audio: { files: 0, bytes: 0 } }),
    dictationAudio: ({ from }) => ({ bytes: seconds * 32_000, sound: encodeSound(new Float32Array(Math.min(16_000, seconds * 16_000 - from / 2))) }),
  };
  const ask = (async (cmd: string, fields: { from: number }) => (asked.push([cmd, fields]), replies[cmd]?.(fields) ?? {})) as unknown as AskMachine;
  return { ask, asked, named: (cmd: string) => asked.filter(([one]) => one === cmd).map(([, fields]) => fields) };
}
function setUp() {
  let kept: string | null = null;
  const preferences = preferencesStore({ getItem: () => kept, setItem: (_, value) => void (kept = value) });
  let on!: Parameters<Listen>[0];
  const listen: Listen = (told) => ((on = told), { stop: () => {}, cancel: () => {}, model: () => 'voz' });
  const computer = machine();
  const deliver = vi.fn(async (_text: string) => 'pasted' as const);
  const devices = fakeDevices();
  const one = dictation({ ask: computer.ask, preferences, deliver, recognizer: { listen, noModel: () => false, subscribe: () => () => {}, start: () => {} } });
  const sounds = dictationSounds({ session: one.session!, preferences, speaker: devices.speaker, owner: ANYWHERE });
  return { ...computer, preferences, deliver, devices, one, sounds, on: () => on };
}

test('the recording of a dictation in any app goes to the machine when the person keeps it, and the text is seen and pasted', async () => {
  const { one, on, preferences, named, deliver } = setUp();
  const dictate = async () => {
    one.toggleAnywhere();
    on().heard(1);
    on().sound('AQI=');
    on().ready();
    on().text({ firm: 'ho', tentative: 'la' });
    on().sound('AwQ=');
    expect(one.anywhere.state()).toEqual({ text: 'hola', tentative: { from: 2, to: 4 } });
    one.toggleAnywhere();
    on().text({ final: 'hola' });
    on().ended();
    await settled();
  };
  await dictate();
  expect(named('addDictationAudio')).toEqual([]);
  preferences.set('dictation.history.keepAudio', true);
  await dictate();
  expect(named('addDictationAudio')).toEqual([{ dictationId: ID, sound: ['AQI=', 'AwQ='] }]);
  expect([one.anywhere.state(), deliver.mock.calls.length]).toEqual([{ text: 'hola', tentative: undefined, delivered: 'pasted' }, 2]);
  preferences.set('dictation.history.keepText', false);
  await dictate();
  expect(named('addDictationAudio')).toHaveLength(1);
});

test('it sounds when it begins to listen and when it stops, not when it is cancelled, is in a box or the person turned it off', async () => {
  const { one, on, preferences, devices } = setUp();
  const lengths = { Tink: 12_000, Pop: 7200, Glass: 43_200 };
  one.toggleAnywhere();
  on().heard(1);
  on().ready();
  await settled();
  expect(devices.played).toEqual([lengths.Tink]);
  one.toggleAnywhere();
  on().ended();
  await settled();
  expect(devices.played).toEqual([lengths.Tink, lengths.Pop]);

  preferences.set('dictation.sound.start', 'Glass');
  one.toggleAnywhere();
  on().heard(1);
  one.session!.cancel();
  await settled();
  expect(devices.played.slice(2)).toEqual([lengths.Glass]);
  one.dictate({ owner: 'box', text: () => '', caret: () => 0, put: () => {} });
  on().heard(1);
  one.session!.cancel();
  preferences.set('dictation.sound.volume', 0);
  one.toggleAnywhere();
  on().heard(1);
  await settled();
  expect(devices.played).toHaveLength(3);
});

test('the old recordings go a moment after the page opens, once a day and when the limit changes', async () => {
  const { one, preferences, named } = setUp();
  one.start();
  expect(named('deleteDictationAudio')).toEqual([]);
  vi.advanceTimersByTime(10_000);
  preferences.set('notify.sound', false);
  preferences.set('dictation.history.deleteAudioAfter', 7);
  vi.advanceTimersByTime(86_400_000);
  preferences.set('dictation.history.deleteAudioAfter', 0);
  await one.deleteAllAudio();
  expect(named('deleteDictationAudio')).toEqual([{ days: 30 }, { days: 7 }, { days: 7 }, {}]);
});

test('a long recording is sent in several requests', async () => {
  const { ask, named } = machine();
  await sendRecording(ask, ID, ['a'.repeat(400_000), 'b'.repeat(300_000), 'c']);
  expect(named('addDictationAudio').map(({ sound }) => (sound as string[]).length)).toEqual([2, 1]);
});

test('a recording is played piece after piece, is left and goes on from there, and the speaker is let go', async () => {
  const { ask, named } = machine(2.5);
  const { speaker, played, done } = fakeDevices();
  let kept: string | null = null;
  const preferences = preferencesStore({ getItem: () => kept, setItem: (_, value) => void (kept = value) });
  const player = recordingPlayer({ ask, preferences, speaker: async (device) => ({ ...(await speaker(device)), endsAt: () => 2500, soundingSince: () => 0 }) });
  void player.play(ID);
  await vi.advanceTimersByTimeAsync(1000);
  expect([played, player.state()]).toEqual([[16_000, 16_000, 8000], { id: ID, isPlaying: true, at: 1, length: 2.5, problem: undefined }]);
  player.pause();
  expect([player.state().isPlaying, done]).toEqual([false, ['speaker']]);
  void player.play(ID);
  await vi.advanceTimersByTimeAsync(0);
  expect(named('dictationAudio').at(-1)).toEqual({ dictationId: ID, from: 32_000 * 2 });
  await vi.advanceTimersByTimeAsync(3000);
  expect([player.state(), done.length]).toMatchObject([{ isPlaying: false, at: 0 }, 2]);
});
