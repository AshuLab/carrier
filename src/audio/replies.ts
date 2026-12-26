import type { TextParams } from '../orchestration/text-params.ts';
import type { ModelStatus } from './models/model.ts';

// What the audio core answers and what it says by itself, for its clients in TypeScript (`web/`); the Mac app reads the same shapes in Swift.

export type AudioReplies = {
  models: { models: ModelStatus[] };
  /** `made` is false when it was hushed first. */
  speak: { made: boolean };
};

/** What a stream heard. A dictation says `partial` and `final`, and `ended` once; a call says the others. `failed` ends either. */
export type Heard =
  /** The text is `firm` and then `tentative` as they are: `firm` will not change, and ends in a space when something follows. */
  | { is: 'partial'; firm: string; tentative: string }
  | { is: 'final'; text: string }
  | { is: 'ended' }
  /** Something like a voice: a word, a cough, a door. */
  | { is: 'began' }
  | { is: 'talking'; text: string }
  | { is: 'nothing' }
  | { is: 'said'; text: string }
  | { is: 'failed'; error: string; code: string; params: TextParams };

/** A line with no `id`, which no request asked for. `models` goes to every client; the others to the one the stream or the utterance is of. */
export type AudioNotice =
  | { event: 'models'; models: ModelStatus[] }
  | { event: 'heard'; stream: string; heard: Heard }
  /** `sound` is base64 of 16-bit little-endian mono PCM at `rate`. */
  | { event: 'sound'; utterance: string; sound: string; rate: number };
