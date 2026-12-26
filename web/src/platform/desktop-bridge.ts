import type { TrayFace } from '../core/tray/icon.ts';
import type { TrayLine } from '../core/tray/item.ts';

// What the page can ask of the desktop app around it, and nothing else. `desktop/` implements it and checks every message; this file has only types.

export type DesktopItem = 'line' | { heading: string } | (Omit<TrayLine, 'items' | 'run' | 'key'> & { items?: DesktopItem[]; /** What is told back when it is picked. */ id?: string });
export type SettingsPane = 'notifications' | 'fullDiskAccess' | 'screenRecording';

/** What a combination of keys does in any app. */
export type GlobalKey = 'keepAwake' | 'call' | 'mute' | 'hangUp' | 'dictate';

export type DesktopCommand =
  | { do: 'show' }
  /** Puts a text in the clipboard, which a page that is not in front cannot. */
  | { do: 'copy'; text: string }
  | { do: 'badge'; count: number }
  | { do: 'hold'; system: boolean; screen: boolean }
  | { do: 'tray'; face: TrayFace; items: DesktopItem[] }
  | { do: 'globalKeys'; keys: Partial<Record<GlobalKey, string>> }
  | { do: 'openAtLogin'; on: boolean }
  | { do: 'openSettings'; pane: SettingsPane };

export type DesktopAnswers = {
  openAtLogin: boolean;
  /** Of the last ones asked for, the ones another app has. */
  refusedKeys: GlobalKey[];
  /** What macOS says this app may do, which an agent it starts may too. Undefined when it does not say. */
  agentPermissions: { fullDiskAccess?: boolean; screenRecording?: boolean };
};

export type DesktopBridge = {
  mac: boolean;
  /** An installed app, and not one run from a clone. */
  installed: boolean;
  send: (command: DesktopCommand) => void;
  ask: <Question extends keyof DesktopAnswers>(question: Question) => Promise<DesktopAnswers[Question]>;
  /** Where a file or a folder the person gave the page is; empty for one that is on no disk. */
  pathOf: (file: File) => string;
  /** An item of the tray was picked, or the keys `keys/<name>` pressed. */
  onPick: (listener: (id: string) => void) => void;
};

declare global {
  interface Window {
    /** Only in the desktop app. */
    carrierDesktop?: DesktopBridge;
  }
}
