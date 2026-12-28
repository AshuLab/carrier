import { systemPreferences } from 'electron';

const mac = process.platform === 'darwin';

/** `#rrggbb`, without how opaque it is; undefined where the system has none. */
export function systemAccent(): string | undefined {
  const color = systemPreferences.getAccentColor();
  return /^[\da-f]{6}/i.test(color) ? `#${color.slice(0, 6)}` : undefined;
}

/** Tells when the person chooses another. */
export function followAccent(changed: () => void) {
  if (mac) systemPreferences.subscribeNotification('AppleColorPreferencesChangedNotification', changed);
  else systemPreferences.on('accent-color-changed', changed);
}
