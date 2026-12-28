import { store } from '../../../../src/client/base/store.ts';
import type { PreferencesStore } from '../../../../src/client/preferences/preferences.ts';
import { audioChoice } from '../../../../src/client/audio/choices.ts';
import type { AudioUse, Microphone, Speaker } from '../../../../src/client/audio/devices.ts';
import { playTone } from './tones.ts';

/** How loud a piece is, from 0 to 1: from under the hiss of a quiet room to a voice at the microphone (the Mac app's `normalizedLevel`). */
export function levelOf(samples: Float32Array): number {
  const mean = samples.reduce((sum, sample) => sum + sample * sample, 0) / samples.length;
  return mean > 0 ? Math.min(1, Math.max(0, (10 * Math.log10(mean) + 52) / 30)) : 0;
}

type TestState = { /** The use whose microphone is open. */ use?: AudioUse; level: number; failure?: { use: AudioUse; cause: Error } };
type Parts = { microphone: Microphone; speaker: Speaker; preferences: PreferencesStore; /** In a call or a dictation, which have the microphone. */ isBusy: () => boolean; /** The microphone was allowed. */ opened: () => void };

/** Tries the devices the person picked: the microphone is opened only to see that it hears, and what it hears is dropped. */
export function deviceTest({ microphone, speaker, preferences, isBusy, opened }: Parts) {
  const { state, set, subscribe } = store<TestState>({ level: 0 });
  let current: { close(): void } | undefined;
  const picked = () => JSON.stringify([preferences.state()['audio.shared'], audioChoice(preferences.state(), 'input', 'dictation'), audioChoice(preferences.state(), 'input', 'call')]);
  let was = picked();

  const stop = () => {
    current?.close();
    current = undefined;
    set({ use: undefined, level: 0, failure: undefined });
  };
  preferences.subscribe(() => {
    if (picked() === was) return;
    was = picked();
    if (current) stop(); // it goes on with the one it began with
  });
  return {
    state,
    subscribe,
    isBusy,
    stop,
    start: (use: AudioUse) => {
      stop();
      if (isBusy()) return;
      let isMine = true;
      const end = (failure?: TestState['failure']) => {
        if (isMine === false) return;
        stop();
        set({ failure });
      };
      const opening = microphone(audioChoice(preferences.state(), 'input', use), { sound: (samples) => void (isMine && set({ level: levelOf(samples) })), lost: () => end() });
      current = {
        close: () => {
          isMine = false;
          void opening.then((one) => one.close(), () => {});
        },
      };
      set({ use });
      opening.then(opened, (cause: Error) => end({ use, cause }));
    },
    /** Plays a sound on the speaker of a use. */
    play: (use: AudioUse) => playTone(speaker, audioChoice(preferences.state(), 'output', use), 'Glass', 1),
  };
}
export type DeviceTest = ReturnType<typeof deviceTest>;
