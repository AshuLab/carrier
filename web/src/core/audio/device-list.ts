import { store } from '../../../../src/client/base/store.ts';
import type { PreferencesStore } from '../../../../src/client/preferences/preferences.ts';
import { audioChoice, choiceText, type AudioChoice } from '../../../../src/client/audio/choices.ts';
import type { AudioSide, AudioUse, DevicesNow, Hardware } from '../../../../src/client/audio/devices.ts';

/** What there is to choose from for a microphone or a speaker. */
export type DeviceRow = {
  devices: AudioChoice[];
  /** The one the person picked; none is the system's. */
  picked?: AudioChoice;
  /** It is not connected, and the system's is used. */
  isMissing: boolean;
  /** The name of the system's own one, when it is told. */
  system?: string;
};

/** The microphones and speakers of this machine, and which is used for what (the Mac app's `AudioTab.swift`). A browser gives no names before the person allows the microphone, so then there are none. */
export function deviceList({ hardware, preferences }: { hardware: Hardware; preferences: PreferencesStore }) {
  const { state, set, subscribe } = store<DevicesNow>({ input: [], output: [], system: {} });
  const refresh = async () => set(await hardware.read().catch(() => state()));
  return {
    state,
    subscribe,
    start: () => {
      hardware.watch(() => void refresh());
      return refresh();
    },
    /** The microphone was opened: the names may be told from now on. */
    refresh,
    row: (side: AudioSide, use: AudioUse): DeviceRow => {
      const { [side]: devices, system } = state();
      const picked = audioChoice(preferences.state(), side, use);
      return { devices, picked, isMissing: devices.length > 0 && picked !== undefined && devices.every(({ id }) => id !== picked.id), system: system[side] };
    },
    /** Picks one for a use, or for both while they share it; undefined goes back to the system's. */
    pick: (side: AudioSide, use: AudioUse, device: AudioChoice | undefined) => {
      const name = preferences.state()['audio.shared'] ? (`audio.${side}` as const) : (`audio.${use}.${side}` as const);
      preferences.set(name, device === undefined ? '' : choiceText(device));
    },
  };
}
export type DeviceList = ReturnType<typeof deviceList>;
