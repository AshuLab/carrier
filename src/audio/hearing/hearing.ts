import { HEARING_RATE, type TimedWord } from '../engines/engine.ts';
import type { Heard } from '../replies.ts';

/** One stream being heard, whatever it is heard as. */
export type Hearing = {
  hear(samples: Float32Array): void;
  /** No more sound comes: the last text, then `ended`. */
  finish(): void;
  /** Ends it with nothing more said. */
  leave(): void;
  follow(on: boolean): void;
  forget(): void;
};

/** The most sound that may wait for the model before the stream fails. */
export const longestWaiting = 120 * HEARING_RATE;

export const failure = (detail: string): Heard => ({ is: 'failed', code: 'audio.stopped', error: `The speech model stopped: ${detail}`, params: { detail } });
export const behind = failure('it cannot keep up with the sound');

export const textOf = (words: TimedWord[]) => words.map((word) => word.text).join(' ').trim();
