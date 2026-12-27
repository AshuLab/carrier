/** What the place this client runs in can do. A screen asks for one of these by name and never which place it is, so Electron is another list. */
export type Platform = {
  /** The machine's main modifier is ⌘ and not Ctrl. */
  mac: boolean;
  /** Dictation in any app. */
  globalDictation: boolean;
  /** Shortcuts that work with the client behind. */
  globalKeys: boolean;
  /** Knowing when the keys of a shortcut are let go. */
  heldKeys: boolean;
  /** What macOS lets the app do, and pasting in the app in front. */
  permissions: boolean;
  /** Holding the machine awake. */
  keepAwake: boolean;
  /** Opening by itself when the person logs in. */
  startAtLogin: boolean;
  /** The menu bar or the tray, and the badge of the app's icon. */
  menuBar: boolean;
  /** Every combination of keys: a browser keeps some for itself. */
  allKeys: boolean;
  /** A window that lets what is behind it through. */
  translucency: boolean;
  /** Updating itself. */
  updates: boolean;
};

/** A browser's tab. */
export const browserPlatform = (mac: boolean): Platform => ({ mac, globalDictation: false, globalKeys: false, heldKeys: false, permissions: false, keepAwake: false, startAtLogin: false, menuBar: false, allKeys: false, translucency: false, updates: false });

/** The desktop app. One run from a clone cannot be what the system opens at login, nor be replaced by a release; on a Mac the native app is the one that updates itself. */
export const desktopPlatform = (mac: boolean, installed: boolean): Platform => ({ ...browserPlatform(mac), globalKeys: true, heldKeys: mac, permissions: mac, keepAwake: true, startAtLogin: installed, menuBar: true, allKeys: true, translucency: mac, updates: installed && mac === false });

export type SettingsPage =
  | 'server' | 'hosts' | 'general' | 'appearance' | 'chat' | 'sidebar' | 'notifications' | 'keybindings' | 'audio' | 'dictation' | 'calls' | 'keepAwake' | 'permissions'
  | 'providers' | 'sessions' | 'projects' | 'watching' | 'roles' | 'identities' | 'behavior' | 'about';

/** Every page of Settings, in order. One that needs what the platform has not is written like the others and is not shown. */
const pages: { page: SettingsPage; needs?: keyof Platform }[] = [
  { page: 'server' }, { page: 'hosts' },
  { page: 'general' }, { page: 'appearance' }, { page: 'chat' }, { page: 'sidebar' }, { page: 'notifications' }, { page: 'keybindings' }, { page: 'audio' }, { page: 'dictation' }, { page: 'calls' }, { page: 'keepAwake', needs: 'keepAwake' }, { page: 'permissions', needs: 'permissions' },
  { page: 'providers' }, { page: 'sessions' }, { page: 'projects' },
  { page: 'watching' }, { page: 'roles' }, { page: 'identities' }, { page: 'behavior' },
  { page: 'about' },
];
export const settingsPages = (platform: Platform): SettingsPage[] => pages.filter(({ needs }) => needs === undefined || platform[needs]).map(({ page }) => page);
