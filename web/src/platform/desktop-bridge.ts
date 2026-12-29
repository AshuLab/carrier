import type { Delivered } from '../core/dictation/dictation.ts';
import type { PermissionState } from '../core/onboarding/onboarding.ts';
import type { TrayFace } from '../core/tray/icon.ts';
import type { TrayLine } from '../core/tray/item.ts';

// What the page can ask of the desktop app around it, and nothing else. `desktop/` implements it and checks every message; this file has types and the name of a window.

export type DesktopItem = 'line' | { heading: string } | (Omit<TrayLine, 'items' | 'run' | 'key'> & { items?: DesktopItem[]; /** What is told back when it is picked. */ id?: string });
/** What the system does by itself for an item of the menu bar. */
export type AppMenuRole = 'about' | 'services' | 'hide' | 'hideOthers' | 'unhide' | 'quit' | 'close' | 'undo' | 'redo' | 'cut' | 'copy' | 'paste' | 'selectAll' | 'zoomIn' | 'zoomOut' | 'resetZoom' | 'togglefullscreen' | 'minimize' | 'zoom' | 'front';
/** `keys` as the page writes them, `mod+alt+k`. One with no `id` and no role is dimmed. */
export type AppMenuRow = 'line' | { label: string; keys?: string; role?: AppMenuRole; /** Told back as `menu/<id>` when it is picked. */ id?: string };
export type AppMenu = { label: string; role?: 'window' | 'help'; items: AppMenuRow[] };
export type { Delivered };
export type SettingsPane = 'microphone' | 'accessibility' | 'notifications' | 'fullDiskAccess' | 'screenRecording' | 'sharing';

/** What a combination of keys does in any app. */
export type GlobalKey = 'keepAwake' | 'call' | 'mute' | 'hangUp' | 'dictate' | 'cancelDictation';

/** The name of the one window the page can open, which is over the other apps. */
export const FLOATING = 'carrier.floating';
export type FloatingPlace = 'top' | 'bottom' | 'topLeft' | 'topRight' | 'bottomLeft' | 'bottomRight';

export type DesktopCommand =
  | { do: 'show' }
  /** Puts a text in the clipboard, which a page that is not in front cannot. */
  | { do: 'copy'; text: string }
  /** Puts it where the cursor is in the app in front; the question `pasted` says how it went. */
  | { do: 'paste'; text: string }
  | { do: 'badge'; count: number }
  | { do: 'hold'; system: boolean; screen: boolean }
  | { do: 'tray'; face: TrayFace; items: DesktopItem[] }
  /** The menu bar, and the menu of the Dock icon. */
  | { do: 'menu'; menus: AppMenu[]; dock: AppMenuRow[] }
  | { do: 'globalKeys'; keys: Partial<Record<GlobalKey, string>>; /** The one that is told of too when its keys are let go, as `keys/<name>/up`. */ held?: 'dictate' }
  | { do: 'openAtLogin'; on: boolean }
  | { do: 'openSettings'; pane: SettingsPane }
  /** Takes the app out of the list of Accessibility and asks again. */
  | { do: 'resetAccessibility' }
  /** Shows the floating window, so big and in its place; `spot` is where the person left it. */
  | { do: 'float'; at: FloatingPlace; spot?: string; width: number; height: number }
  /** Lets what is behind the window through it, on a Mac. */
  | { do: 'translucent'; on: boolean }
  /** Whether the page's panels are cards, which have a margin over them: the window's buttons go in the middle of the bar. */
  | { do: 'cards'; on: boolean }
  /** One step of the app's own update. */
  | { do: 'update'; step: 'check' | 'download' | 'install' }
  /** What is written is kept: the answer to the picked `quitting`, which the app waits for. */
  | { do: 'saved' };

/** Where the update of the app stands. The picked `update` says that it changed. */
export type DesktopUpdate = { /** The app only says there is one, and the person puts it in place. */ isByHand?: boolean } & (
  | { is: 'none'; checkedAt?: number; /** The last look could not be made. */ isUnchecked?: boolean }
  | { is: 'available'; version: string; /** When it was released. */ date?: string; checkedAt: number }
  | { is: 'downloading'; version: string; percent: number }
  | { is: 'ready' | 'installing' | 'failed'; version: string }
);

export type DesktopAnswers = {
  /** Undefined for an app that does not update itself. */
  update: DesktopUpdate | undefined;
  openAtLogin: boolean;
  /** The accent of the system, `#rrggbb`. The picked `accent` says that it changed. */
  accent: string | undefined;
  /** Where the floating window is, to be kept. */
  floatingSpot: string;
  /** Of the last ones asked for, the ones another app has. */
  refusedKeys: GlobalKey[];
  /** What macOS says this app may do; the last two are for an agent it starts. Undefined when it does not say. */
  permissions: { microphone?: PermissionState; accessibility?: boolean; fullDiskAccess?: boolean; screenRecording?: boolean };
  /** Asks the person for it the first time. */
  microphone: boolean;
  /** How the last `paste` went. */
  pasted: Delivered;
};

export type DesktopBridge = {
  mac: boolean;
  /** An installed app, and not one run from a clone. */
  installed: boolean;
  send: (command: DesktopCommand) => void;
  ask: <Question extends keyof DesktopAnswers>(question: Question) => Promise<DesktopAnswers[Question]>;
  /** Where a file or a folder the person gave the page is; empty for one that is on no disk. */
  pathOf: (file: File) => string;
  /** An item of the tray or `menu/<id>` was picked, the keys `keys/<name>` pressed, `update` or `accent` changed, `floating` was dragged or the app is `quitting`. */
  onPick: (listener: (id: string) => void) => void;
};

declare global {
  interface Window {
    /** Only in the desktop app. */
    carrierDesktop?: DesktopBridge;
  }
}
