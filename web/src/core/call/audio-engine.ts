import type { Heard as CoreHeard, ModelStatus } from '../../connection/protocol.ts';
import { Refused } from '../../connection/service.ts';
import { SILENCE } from '../audio/bands.ts';
import type { AudioClient } from '../audio/client.ts';
import type { Microphone, Speaker } from '../audio/devices.ts';
import { lease } from '../audio/lease.ts';
import { callEar, callNeeds, callVoiceModel, downloaded, type SpeakingModel } from '../audio/models.ts';
import { decodeSound, encodeSound } from '../audio/pcm.ts';
import * as copy from '../copy/copy.generated.ts';
import type { PreferencesStore } from '../preferences/preferences.ts';
import type { CallAudio, CallEngine, Heard } from './engine.ts';
import type { CallLanguage } from './language.ts';
import { isMurmur } from './words.ts';

type Parts = { client: AudioClient; microphone: Microphone; speaker: Speaker; preferences: PreferencesStore; /** This client's language. */ locale: string };

/** The minutes the models of a call stay loaded after their last use, as in the Mac app. */
const KEPT_MINUTES = 5;
/** The core takes no longer text than this to say (`longestText`). */
const PIECES = /[^]{1,2000}(?=\s|$)|[^]{1,2000}/g;

/** The ears and the voice of a call over the audio core. */
export function speechEngine({ client, microphone, speaker, preferences, locale }: Parts): CallEngine {
  const held = lease(client, () => KEPT_MINUTES);

  const pair = (models: ModelStatus[], language: CallLanguage) => {
    const chosen = preferences.state();
    const ear = callEar(models, chosen['call.listeningModel'], language);
    const voice = callVoiceModel(models, chosen['call.voiceModel'], language);
    if (ear === undefined || voice === undefined) throw new Refused('No model can hold a call in this language', 'audio.unknownModel');
    return [ear, voice] as const;
  };
  /** The two models of a call, on the disk. */
  const fetched = async (language: CallLanguage) => {
    const both = pair(await client.refresh(), language);
    await Promise.all(both.map(({ id }) => downloaded(client, id, locale)));
    return both;
  };

  const open = async ({ language, voice, input, output }: Parameters<CallEngine['open']>[0], heard: Heard): Promise<CallAudio> => {
    const release = client.hold();
    const closers: (() => void)[] = [release];
    const close = () => {
      for (const one of closers.splice(0).reverse()) one();
    };
    try {
      const [ear, voiceModel]: readonly [{ id: string }, SpeakingModel] = await fetched(language);
      const voiceId = (voiceModel.voices.find(({ id }) => id === voice) ?? voiceModel.voices[0]!).id;
      const out = await speaker(output);
      closers.push(out.close);
      let isMuted = false;
      let isFollowing = false;
      /** What is being made, by the name of each. */
      const speaking = new Set<string>();
      const told = (what: CoreHeard) => {
        if (isMuted) return;
        if (what.is === 'began') heard.began();
        else if (what.is === 'talking') heard.talking(what.text);
        else if (what.is === 'nothing') heard.nothing();
        else if (what.is === 'said') isMurmur(what.text, language) ? heard.nothing() : heard.said(what.text);
        else if (what.is === 'failed') heard.failed(new Refused(what.error, what.code, what.params));
      };
      const stream = client.stream({ heard: told, lost: heard.failed });
      const quiet = () => {}; // the stream says why the ears failed
      const tell = (cmd: 'forget' | 'leave') => void client.ask(cmd, { stream: stream.name }).catch(quiet);
      closers.push(() => {
        tell('leave');
        stream.close();
      });
      const loaded = client.ask('listen', { stream: stream.name, model: ear.id, language, how: 'call' });
      loaded.catch(quiet); // awaited below, after the microphone
      const mic = await microphone(input, {
        sound: (samples) => {
          if (isMuted) return;
          const isOver = speaking.size > 0 || out.soundingSince() !== undefined;
          if (isOver !== isFollowing) {
            isFollowing = isOver;
            void client.ask('follow', { stream: stream.name, on: isOver }).catch(quiet);
          }
          void client.ask('hear', { stream: stream.name, sound: encodeSound(samples) }).catch(quiet);
        },
        lost: () => heard.failed(new Error(copy.callsDeviceChanged(locale))),
      });
      closers.push(mic.close);
      await loaded;

      /** Moves when the voice is hushed: what was being made is of no use then. */
      let round = 0;
      const hush = () => {
        round++;
        out.hush();
        for (const utterance of speaking) void client.ask('hush', { utterance }).catch(quiet);
        speaking.clear();
      };
      closers.push(hush);
      return {
        mute: (on) => {
          isMuted = on;
          if (on) tell('forget');
        },
        say: async (text, began) => {
          const mine = round;
          let isBegun = false;
          for (const piece of text.match(PIECES) ?? []) {
            if (mine !== round) break;
            const utterance = client.utterance((sound, rate) => {
              if (mine !== round) return;
              if (isBegun === false) began();
              isBegun = true;
              out.play(decodeSound(sound), rate);
            });
            speaking.add(utterance.name);
            try {
              await client.ask('speak', { utterance: utterance.name, model: voiceModel.id, voice: voiceId, language, text: piece });
            } finally {
              speaking.delete(utterance.name);
              utterance.close();
            }
          }
          return out.endsAt();
        },
        hush,
        duck: out.duck,
        soundingSince: out.soundingSince,
        voice: () => (out.soundingSince() !== undefined ? { bands: out.bands(), isAgent: true } : isMuted ? SILENCE : { bands: mic.bands(), isAgent: false }),
        close: () => {
          held.renew();
          close();
        },
      };
    } catch (error) {
      close();
      throw error;
    }
  };

  return {
    missingMegabytes: async (language) => {
      const lacking = pair(await client.refresh(), language).filter(({ state }) => state.is === 'absent' || state.is === 'failed');
      return Math.ceil(lacking.reduce((bytes, model) => bytes + model.bytes, 0) / 1_000_000);
    },
    ready: async (language, downloading) => {
      const release = client.hold();
      const leave = client.subscribe(() => {
        const chosen = preferences.state();
        const needs = callNeeds(client.state().models ?? [], { ear: chosen['call.listeningModel'], voice: chosen['call.voiceModel'] }, language);
        if (needs?.is === 'downloading') downloading?.(needs.part);
      });
      try {
        const both = await fetched(language);
        held.renew();
        await Promise.all(both.map(({ id }) => client.ask('prepare', { model: id })));
      } finally {
        leave();
        release();
      }
    },
    open,
  };
}
