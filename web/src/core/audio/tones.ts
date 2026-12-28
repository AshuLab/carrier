import type { Speaker } from '../../../../src/client/audio/devices.ts';
import type { AudioChoice } from '../../../../src/client/audio/choices.ts';

export type ToneName = 'Tink' | 'Pop' | 'Glass';
const TONE_RATE = 48_000;
const QUIET_MS = 200;

/** Each partial is its hertz, how strong it is and in how many seconds it falls to a third; `bend` is where it ends up. The names are of the Mac's sounds and these are our own, like them in kind: those are Apple's. */
const tones: Record<ToneName, { seconds: number; partials: { hertz: number; strength: number; fall: number; bend?: number }[] }> = {
  Tink: { seconds: 0.25, partials: [{ hertz: 2093, strength: 0.5, fall: 0.04 }, { hertz: 4186, strength: 0.25, fall: 0.02 }] },
  Pop: { seconds: 0.15, partials: [{ hertz: 620, strength: 0.7, fall: 0.03, bend: 260 }] },
  Glass: { seconds: 0.9, partials: [{ hertz: 1047, strength: 0.4, fall: 0.22 }, { hertz: 2637, strength: 0.2, fall: 0.14 }, { hertz: 4699, strength: 0.1, fall: 0.07 }] },
};

/** The samples of a sound, at a volume from 0 to 1. */
export function toneSamples(name: ToneName, volume: number): Float32Array {
  const { seconds, partials } = tones[name];
  const samples = new Float32Array(Math.round(seconds * TONE_RATE));
  const angles = partials.map(() => 0);
  for (let at = 0; at < samples.length; at += 1) {
    const time = at / TONE_RATE;
    const edge = Math.min(1, time / 0.002, (seconds - time) / 0.01); // with no click at either end
    partials.forEach(({ hertz, strength, fall, bend = hertz }, one) => {
      angles[one]! += (2 * Math.PI * (bend + (hertz - bend) * Math.exp(-time / fall))) / TONE_RATE;
      samples[at]! += Math.sin(angles[one]!) * strength * Math.exp(-time / fall) * edge * volume;
    });
  }
  return samples;
}

/** Plays a sound on a device, and lets the device go. */
export async function playTone(speaker: Speaker, device: AudioChoice | undefined, name: ToneName, volume: number): Promise<void> {
  const open = await speaker(device);
  open.play(toneSamples(name, volume), TONE_RATE);
  setTimeout(open.close, Math.max(0, open.endsAt() - Date.now()) + QUIET_MS);
}
