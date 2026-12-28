/** How loud a voice is, from 0 to 1: the whole of it, its vowels and its consonants. */
export type VoiceLevels = { overall: number; mid: number; high: number };
export const SILENT: VoiceLevels = { overall: 0, mid: 0, high: 0 };

/** Where the vowels begin and end, in hertz, and how much each part is lifted: a voice has less towards the high. */
const [LOW, HIGH] = [250, 2500];
const LIFTS = { overall: 1, mid: 1.6, high: 3.5 };

/** From a quiet room, at -52 dB, to a voice at the microphone, at -22. */
const loudness = (rms: number) => (rms > 0 ? Math.min(1, Math.max(0, (20 * Math.log10(rms) + 52) / 30)) : 0);

/** The levels of each piece of a sound at `rate`; the ones of the Mac app (`LevelMeter`). */
export function levelMeter(rate: number) {
  const [lowPart, highPart] = [LOW, HIGH].map((edge) => 1 - Math.exp((-2 * Math.PI * edge) / rate)) as [number, number];
  let [underLow, underHigh] = [0, 0];
  return (samples: Float32Array): VoiceLevels => {
    let [overall, mid, high] = [0, 0, 0];
    for (const sample of samples) {
      underLow += lowPart * (sample - underLow);
      underHigh += highPart * (sample - underHigh);
      overall += sample ** 2;
      mid += (underHigh - underLow) ** 2;
      high += (sample - underHigh) ** 2;
    }
    const level = (sum: number, lift: number) => loudness(Math.sqrt(sum / Math.max(1, samples.length)) * lift);
    return { overall: level(overall, LIFTS.overall), mid: level(mid, LIFTS.mid), high: level(high, LIFTS.high) };
  };
}
