import type { Speaker } from '../../../src/client/audio/devices.ts';
import { voiceMeter } from './voice-meter.ts';

const DUCKED = 0.5;

/** Plays through one `AudioContext`, so the browser's echo canceller knows what sounds. */
export const openSpeaker: Speaker = async (device) => {
  const context = new AudioContext();
  const gain = context.createGain();
  gain.connect(context.destination);
  // one that is gone, or a browser that cannot choose, leaves the system's
  if (device) await (context as AudioContext & { setSinkId?: (id: string) => Promise<void> }).setSinkId?.(device.id).catch(() => {});
  await context.resume();
  const sources = new Set<AudioBufferSourceNode>();
  /** Where the last piece ends, on the context's clock. */
  let end = 0;
  let since = 0;
  const hush = () => {
    for (const source of sources) {
      source.onended = null;
      source.stop();
    }
    sources.clear();
    end = 0;
  };
  /** The moment, on the clock of `Date`, at which a time of the context is heard. */
  const heardAt = (time: number) => Date.now() + Math.max(0, time - context.currentTime + (context.outputLatency || context.baseLatency || 0)) * 1000;
  return {
    play: (samples, rate) => {
      if (samples.length === 0) return;
      const buffer = context.createBuffer(1, samples.length, rate);
      buffer.getChannelData(0).set(samples);
      const source = context.createBufferSource();
      source.buffer = buffer;
      source.connect(gain);
      const start = Math.max(end, context.currentTime);
      if (sources.size === 0) since = heardAt(start);
      sources.add(source);
      source.onended = () => void sources.delete(source);
      source.start(start);
      end = start + buffer.duration;
    },
    endsAt: () => heardAt(end),
    soundingSince: () => (sources.size > 0 ? since : undefined),
    bands: voiceMeter(context, gain),
    hush,
    duck: (on) => void (gain.gain.value = on ? DUCKED : 1),
    close: () => {
      hush();
      void context.close();
    },
  };
};
