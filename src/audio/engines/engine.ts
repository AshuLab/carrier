import type { HearingModel, SpeakingModel } from '../models/model.ts';

// What runs the models. Another engine is another folder here and a line in `index.ts`; nothing outside this folder knows one by its name.

/** The rate of all that is heard, in samples a second. */
export const HEARING_RATE = 16_000;

/** A word and where it is, in seconds from the start of the sound it was heard in. */
export type TimedWord = { text: string; start: number; end: number };

/** A loaded model that hears. Nobody calls it again before it answers. */
export type Ear = { write(samples: Float32Array, language: string | null): Promise<TimedWord[]>; release(): void };

/** A loaded model that speaks. `made` gets each piece of sound as it is ready; it stops soon after `signal` says so, and resolves. */
export type Mouth = {
  rate: number;
  say(what: { text: string; voice: string; language: string }, made: (samples: Float32Array) => void, signal: AbortSignal): Promise<void>;
  release(): void;
};

/** Tells speech from the rest in the sound it is given, a block of `BLOCK` samples at a time and in order. */
export const BLOCK = 512;
export type Detector = { isSpeech(block: Float32Array): boolean; reset(): void };

export type Engine = {
  /** `folder` has the files of the model, whole and checked. */
  ear(model: HearingModel, folder: string): Promise<Ear>;
  mouth(model: SpeakingModel, folder: string): Promise<Mouth>;
};
/** Loads what finds speech, from its one file; each call has its own. */
export type DetectorFrom = (file: string) => Detector;
