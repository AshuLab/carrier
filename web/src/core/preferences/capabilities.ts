/** What the place this client runs in can do. A screen asks for one of these by name and never which place it is, so Electron is another list. */
export type Platform = {
  /** The machine's main modifier is ⌘ and not Ctrl. */
  mac: boolean;
  /** Dictation in any app, and shortcuts that work with the client behind. */
  globalDictation: boolean;
  /** Holding the machine awake. */
  keepAwake: boolean;
  /** Opening by itself when the person logs in. */
  startAtLogin: boolean;
  /** The menu bar or the tray, and the badge of the app's icon. */
  menuBar: boolean;
  /** Asking for Touch ID or the password. */
  lock: boolean;
  /** Every combination of keys: a browser keeps some for itself. */
  allKeys: boolean;
  /** Updating itself. */
  updates: boolean;
};

/** A browser's tab. */
export const browserPlatform = (mac: boolean): Platform => ({ mac, globalDictation: false, keepAwake: false, startAtLogin: false, menuBar: false, lock: false, allKeys: false, updates: false });

/** The desktop app. An app run from a clone cannot be what the system opens at login. */
export const desktopPlatform = (mac: boolean, installed: boolean): Platform => ({ ...browserPlatform(mac), keepAwake: true, startAtLogin: installed, menuBar: true, allKeys: true });

export type SettingsPage =
  | 'server' | 'hosts' | 'general' | 'appearance' | 'chat' | 'sidebar' | 'notifications' | 'keybindings' | 'audio' | 'dictation' | 'calls' | 'keepAwake'
  | 'providers' | 'sessions' | 'projects' | 'watching' | 'roles' | 'identities' | 'behavior' | 'about';

/** Every page of Settings, in order. One that needs what the platform has not is written like the others and is not shown. */
const pages: { page: SettingsPage; needs?: keyof Platform }[] = [
  { page: 'server' }, { page: 'hosts' },
  { page: 'general' }, { page: 'appearance' }, { page: 'chat' }, { page: 'sidebar' }, { page: 'notifications' }, { page: 'keybindings' }, { page: 'audio' }, { page: 'dictation' }, { page: 'calls' }, { page: 'keepAwake', needs: 'keepAwake' },
  { page: 'providers' }, { page: 'sessions' }, { page: 'projects' },
  { page: 'watching' }, { page: 'roles' }, { page: 'identities' }, { page: 'behavior' },
  { page: 'about' },
];
export const settingsPages = (platform: Platform): SettingsPage[] => pages.filter(({ needs }) => needs === undefined || platform[needs]).map(({ page }) => page);
