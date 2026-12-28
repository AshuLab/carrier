import { macScript } from './mac-script.ts';

const bits: Record<string, number> = { shift: 17, ctrl: 18, alt: 19, mod: 20 };
/** As long as a dictation can be held. */
const MOST_MS = 3_600_000;

export const modifierMask = (combo: string) => combo.split('+').reduce((mask, part) => (part in bits ? mask | (1 << bits[part]!) : mask), 0);

/** Waits until one of the modifiers of a combination is let go: Electron says when keys go down and never when they come up. */
export const keysUp = (combo: string) =>
  macScript(`ObjC.import('CoreGraphics'); const all = ${modifierMask(combo)}; while ((Number($.CGEventSourceFlagsState(0)) & all) === all) delay(0.02);`, '', MOST_MS);
