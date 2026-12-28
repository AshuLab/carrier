import type { AudioClient } from '../../../../src/client/audio/client.ts';
import { audioChoice } from '../../../../src/client/audio/choices.ts';
import type { Speaker } from '../../../../src/client/audio/devices.ts';
import { decodeSound } from '../../../../src/client/audio/pcm.ts';
import { store } from '../../../../src/client/base/store.ts';
import type { PreferencesStore } from '../../../../src/client/preferences/preferences.ts';
import { callPhrases, type CallLanguage } from '../../../../src/client/call/language.ts';

type SampleState = { /** The voice that sounds, or that is being made. */ voice?: string; isSounding: boolean; problem?: Error };
type Asked = { model: string; voice: { id: string; name: string }; language: CallLanguage };

/** Says a phrase in a voice, to choose one. */
export function voiceSample({ client, speaker, preferences }: { client: AudioClient; speaker: Speaker; preferences: PreferencesStore }) {
  const { state, set, subscribe } = store<SampleState>({ isSounding: false });
  let closers: (() => void)[] = [];
  let round = 0;
  const stop = () => {
    round++;
    for (const close of closers.splice(0).reverse()) close();
    if (state().voice !== undefined || state().problem) set({ voice: undefined, isSounding: false, problem: undefined });
  };
  const say = async ({ model, voice, language }: Asked, mine: number) => {
    closers.push(client.hold());
    const out = await speaker(audioChoice(preferences.state(), 'output', 'call'));
    if (mine !== round) return out.close();
    const utterance = client.utterance((sound, rate) => {
      out.play(decodeSound(sound), rate);
      if (state().isSounding === false) set({ isSounding: true });
    });
    let isMade = false;
    closers.push(out.close, utterance.close, () => {
      out.hush();
      if (isMade === false) void client.ask('hush', { utterance: utterance.name }).catch(() => {}); // it is of no use any more
    });
    try {
      await client.ask('speak', { utterance: utterance.name, model, voice: voice.id, language, text: callPhrases[language].sample(voice.name) });
    } finally {
      isMade = true;
    }
    if (mine !== round) return;
    const timer = setTimeout(stop, Math.max(0, out.endsAt() - Date.now()));
    closers.push(() => clearTimeout(timer));
  };
  return {
    state,
    subscribe,
    stop,
    /** Asked again for the one that sounds, stops it. */
    play: async (asked: Asked) => {
      const isAgain = state().voice === asked.voice.id;
      stop();
      if (isAgain) return;
      set({ voice: asked.voice.id });
      const mine = round;
      try {
        await say(asked, mine);
      } catch (error) {
        if (mine !== round) return;
        stop();
        set({ problem: error as Error });
      }
    },
  };
}
export type VoiceSample = ReturnType<typeof voiceSample>;
