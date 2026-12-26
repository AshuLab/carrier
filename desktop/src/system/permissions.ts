import { closeSync, openSync } from 'node:fs';
import { homedir } from 'node:os';
import { join } from 'node:path';
import { shell, systemPreferences } from 'electron';
import type { DesktopAnswers, SettingsPane } from '../../../web/src/platform/desktop-bridge.ts';

// What macOS lets the app do, read as the Mac app does (docs/macos/onboarding.md): nothing is asked for and no question shows.

const panes: Record<SettingsPane, string> = {
  notifications: 'x-apple.systempreferences:com.apple.Notifications-Settings.extension',
  fullDiskAccess: 'x-apple.systempreferences:com.apple.preference.security?Privacy_AllFiles',
  screenRecording: 'x-apple.systempreferences:com.apple.preference.security?Privacy_ScreenCapture',
};
export const openPane = (pane: SettingsPane) => void shell.openExternal(panes[pane]).catch(() => {});

/** macOS does not tell, so it opens what only an app with it can, and reads nothing. Undefined when neither place says. */
export function canReadAll(places = [join(homedir(), 'Library/Safari'), '/Library/Application Support/com.apple.TCC/TCC.db']): boolean | undefined {
  for (const place of places) {
    try {
      closeSync(openSync(place, 'r'));
      return true;
    } catch (error) {
      if (['EPERM', 'EACCES'].includes((error as NodeJS.ErrnoException).code ?? '')) return false;
    }
  }
  return undefined;
}

export const agentPermissions = (): DesktopAnswers['agentPermissions'] => (process.platform === 'darwin' ? { fullDiskAccess: canReadAll(), screenRecording: systemPreferences.getMediaAccessStatus('screen') === 'granted' } : {});
