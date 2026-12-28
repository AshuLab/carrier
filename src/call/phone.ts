import type { Microphone, Speaker } from '../../web/src/core/audio/devices.ts';
import { decodeSound, encodeSound } from '../audio/pcm.ts';
import type { CallNotice } from './requests.ts';

/** The phone as the microphone and the speaker of a call. What sounds there is reckoned from what it was given: the phone plays it as it arrives. */
export function phoneAudio(send: (notice: CallNotice) => void) {
  let hears: ((samples: Float32Array) => void) | undefined;
  let since = 0;
  let end = 0;
  const hush = () => {
    end = 0;
    send({ event: 'hush' });
  };
  const microphone: Microphone = async (_device, on) => {
    hears = on.sound;
    return { bands: () => [], close: () => (hears = undefined) };
  };
  const speaker: Speaker = async () => ({
    play: (samples, rate) => {
      if (samples.length === 0) return;
      const now = Date.now();
      if (end <= now) since = end = now;
      end += (samples.length / rate) * 1000;
      send({ event: 'sound', sound: encodeSound(samples), rate });
    },
    endsAt: () => end,
    soundingSince: () => (end > Date.now() ? since : undefined),
    bands: () => [],
    hush,
    duck: (on) => send({ event: 'duck', on }),
    close: hush,
  });
  return { microphone, speaker, hear: (sound: string) => hears?.(decodeSound(sound)) };
}
