import { SILENT, type VoiceLevels } from '../audio/levels.ts';

/** How long it takes to go up to a louder voice, and to let go of it, in seconds. */
const [ATTACK, RELEASE] = [0.03, 0.2];
const BREATH = 4.2;

/** The light round a box that listens, frame by frame: how thick its line is, where its arc is in degrees, how loud the voice is and how far it swells with its breath in silence. The numbers are the Mac app's (`DictationIndicator`). */
export function haloMotion() {
  let shown = SILENT;
  let last: number | undefined;
  let [turn, drift] = [0, 0];
  return (heard: VoiceLevels, now: number, moves: boolean) => {
    const seconds = Math.min(0.1, Math.max(0, (now - (last ?? now)) / 1000));
    last = now;
    const follow = (from: number, to: number) => from + (to - from) * (1 - Math.exp(-seconds / (to > from ? ATTACK : RELEASE)));
    shown = { overall: follow(shown.overall, heard.overall), mid: follow(shown.mid, heard.mid), high: follow(shown.high, heard.high) };
    const { overall: voice, mid, high } = shown;
    if (moves) {
      turn = (turn + seconds * (6 + 150 * voice)) % 360;
      drift += seconds * (0.9 + 3 * mid);
    }
    const swell = (moves ? 0.5 + 0.5 * Math.sin(((now / 1000) * 2 * Math.PI) / BREATH) : 0.5) * (1 - voice);
    const line = 1.3 + 0.7 * swell + (moves ? 2.4 * voice + 0.45 * (mid + high) * Math.sin(drift * 6) : 0);
    return { line, turn: moves ? turn : 200, voice, swell };
  };
}
