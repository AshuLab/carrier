import { execFile } from 'node:child_process';
import { closeSync, openSync } from 'node:fs';
import { homedir } from 'node:os';
import { join } from 'node:path';
import { app, shell, systemPreferences } from 'electron';
import type { DesktopAnswers, SettingsPane } from '../../../web/src/platform/desktop-bridge.ts';

// What macOS lets the app do, read as the Mac app does (docs/macos/onboarding.md). Reading asks for nothing and shows no question.

const panes: Record<SettingsPane, string> = {
  microphone: 'x-apple.systempreferences:com.apple.preference.security?Privacy_Microphone',
  accessibility: 'x-apple.systempreferences:com.apple.preference.security?Privacy_Accessibility',
  sharing: 'x-apple.systempreferences:com.apple.Sharing-Settings.extension',
  notifications: 'x-apple.systempreferences:com.apple.Notifications-Settings.extension',
  fullDiskAccess: 'x-apple.systempreferences:com.apple.preference.security?Privacy_AllFiles',
  screenRecording: 'x-apple.systempreferences:com.apple.preference.security?Privacy_ScreenCapture',
};
/** An app is in the list of Accessibility only once it asked. */
const askAccessibility = () => systemPreferences.isTrustedAccessibilityClient(true);
export function openPane(pane: SettingsPane): void {
  if (pane === 'accessibility') askAccessibility();
  void shell.openExternal(panes[pane]).catch(() => {});
}
/** The system asks the first time, and only answers from then on. */
export const askMicrophone = async () => process.platform !== 'darwin' || systemPreferences.askForMediaAccess('microphone');

/** macOS ties the permission to one build of the app, and after an update it reads as on and is not. Taking this app out of the list and asking again puts it right. */
export function resetAccessibility(): void {
  const facts = join(app.getPath('exe'), '..', '..', 'Info.plist');
  execFile('/usr/bin/plutil', ['-extract', 'CFBundleIdentifier', 'raw', facts], (error, name) => {
    if (error !== null || name.trim() === '') return void askAccessibility(); // with no name it would take every app out
    execFile('/usr/bin/tccutil', ['reset', 'Accessibility', name.trim()], () => void askAccessibility());
  });
}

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

const microphoneIs = { granted: 'allowed', 'not-determined': 'notAsked', denied: 'denied', restricted: 'denied', unknown: 'unknown' } as const;
export const permissions = (): DesktopAnswers['permissions'] =>
  process.platform === 'darwin'
    ? { microphone: microphoneIs[systemPreferences.getMediaAccessStatus('microphone')], accessibility: systemPreferences.isTrustedAccessibilityClient(false), fullDiskAccess: canReadAll(), screenRecording: systemPreferences.getMediaAccessStatus('screen') === 'granted' }
    : {};
