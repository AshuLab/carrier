import type { AskMachine } from '../../connection/machine.ts';
import type { Hosts } from '../../core/app/hosts.ts';
import type { Navigation } from '../../core/app/navigation.ts';
import type { ServerSwitch } from '../../core/app/server-switch.ts';
import type { OfflineCopies } from '../../../../src/client/base/copies.ts';
import type { DeviceList } from '../../core/audio/device-list.ts';
import type { DeviceTest } from '../../core/audio/device-test.ts';
import type { AudioModels } from '../../../../src/client/audio/models.ts';
import type { Calls } from '../../../../src/client/call/call.ts';
import type { VoiceSample } from '../../core/call/sample.ts';
import type { Dictation } from '../../core/dictation/dictation.ts';
import type { RecordingPlayer } from '../../core/dictation/recording.ts';
import type { DictationSounds } from '../../core/dictation/sounds.ts';
import type { EpicActions } from '../../core/fleet/epics/actions.ts';
import type { Fleet } from '../../core/fleet/fleet.ts';
import type { Checks } from '../../core/machine/checks.ts';
import type { Onboarding } from '../../core/onboarding/onboarding.ts';
import type { Background } from '../../core/preferences/background-store.ts';
import type { Platform } from '../../core/preferences/capabilities.ts';
import type { PreferencesStore } from '../../../../src/client/preferences/preferences.ts';
import type { Settings } from '../../core/settings/settings.ts';
import type { Desktop } from '../../desktop.ts';

/** What the app has that a page of Settings shows or changes. */
export type SettingsParts = {
  hosts: Hosts;
  where: Navigation;
  preferences: PreferencesStore;
  background: Background;
  copies: OfflineCopies;
  platform: Platform;
  permission: { mayNotify(): boolean; askToNotify(): Promise<boolean>; /** Shows one, to see how it looks. */ test(): void };
  /** Only in the desktop app. */
  desktop?: Desktop;
  firstRun: Onboarding;
  checks: Checks;
  ask: AskMachine;
  audio: { list: DeviceList; test: DeviceTest };
  models: AudioModels;
  dictation: Dictation;
  recording: RecordingPlayer;
  sounds?: DictationSounds;
  calls: Calls;
  voiceSample: VoiceSample;
  fleet: Fleet;
  epics: EpicActions;
  /** The sessions service of this machine. */
  server: ServerSwitch;
};
export type SettingsProps = SettingsParts & {
  /** What is open in the page: the parts of `settingsPath` after it. */
  inside: string[];
  /** Goes to a page, or to what is in one. */
  open(path: string): void;
  /** The settings of this machine's host. */
  settings: Settings;
};
