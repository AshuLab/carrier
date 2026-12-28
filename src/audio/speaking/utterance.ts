import type { Mouth } from '../engines/engine.ts';
import { encodeSound } from '../pcm.ts';

/** The longest piece of sound in one line, in seconds. */
const longestPiece = 0.5;

type What = Parameters<Mouth['say']>[0];

/**
 * Says one text, its sound told in pieces; resolves with whether it was made whole, at once when `signal` hushes it, even while it waits its turn.
 * The order of utterances is the Mouth's own (`loaded.ts`: one at a time, in the order asked).
 */
export async function utter(mouth: Promise<Mouth>, what: What, signal: AbortSignal, sound: (base64: string, rate: number) => void): Promise<boolean> {
  const hushed = new Promise<void>((resolve) => (signal.aborted ? resolve() : signal.addEventListener('abort', () => resolve(), { once: true })));
  const said = mouth.then((loaded) =>
    loaded.say(
      what,
      (samples) => {
        const most = Math.floor(loaded.rate * longestPiece);
        for (let at = 0; at < samples.length && signal.aborted === false; at += most) sound(encodeSound(samples.subarray(at, at + most)), loaded.rate);
      },
      signal,
    ),
  );
  await Promise.race([said, hushed]);
  return signal.aborted === false;
}
