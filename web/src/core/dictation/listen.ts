import { Refused } from '../../../../src/client/connection/service.ts';
import { audioChoice } from '../../../../src/client/audio/choices.ts';
import type { AudioClient } from '../../../../src/client/audio/client.ts';
import { HEARD_RATE, type Microphone } from '../../../../src/client/audio/devices.ts';
import { lease } from '../../../../src/client/audio/lease.ts';
import { levelMeter } from '../audio/levels.ts';
import { dictationModel, type HearingModel } from '../../../../src/client/audio/models.ts';
import { encodeSound } from '../../../../src/client/audio/pcm.ts';
import * as copy from '../../../../src/client/copy/copy.generated.ts';
import type { PreferencesStore } from '../../../../src/client/preferences/preferences.ts';
import type { Recognizer } from './dictation.ts';
import type { Listen } from './session.ts';

type Parts = { client: AudioClient; microphone: Microphone; preferences: PreferencesStore; /** This client's language. */ locale: string };

/** The language a dictation is heard in: the chosen one, or what the model finds out, or this client's. */
function languageFor({ languages, detectsLanguage }: HearingModel, saved: string | undefined, locale: string): string | null {
  const speaks = (language: string | undefined) => (language !== undefined && languages.includes(language) ? language : undefined);
  return speaks(saved?.slice(0, 2)) ?? (detectsLanguage ? null : (speaks(locale.slice(0, 2)) ?? languages[0] ?? null));
}

/** Dictation over the audio core, and when its model is kept in memory: the rules of the Mac app's. */
export function speechRecognizer({ client, microphone, preferences, locale }: Parts): Recognizer {
  const held = lease(client, () => preferences.state()['dictation.model.releaseAfter']);

  const listen: Listen = (on) => {
    const release = client.hold();
    let model = '';
    let isAsked = false;
    let isStopped = false;
    let isDone = false;
    let isOver = false;
    let samples = 0;
    const loudness = levelMeter(HEARD_RATE);
    /** What was heard before the model was asked for. */
    const early: string[] = [];

    const hear = (sound: string) => void client.ask('hear', { stream: stream.name, sound }).catch(() => {}); // the stream says why it failed
    const finish = () => void client.ask('finish', { stream: stream.name }).catch(on.failed);
    const stop = () => {
      if (isStopped || isOver) return;
      isStopped = true;
      closeMicrophone();
      if (isAsked) finish();
    };
    const stream = client.stream({
      heard: (heard) => {
        if (heard.is === 'partial') on.text({ firm: heard.firm, tentative: heard.tentative });
        else if (heard.is === 'final') on.text({ final: heard.text });
        else if (heard.is === 'failed') on.failed(new Refused(heard.error, heard.code, heard.params));
        else if (heard.is === 'ended') {
          isDone = true; // the core has let it go; a failed one is still there to leave
          on.ended();
        }
      },
      lost: on.failed,
    });
    const opened = microphone(audioChoice(preferences.state(), 'input', 'dictation'), {
      sound: (piece) => {
        if (isStopped || isOver) return;
        samples += piece.length;
        const sound = encodeSound(piece);
        if (isAsked) hear(sound);
        else early.push(sound);
        on.sound(sound);
        on.loud(loudness(piece));
        on.heard(samples / HEARD_RATE);
      },
      lost: stop, // what was heard until then is written
    });
    const closeMicrophone = () => void opened.then((one) => one.close(), () => {});
    const begin = async () => {
      const chosen = dictationModel(await client.refresh(), preferences.state()['dictation.model']);
      if (chosen === undefined) throw new Error(copy.dictationFailNoSpeechModel(locale));
      if (isOver) return;
      model = chosen.id;
      const loaded = client.ask('listen', { stream: stream.name, model, language: languageFor(chosen, preferences.state()['dictation.language'], locale), how: 'dictation' });
      isAsked = true;
      for (const sound of early.splice(0)) hear(sound);
      if (isStopped) finish();
      await loaded;
      if (isOver === false) on.ready();
    };
    opened.catch(on.failed);
    begin().catch(on.failed);

    return {
      model: () => model,
      stop,
      cancel: () => {
        if (isOver) return;
        isOver = true;
        closeMicrophone();
        if (isAsked && isDone === false) void client.ask('leave', { stream: stream.name }).catch(() => {});
        stream.close();
        if (model !== '') {
          held.renew();
          void client.ask('prepare', { model }).catch(() => {}); // it stays loaded as long as this holds
        }
        release();
      },
    };
  };

  /** Loads the model before it is asked for, when the person wants it kept ready. */
  const warm = async () => {
    const chosen = preferences.state();
    if (chosen['dictation.enabled'] === false) return held.drop();
    if (chosen['dictation.model.keepReady'] === false) return held.arm();
    held.renew();
    try {
      const model = dictationModel(await client.refresh(), chosen['dictation.model']);
      if (model === undefined) return held.drop();
      await client.ask('prepare', { model: model.id });
    } catch {
      held.drop(); // the next dictation says why it cannot load
    }
  };
  const settings = () => JSON.stringify((['dictation.enabled', 'dictation.model.keepReady', 'dictation.model.releaseAfter', 'dictation.model'] as const).map((name) => preferences.state()[name]));

  return {
    listen,
    noModel: () => {
      const { models } = client.state();
      return models !== undefined && dictationModel(models, undefined) === undefined;
    },
    subscribe: client.subscribe,
    start: () => {
      let was = settings();
      preferences.subscribe(() => {
        if (settings() === was) return;
        was = settings();
        void warm();
      });
      void warm();
    },
  };
}
