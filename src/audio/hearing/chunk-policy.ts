import { HEARING_RATE, type TimedWord } from '../engines/engine.ts';

// The port of `ChunkPolicy` (apple/Sources/CarrierCore/Dictation/ChunkedPartials.swift), policy `hyb150-12-2`; its reasons are in docs/research/dictation-chunked-partials.md.
// The sound's own timeline is the clock: a pass is due after a second of sound, so a late pass is followed by the next one as it ends and nothing queues up.

const interval = 1;
const pause = 0.15;
const minimumSpeech = 0.3;
const silence = 10 ** (-45 / 20);
const longestSegment = 12;
const heldBack = 2;
const hardLimit = 15;
export const longestAtTheEnd = 120;

const frame = HEARING_RATE / 100;
const pauseFrames = pause * 100;
const speechNeeded = minimumSpeech * 100;
const minimumSamples = minimumSpeech * HEARING_RATE;

export type Pass = { kind: 'tentative' | 'closing' | 'final'; segment: number; samples: Float32Array };

const same = (a: string, b: string) => a.toLowerCase().replace(/[^\p{L}\p{N}]/gu, '') === b.toLowerCase().replace(/[^\p{L}\p{N}]/gu, '');

/** With `partials` false the sound is kept whole and the only pass is the one the end asks for. */
export function chunkPolicy(partials: boolean) {
  // a cut by agreement leaves the length off the frames, so there is room for one more
  const sound = new Float32Array((partials ? hardLimit : longestAtTheEnd) * HEARING_RATE + frame);
  let length = 0;
  let segment = 0;
  let speechFrames = 0;
  let quietFrames = 0;
  let energy = 0;
  let frameFill = 0;
  let sinceRequest = 0;
  let previous: TimedWord[] | undefined;
  const waiting: Pass[] = [];
  let ended = false;
  let finalAsked = false;
  let complete = false;
  let settled: string[] = [];
  let tentative: string[] = [];

  /** Its last pass is asked for whatever its level: a quiet microphone is under the threshold all along, and on silence the model writes nothing. */
  const closeSegment = () => {
    waiting.push({ kind: 'closing', segment, samples: sound.slice(0, length) });
    segment++;
    length = speechFrames = quietFrames = sinceRequest = 0;
    previous = undefined;
  };

  const endFrame = () => {
    const rms = Math.sqrt(energy / frame);
    energy = 0;
    if (rms >= silence) {
      speechFrames++;
      quietFrames = 0;
    } else if (++quietFrames === pauseFrames && speechFrames >= speechNeeded) closeSegment();
  };

  const settleByAgreement = (pass: Pass, words: TimedWord[]) => {
    const before = previous;
    previous = words;
    if (before === undefined || pass.samples.length < longestSegment * HEARING_RATE) return;
    let agreed = 0;
    while (agreed < Math.min(before.length, words.length) && same(before[agreed]!.text, words[agreed]!.text)) agreed++;
    const keep = agreed - heldBack;
    if (keep <= 0) return;
    // in the middle of the gap after the last settled word, so the next pass starts between words
    const cut = Math.min(length, Math.max(0, Math.floor(((words[keep - 1]!.end + words[keep]!.start) / 2) * HEARING_RATE)));
    settled.push(...words.slice(0, keep).map((word) => word.text));
    tentative = words.slice(keep).map((word) => word.text);
    sound.copyWithin(0, cut, length);
    length -= cut;
    previous = undefined;
  };

  return {
    add(samples: Float32Array) {
      if (ended) return;
      if (partials === false) {
        const taken = samples.subarray(0, longestAtTheEnd * HEARING_RATE - length);
        sound.set(taken, length);
        length += taken.length;
        ended = length >= longestAtTheEnd * HEARING_RATE;
        return;
      }
      for (const sample of samples) {
        sound[length++] = sample;
        sinceRequest++;
        energy += sample * sample;
        if (++frameFill === frame) {
          frameFill = 0;
          endFrame();
          if (length >= hardLimit * HEARING_RATE) closeSegment();
        }
      }
    },
    end: () => void (ended = true),
    /** The pass to run now, if any; call it when no other is running. */
    nextPass(): Pass | undefined {
      const closing = waiting.shift();
      if (closing !== undefined) return closing;
      if (ended) {
        if (finalAsked) return;
        finalAsked = true;
        // less than the model takes, with no speech in it, is no pass
        if (speechFrames === 0 && length < minimumSamples) return void (complete = true);
        const samples = new Float32Array(Math.max(length, minimumSamples));
        samples.set(sound.subarray(0, length));
        return { kind: 'final', segment, samples };
      }
      if (partials === false || speechFrames < speechNeeded || sinceRequest < interval * HEARING_RATE) return;
      sinceRequest = 0;
      return { kind: 'tentative', segment, samples: sound.slice(0, length) };
    },
    finish(pass: Pass, words: TimedWord[]) {
      if (pass.kind === 'tentative') {
        // a pause closed this segment while the pass ran: its closing pass has the last word
        if (pass.segment !== segment) return;
        tentative = words.map((word) => word.text);
        return settleByAgreement(pass, words);
      }
      settled.push(...words.map((word) => word.text));
      tentative = [];
      complete ||= pass.kind === 'final';
    },
    /** Samples of closed segments that still wait for their pass. */
    get backlog() {
      return waiting.reduce((sum, pass) => sum + pass.samples.length, 0);
    },
    get complete() {
      return complete;
    },
    get settled(): readonly string[] {
      return settled;
    },
    get text() {
      return [...settled, ...tentative].join(' ');
    },
    /** `firmText + tentativeText` is `text`. */
    get firmText() {
      return settled.join(' ') + (settled.length === 0 || tentative.length === 0 ? '' : ' ');
    },
    get tentativeText() {
      return tentative.join(' ');
    },
  };
}
