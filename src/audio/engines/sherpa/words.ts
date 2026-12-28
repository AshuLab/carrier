import type { TimedWord } from '../engine.ts';

const closing = /^[.,;:!?…]+$/;
// one frame of the model: how long the last token lasts when the model does not say
const FRAME = 0.08;

/** The words of a transducer's tokens: a space or '▁' begins one, and punctuation belongs to the word before. */
export function wordsOfTokens(tokens: string[], starts: number[], durations: number[] | undefined, length: number): TimedWord[] {
  const words: { text: string; start: number; last: number }[] = [];
  tokens.forEach((token, at) => {
    const text = token.replaceAll('▁', ' ');
    const bare = text.trim();
    const open = words.at(-1);
    if (open && (closing.test(bare) || !text.startsWith(' '))) {
      // a lone space opened a word: it starts where its first letter does
      if (!open.text) open.start = starts[at]!;
      open.text += bare;
      open.last = at;
    } else words.push({ text: bare, start: starts[at]!, last: at });
  });
  const said = words.filter((word) => word.text);
  return said.map(({ text, start, last }, at) => {
    const end = durations?.length ? starts[last]! + durations[last]! : (said[at + 1]?.start ?? starts[last]! + FRAME);
    return { text, start, end: Math.min(end, length) };
  });
}

/** For a model that gives no times: the words lie evenly over the piece. */
export function spreadWords(text: string, from: number, length: number): TimedWord[] {
  const words = text.split(/\s+/).filter(Boolean);
  const each = length / words.length;
  return words.map((word, at) => ({ text: word, start: from + at * each, end: from + (at + 1) * each }));
}

/** Cuts sound into pieces of at most `most` samples, each cut at the quietest tenth of a second of the last `reach` samples. */
export function cutSound(samples: Float32Array, most: number, reach: number, window: number): Float32Array[] {
  const pieces: Float32Array[] = [];
  let rest = samples;
  while (rest.length > most) {
    let cut = most;
    let least = Infinity;
    for (let from = most - reach; from + window <= most; from += window) {
      let loud = 0;
      for (let at = from; at < from + window; at++) loud += rest[at]! * rest[at]!;
      if (loud < least) [least, cut] = [loud, from + (window >> 1)];
    }
    pieces.push(rest.subarray(0, cut));
    rest = rest.subarray(cut);
  }
  if (rest.length) pieces.push(rest);
  return pieces;
}
