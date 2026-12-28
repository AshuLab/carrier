export const BANDS = 12;
/** Under the loudest of the last seconds, how far down a band still shows, in decibels. */
const RANGE = 36;
/** What counts as loud at the least, so the noise of a quiet room is not made big. */
const QUIETEST = -24;
/** How fast what was loudest is forgotten, in decibels per second. */
const FORGETS = 3;

/** How strong each band of a voice is, from its low to its high, each from 0 to 1. It takes a spectrum in decibels, of a sound at `rate`; the bars of the Mac app (`VoiceBands`). */
export function voiceBands(rate: number) {
  let loudest = QUIETEST;
  let last: number | undefined;
  return (spectrum: Float32Array, now: number): number[] => {
    const edge = (band: number) => Math.floor((150 * (6000 / 150) ** (band / BANDS) * spectrum.length * 2) / rate);
    const levels = Array.from({ length: BANDS }, (_, band) => {
      const bins = spectrum.subarray(edge(band), Math.max(edge(band) + 1, edge(band + 1)));
      return bins.reduce((most, level) => Math.max(most, level), -100) + (15 * band) / (BANDS - 1); // a voice has less towards the high: lifted, so the far bars move too
    });
    loudest = Math.max(...levels, loudest - (FORGETS * (now - (last ?? now))) / 1000, QUIETEST);
    last = now;
    return levels.map((level) => Math.min(1, Math.max(0, 1 + (level - loudest) / RANGE)));
  };
}
/** What sounds in a call now, and whether it is its agent who talks. */
export type VoiceNow = { bands: number[]; isAgent: boolean };
export const SILENCE: VoiceNow = { bands: Array.from({ length: BANDS }, () => 0), isAgent: false };
