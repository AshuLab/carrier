import type { AudioChoice } from '../../../src/client/audio/choices.ts';
import type { AudioSide, Hardware } from '../../../src/client/audio/devices.ts';

/** Chromium also lists the system's own one under these names, beside the device itself. */
const aliases = ['default', 'communications'];
/** It adds to a name how it is connected, which macOS does not say: " (Built-in)", " (Bluetooth)", " (05ac:110b)". */
const plain = (label: string) => label.replace(/ \((?:Built-in|Bluetooth|Virtual|[0-9a-f]{4}:[0-9a-f]{4})\)$/i, '');

export const audioHardware: Hardware = {
  read: async () => {
    const all = await navigator.mediaDevices.enumerateDevices();
    const of = (kind: MediaDeviceKind): { devices: AudioChoice[]; system?: string } => {
      const mine = all.filter((one) => one.kind === kind);
      const devices = mine.flatMap(({ deviceId, label }) => (deviceId === '' || label === '' || aliases.includes(deviceId) ? [] : [{ id: deviceId, name: plain(label) }]));
      const alias = mine.find(({ deviceId }) => deviceId === 'default')?.label; // "Default - MacBook Pro Speakers", in the browser's language
      return { devices, system: alias && devices.find(({ name }) => plain(alias).endsWith(name))?.name };
    };
    const sides: Record<AudioSide, ReturnType<typeof of>> = { input: of('audioinput'), output: of('audiooutput') };
    return { input: sides.input.devices, output: sides.output.devices, system: { input: sides.input.system, output: sides.output.system } };
  },
  watch: (changed) => navigator.mediaDevices.addEventListener('devicechange', changed),
};
