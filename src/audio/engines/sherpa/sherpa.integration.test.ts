import { join } from 'node:path';
import { describe, expect, test } from 'vitest';
import { catalog, speechDetector } from '../../models/catalog.ts';
import type { HearingModel, SpeakingModel } from '../../models/model.ts';
import { BLOCK, HEARING_RATE } from '../engine.ts';
import { detectorFrom, engines } from '../index.ts';

// The real models on this machine; no sound is played.
// It only runs when this is set: CARRIER_IT_AUDIO=<folder laid out as the core's models folder, with parakeet-ultra, supertonic-3 and silero-vad>.
const folder = process.env.CARRIER_IT_AUDIO;

const modelOf = <Of>(id: string) => catalog.find((model) => model.id === id) as Of;

function resample(samples: Float32Array, from: number, to: number): Float32Array {
  return Float32Array.from({ length: Math.floor((samples.length * to) / from) }, (_, at) => {
    const place = (at * from) / to;
    const before = samples[Math.floor(place)]!;
    return before + ((samples[Math.floor(place) + 1] ?? before) - before) * (place % 1);
  });
}

describe.skipIf(!folder)('the sherpa engine with the real models', () => {
  test('hears what it says, and finds speech in it', { timeout: 120_000 }, async () => {
    const speaker = modelOf<SpeakingModel>('supertonic-3');
    const mouth = await engines.sherpa!.mouth(speaker, join(folder!, speaker.id));
    const pieces: number[][] = [];
    await mouth.say({ text: 'Buenos días. Hoy vamos a revisar el proyecto.', voice: 'f1', language: 'es' }, (piece) => pieces.push([...piece]), new AbortController().signal);
    const sound = resample(Float32Array.from(pieces.flat()), mouth.rate, HEARING_RATE);
    expect(sound.length).toBeGreaterThan(HEARING_RATE);

    const hearer = modelOf<HearingModel>('parakeet-ultra');
    const ear = await engines.sherpa!.ear(hearer, join(folder!, hearer.id));
    const words = await ear.write(sound, 'es');
    expect(words.map((word) => word.text).join(' ').toLowerCase()).toContain('proyecto');
    expect(words.every((word) => word.end >= word.start && word.end <= sound.length / HEARING_RATE)).toBe(true);

    const detector = detectorFrom(join(folder!, 'silero-vad', speechDetector.path));
    const speaks = (samples: Float32Array) => {
      let found = 0;
      for (let at = 0; at + BLOCK <= samples.length; at += BLOCK) if (detector.isSpeech(samples.subarray(at, at + BLOCK))) found++;
      return found;
    };
    expect(speaks(sound)).toBeGreaterThan(10);
    detector.reset();
    expect(speaks(new Float32Array(HEARING_RATE))).toBe(0);

    const stop = new AbortController();
    let made = 0;
    await mouth.say({ text: 'Uno. Dos. Tres. Cuatro. Cinco. Seis. Siete. Ocho.', voice: 'm1', language: 'es' }, () => (made++, stop.abort()), stop.signal);
    expect(made).toBe(1);
    ear.release();
    mouth.release();
  });
});
