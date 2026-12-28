import { audioChoice } from '../../../../src/client/audio/choices.ts';
import type { Speaker } from '../../../../src/client/audio/devices.ts';
import { playTone, type ToneName } from '../audio/tones.ts';
import type { Preferences, PreferencesStore } from '../../../../src/client/preferences/preferences.ts';
import type { DictationSession, DictationState } from './session.ts';

/** What sounds when a dictation goes from one status to another: one when it begins to listen and one when it stops to go on. A cancelled one goes nowhere. */
export function soundOf(before: DictationState['status'], now: DictationState['status'], chosen: Preferences): { name: ToneName; volume: number } | undefined {
  const volume = Math.min(100, chosen['dictation.sound.volume']) / 100;
  if (volume <= 0 || before === now) return undefined;
  if (now === 'listening') return chosen['dictation.sound.start.on'] ? { name: chosen['dictation.sound.start'], volume } : undefined;
  if (before === 'listening' && now !== 'idle') return chosen['dictation.sound.end.on'] ? { name: chosen['dictation.sound.end'], volume } : undefined;
  return undefined;
}

type Parts = { session: DictationSession; preferences: PreferencesStore; speaker: Speaker; /** The dictation that sounds: one in a box is seen. */ owner: string };
/** The sounds of the dictation in any app. */
export function dictationSounds({ session, preferences, speaker, owner }: Parts) {
  const play = (name: ToneName, volume: number) => void playTone(speaker, audioChoice(preferences.state(), 'output', 'dictation'), name, volume).catch(() => {}); // no speaker: it is seen
  let before = session.state().status;
  session.subscribe(() => {
    const now = session.state();
    const sound = now.owner === owner ? soundOf(before, now.status, preferences.state()) : undefined;
    before = now.status;
    if (sound) play(sound.name, sound.volume);
  });
  return {
    /** One to hear it from the settings, also when it is off. */
    try: (which: 'start' | 'end') => play(preferences.state()[`dictation.sound.${which}`], preferences.state()['dictation.sound.volume'] / 100),
  };
}
export type DictationSounds = ReturnType<typeof dictationSounds>;
