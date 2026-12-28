/** What a line has before its words. The page says what it means; the app has the drawing of each. */
export type TrayIcon =
  | 'needsYou' | 'working' | 'unread' | 'quiet'
  | 'new' | 'scratch' | 'cup' | 'cupFull' | 'lengths' | 'settings'
  | 'fleetRunning' | 'fleetStopped' | 'start' | 'pause' | 'check' | 'stop'
  | 'epicNeedsYou' | 'epicRunning' | 'epicWaiting' | 'epicReady'
  | 'call' | 'hangUp' | 'mic' | 'micOff' | 'conversation' | 'allow' | 'reject'
  | 'copy' | 'history' | 'transcript' | 'list'
  | 'window' | 'about' | 'quit';

export type TrayKeys = 'CommandOrControl+O' | 'CommandOrControl+,' | 'CommandOrControl+Q';

export type TrayLine = {
  label: string;
  icon?: TrayIcon;
  /** Beside the label, quieter: the project of a session. */
  beside?: string;
  /** Under the label. */
  detail?: string;
  checked?: boolean;
  items?: TrayItem[];
  keys?: TrayKeys;
  run?: () => void;
  /** Which one it is, where the label does not say. */
  key?: string;
  /** What the app does by itself, also when the page does not answer. */
  role?: 'open' | 'about' | 'quit';
};
export type TrayItem = 'line' | { heading: string } | TrayLine;
