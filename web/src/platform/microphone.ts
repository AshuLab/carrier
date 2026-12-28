/// <reference types="vite/client" />
import { HEARD_RATE, type Microphone } from '../../../src/client/audio/devices.ts';
import { resampler } from '../core/audio/resample.ts';
import * as copy from '../../../src/client/copy/copy.generated.ts';
import { voiceMeter } from './voice-meter.ts';
// a file of its own: the page's policy loads no script from a `data:` or `blob:` address
import worklet from './capture.worklet.js?url&no-inline';

function microphoneError(cause: unknown): Error {
  const { name, message } = cause as Error;
  const locale = navigator.language;
  if (name === 'NotAllowedError' || name === 'SecurityError') return new Error(copy.dictationFailMicrophoneBlocked(locale));
  if (name === 'NotFoundError' || name === 'OverconstrainedError') return new Error(copy.dictationFailNoAudioInput(locale));
  return new Error(copy.dictationFailMicrophoneCouldNotStart(locale, { detail: message }));
}

/** The microphone, with the echo of what the page plays taken out of it. */
export const openMicrophone: Microphone = async (device, on) => {
  let stream: MediaStream | undefined;
  let context: AudioContext | undefined;
  const close = () => {
    for (const track of stream?.getTracks() ?? []) track.stop();
    if (context?.state !== 'closed') void context?.close();
  };
  try {
    stream = await navigator.mediaDevices.getUserMedia({
      audio: { echoCancellation: true, noiseSuppression: true, autoGainControl: true, channelCount: 1, ...(device && { deviceId: { ideal: device.id } }) },
    });
    // at the device's own rate: not every browser takes a microphone at another one
    context = new AudioContext();
    await context.audioWorklet.addModule(worklet);
    const node = new AudioWorkletNode(context, 'carrier-capture', { numberOfOutputs: 0 });
    const resample = resampler(context.sampleRate, HEARD_RATE);
    node.port.onmessage = ({ data }: MessageEvent<Float32Array>) => on.sound(resample(data));
    const source = context.createMediaStreamSource(stream);
    source.connect(node);
    for (const track of stream.getAudioTracks()) track.onended = on.lost;
    await context.resume();
    return { bands: voiceMeter(context, source), close };
  } catch (error) {
    close();
    throw microphoneError(error);
  }
};
