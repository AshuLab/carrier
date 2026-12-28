import { availableParallelism } from 'node:os';
import { AudioRefused } from '../../refused.ts';
import type { SpeakingModel } from '../../models/model.ts';
import type { Mouth } from '../engine.ts';
import { couldNotLoad, fileWith } from './files.ts';
import { native } from './native.ts';

export async function loadMouth(model: SpeakingModel, folder: string): Promise<Mouth> {
  try {
    const sherpa = native();
    let tts: object | undefined = await sherpa.createOfflineTtsAsync({
      model: {
        supertonic: {
          durationPredictor: fileWith(model, folder, 'duration_predictor'),
          textEncoder: fileWith(model, folder, 'text_encoder'),
          vectorEstimator: fileWith(model, folder, 'vector_estimator'),
          vocoder: fileWith(model, folder, 'vocoder'),
          ttsJson: fileWith(model, folder, 'tts.json'),
          unicodeIndexer: fileWith(model, folder, 'unicode_indexer'),
          voiceStyle: fileWith(model, folder, 'voice.bin'),
        },
        numThreads: Math.min(4, availableParallelism()),
        provider: 'cpu',
        debug: 0,
      },
      maxNumSentences: 1,
    });
    return {
      rate: sherpa.getOfflineTtsSampleRate(tts),
      async say({ text, voice, language }, made, signal) {
        const sid = model.voices.findIndex((each) => each.id === voice);
        if (sid < 0) throw new AudioRefused('audio.unknownVoice', `${model.name} has no voice named ${voice}`, { model: model.name, voice });
        if (signal.aborted || !text.trim()) return;
        await sherpa.offlineTtsGenerateAsyncWithConfig(tts!, {
          text,
          enableExternalBuffer: false,
          // a language it lacks could end the process inside the native code
          generationConfig: { sid, speed: 1.05, numSteps: 5, extra: { lang: model.languages.includes(language) ? language : 'en' } },
          callback: ({ samples }) => {
            if (signal.aborted) return 0;
            made(samples);
            return 1;
          },
        });
      },
      release: () => void (tts = undefined),
    };
  } catch (error) {
    throw couldNotLoad(model.name, error);
  }
}
