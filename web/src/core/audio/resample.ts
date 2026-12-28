/** Half the width of the filter, in zeros of its sinc. */
const ZEROS = 16;

/** Takes sound at one rate to another, piece by piece: a windowed sinc, which also cuts what the lower rate cannot hold. */
export function resampler(from: number, to: number): (samples: Float32Array) => Float32Array {
  if (from === to) return (samples) => samples;
  const step = from / to;
  const cutoff = 0.9 * Math.min(1, to / from);
  const half = Math.ceil(ZEROS / cutoff);
  let held = new Float32Array(half);
  /** Where the next sample that is given falls among the held ones. */
  let at = half;
  const weight = (x: number) => (x === 0 ? cutoff : (Math.sin(Math.PI * cutoff * x) / (Math.PI * x)) * (0.5 + 0.5 * Math.cos((Math.PI * x) / half)));
  return (samples) => {
    const all = new Float32Array(held.length + samples.length);
    all.set(held);
    all.set(samples, held.length);
    const out: number[] = [];
    for (; at + half < all.length; at += step) {
      let sum = 0;
      for (let k = Math.ceil(at - half); k <= at + half; k++) sum += all[k]! * weight(k - at);
      out.push(sum);
    }
    const drop = Math.max(0, Math.floor(at) - half);
    held = all.slice(drop);
    at -= drop;
    return Float32Array.from(out);
  };
}
