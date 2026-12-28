import type { Preferences } from '../../../../src/client/preferences/preferences.generated.ts';
import { contrast, laid, surfacesOf, type Scheme } from './themes.ts';

// The picture behind the window, the rules of the Mac app's: what the person chose, and the least blur and veil the text needs to be read over it.

/** Each dark one with the light one that goes with it: a preset follows the color scheme. */
const pairs = [['dusk', 'rose'], ['midnight', 'lavender'], ['lagoon', 'mist'], ['moss', 'mint'], ['ember', 'dawn'], ['graphite', 'sand']] as const;
export type Preset = (typeof pairs)[number][number];
const order: Record<Scheme, Preset[]> = { dark: ['dusk', 'midnight', 'lagoon', 'moss', 'ember', 'graphite'], light: ['mist', 'lavender', 'mint', 'sand', 'rose', 'dawn'] };
/** The ones that suit a scheme. */
export const presetsOf = (scheme: Scheme): Preset[] => order[scheme];
/** The preset drawn in a scheme: the one chosen or its pair. Undefined for a name that is none. */
export function presetIn(chosen: string | undefined, scheme: Scheme): Preset | undefined {
  const pair = pairs.find((one) => (one as readonly string[]).includes(chosen ?? ''));
  return pair?.[scheme === 'dark' ? 0 : 1];
}

export const ranges = { blur: [0, 40], veil: [0, 0.9], saturation: [0.4, 1.6] } as const;
const within = (value: number, [least, most]: readonly [number, number]) => Math.min(Math.max(value, least), most);

/** The darkest and the lightest of a picture, from 0 to 255 and leaving out a few points, and whether it has much detail, which fights the text. */
export type Legibility = { darkest: number; lightest: number; isBusy: boolean };
/** The sides of the two small copies a picture is measured in, as four bytes a point. */
export const MEASURED = { coarse: 24, fine: 96 };
export function legibilityOf(coarse: ArrayLike<number>, fine: ArrayLike<number>): Legibility {
  const grays = Array.from({ length: MEASURED.coarse ** 2 }, (_, at) => 0.299 * coarse[at * 4]! + 0.587 * coarse[at * 4 + 1]! + 0.114 * coarse[at * 4 + 2]!).sort((one, other) => one - other);
  let difference = 0;
  for (let row = 0; row < MEASURED.fine; row += 1)
    for (let column = 0; column < MEASURED.fine - 1; column += 1)
      for (let channel = 0; channel < 3; channel += 1) {
        const at = (row * MEASURED.fine + column) * 4 + channel;
        difference += Math.abs(fine[at]! - fine[at + 4]!);
      }
  return { darkest: grays[Math.floor(grays.length * 0.05)]!, lightest: grays[Math.floor(grays.length * 0.95)]!, isBusy: difference / (MEASURED.fine * (MEASURED.fine - 1) * 3) > 14 };
}

const gray = (level: number) => `#${Math.round(level).toString(16).padStart(2, '0').repeat(3)}`;
const TEXT = { light: '#1d1d1f', dark: '#f2f2f4' };
/** The least veil that keeps the text at 4.5 to 1 over the worst of the picture. */
function leastVeil({ darkest, lightest }: Legibility, scheme: Scheme, window: string): number {
  const worst = gray(scheme === 'dark' ? lightest : darkest);
  for (let step = 0; step < 90; step += 1) if (contrast(TEXT[scheme], laid(worst, window, step / 100)) >= 4.5) return step / 100;
  return 0.9;
}

type Chosen = Pick<Preferences, 'appearance.theme' | 'appearance.tint' | 'appearance.background.blur' | 'appearance.background.veil' | 'appearance.background.saturation'>;
/** How the picture is drawn. What the person chose is kept as it is, so it comes back with a picture that asks for less. */
export function backgroundLook(chosen: Chosen, legibility: Legibility | undefined, scheme: Scheme) {
  const { window } = surfacesOf(chosen, scheme);
  const least = { blur: legibility?.isBusy ? 10 : 0, veil: legibility ? leastVeil(legibility, scheme, window) : 0 };
  return {
    window,
    least,
    blur: Math.max(within(chosen['appearance.background.blur'], ranges.blur), least.blur),
    veil: Math.max(within(chosen['appearance.background.veil'], ranges.veil), least.veil),
    saturation: within(chosen['appearance.background.saturation'], ranges.saturation),
  };
}
