import { BLOCK, HEARING_RATE, type Detector } from '../engine.ts';
import { couldNotLoad } from './files.ts';
import { native } from './native.ts';

export function loadDetector(file: string): Detector {
  try {
    const sherpa = native();
    const vad = sherpa.createVoiceActivityDetector(
      {
        // short durations, so it answers block by block; turns are cut by who calls it
        sileroVad: { model: file, threshold: 0.75, windowSize: BLOCK, minSilenceDuration: 0.1, minSpeechDuration: 0.05, maxSpeechDuration: 60 },
        sampleRate: HEARING_RATE,
        numThreads: 1,
        provider: 'cpu',
        debug: 0,
      },
      60,
    );
    return {
      isSpeech(block) {
        sherpa.voiceActivityDetectorAcceptWaveform(vad, block);
        const speech = sherpa.voiceActivityDetectorIsDetected(vad);
        // nobody reads its segments: they would pile up
        while (!sherpa.voiceActivityDetectorIsEmpty(vad)) sherpa.voiceActivityDetectorPop(vad);
        return speech;
      },
      reset: () => sherpa.voiceActivityDetectorReset(vad),
    };
  } catch (error) {
    throw couldNotLoad('Silero VAD', error);
  }
}
