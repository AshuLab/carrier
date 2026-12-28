import { availableParallelism } from 'node:os';
import type { HearingModel } from '../../models/model.ts';
import { HEARING_RATE, type Ear, type TimedWord } from '../engine.ts';
import { couldNotLoad, fileWith } from './files.ts';
import { native } from './native.ts';
import { cutSound, spreadWords, wordsOfTokens } from './words.ts';

// Whisper hears under 30 s at a time
const WHISPER_MOST = 28 * HEARING_RATE;
const WHISPER_REACH = 5 * HEARING_RATE;
const QUIET_WINDOW = HEARING_RATE / 10;
// the network fails on a shorter sound than this
const SHORTEST = HEARING_RATE / 10;

type Result = { text: string; tokens: string[]; timestamps: number[]; durations?: number[] };

export async function loadEar(model: HearingModel, folder: string): Promise<Ear> {
  try {
    const sherpa = native();
    const whisper = !model.files.some((file) => file.path.includes('joiner'));
    const configFor = (language: string | null) => ({
      featConfig: { sampleRate: HEARING_RATE, featureDim: 80 },
      modelConfig: {
        ...(whisper
          ? { whisper: { encoder: fileWith(model, folder, 'encoder'), decoder: fileWith(model, folder, 'decoder'), language: language ?? '', task: 'transcribe' } }
          : {
              transducer: { encoder: fileWith(model, folder, 'encoder'), decoder: fileWith(model, folder, 'decoder'), joiner: fileWith(model, folder, 'joiner') },
              modelType: 'nemo_transducer',
            }),
        tokens: fileWith(model, folder, 'tokens'),
        numThreads: Math.min(4, availableParallelism()),
        provider: 'cpu',
        debug: 0,
      },
    });
    let spoken: string | null = null;
    let recognizer: object | undefined = await sherpa.createOfflineRecognizerAsync(configFor(spoken));

    const decode = async (samples: Float32Array): Promise<Result> => {
      const stream = sherpa.createOfflineStream(recognizer!);
      sherpa.acceptWaveformOffline(stream, { samples, sampleRate: HEARING_RATE });
      return JSON.parse(await sherpa.decodeOfflineStreamAsync(recognizer!, stream)) as Result;
    };

    return {
      async write(samples, language) {
        if (samples.length < SHORTEST) return [];
        if (!whisper) {
          const { tokens, timestamps, durations } = await decode(samples);
          return wordsOfTokens(tokens, timestamps, durations, samples.length / HEARING_RATE);
        }
        // only Whisper is told the language, and it is part of its configuration
        if (language !== spoken) {
          spoken = language;
          sherpa.offlineRecognizerSetConfig(recognizer!, configFor(spoken));
        }
        const words: TimedWord[] = [];
        let from = 0;
        for (const piece of cutSound(samples, WHISPER_MOST, WHISPER_REACH, QUIET_WINDOW)) {
          words.push(...spreadWords((await decode(piece)).text, from / HEARING_RATE, piece.length / HEARING_RATE));
          from += piece.length;
        }
        return words;
      },
      // the addon frees it when it is collected
      release: () => void (recognizer = undefined),
    };
  } catch (error) {
    throw couldNotLoad(model.name, error);
  }
}
