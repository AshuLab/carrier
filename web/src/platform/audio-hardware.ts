import type { AudioChoice } from '../core/audio/choices.ts';
import type { AudioSide, Hardware } from '../core/audio/devices.ts';

/** Chromium also lists the system's own one under these names, beside the device itself. */
const aliases = ['default', 'communications'];

export const audioHardware: Hardware = {
  read: async () => {
    const all = await navigator.mediaDevices.enumerateDevices();
    const of = (kind: MediaDeviceKind): { devices: AudioChoice[]; system?: string } => {
      const mine = all.filter((one) => one.kind === kind);
      const devices = mine.flatMap(({ deviceId, label }) => (deviceId === '' || label === '' || aliases.includes(deviceId) ? [] : [{ id: deviceId, name: label }]));
      const alias = mine.find(({ deviceId }) => deviceId === 'default')?.label; // "Default - MacBook Pro Speakers", in the browser's language
      return { devices, system: alias && devices.find(({ name }) => alias.endsWith(name))?.name };
    };
    const sides: Record<AudioSide, ReturnType<typeof of>> = { input: of('audioinput'), output: of('audiooutput') };
    return { input: sides.input.devices, output: sides.output.devices, system: { input: sides.input.system, output: sides.output.system } };
  },
  watch: (changed) => navigator.mediaDevices.addEventListener('devicechange', changed),
};
