import { voiceBands } from '../../../src/client/audio/bands.ts';

/** An `AnalyserNode` says a full tone some 13 dB lower than it is. */
const OFFSET = 13.5;

/** How strong each band of what goes through a node is, read when it is asked. Nothing is measured until then. */
export function voiceMeter(context: AudioContext, node: AudioNode): () => number[] {
  let read: (() => number[]) | undefined;
  return () => {
    if (read === undefined) {
      const analyser = new AnalyserNode(context, { fftSize: context.sampleRate > 30_000 ? 2048 : 1024, smoothingTimeConstant: 0 });
      node.connect(analyser);
      const spectrum = new Float32Array(analyser.frequencyBinCount);
      const bands = voiceBands(context.sampleRate);
      read = () => {
        analyser.getFloatFrequencyData(spectrum);
        return bands(spectrum.map((level) => level + OFFSET), Date.now());
      };
    }
    return read();
  };
}
