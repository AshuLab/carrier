import type { AppMenu, AppMenuRow } from '../../platform/desktop-bridge.ts';
import type { Command } from '../app/commands.ts';
import * as copy from '../../../../src/client/copy/copy.generated.ts';

// The menu bar of the desktop app and the menu of its Dock icon, the Mac app's (`App/MainMenu.swift`) but for terminals.

/** What only these menus do. */
export type MenuAction = 'checkForUpdates' | 'welcome' | 'help' | 'openWindow';
export type MenuFacts = { locale: string; mac: boolean; comboFor(command: Command): string | undefined; offersScratch: boolean; canUpdate: boolean };

type Name = Parameters<typeof copy.menuItem>[1]['which'];
const line = 'line';

export function appMenus({ locale, mac, comboFor, offersScratch, canUpdate }: MenuFacts): { menus: AppMenu[]; dock: AppMenuRow[] } {
  const t = (which: Name) => copy.menuItem(locale, { which });
  const runs = (command: Command, label: string): AppMenuRow => ({ label, id: command, keys: comboFor(command) });
  const does = (action: MenuAction, label: string, enabled = true): AppMenuRow => ({ label, ...(enabled && { id: action }) });
  const system = (role: Extract<AppMenuRow, { role?: unknown }>['role'], label: string): AppMenuRow => ({ label, role });
  const scratch = offersScratch ? [runs('newScratch', t('newScratch'))] : [];

  return {
    menus: [
      {
        label: copy.appName(locale),
        items: [
          system('about', t('aboutCarrier')), does('checkForUpdates', t('checkForUpdates'), canUpdate), does('welcome', t('welcome')), line,
          runs('settings', t('settings')), line,
          ...(mac ? [system('services', t('services')), line, system('hide', t('hideCarrier')), system('hideOthers', t('hideOthers')), system('unhide', t('showAll')), line] as const : []),
          system('quit', t('quitCarrier')),
        ],
      },
      {
        label: t('file'),
        items: [runs('newSession', t('newSession')), ...scratch, runs('nextSession', t('nextSession')), runs('previousSession', t('previousSession')), runs('archiveSession', t('archiveSession')), line, system('close', t('closeWindow'))],
      },
      {
        label: t('edit'),
        items: [system('undo', t('undo')), system('redo', t('redo')), line, system('cut', t('cut')), system('copy', t('copy')), system('paste', t('paste')), system('selectAll', t('selectAll')), line, runs('search', t('find'))],
      },
      {
        label: t('view'),
        items: [
          runs('sessions', t('sessions')), runs('carrier', copy.shortcutCarrier(locale)), runs('archive', t('archive')), line,
          runs('back', t('back')), runs('forward', t('forward')), line,
          runs('palette', t('commandPalette')), runs('quickOpen', t('quickOpen')), line,
          runs('sidebar', t('toggleSidebar')), runs('inspector', t('toggleInspector')), line,
          system('zoomIn', copy.terminalBiggerText(locale)), system('zoomOut', copy.terminalSmallerText(locale)), system('resetZoom', copy.terminalActualSize(locale)), line,
          system('togglefullscreen', t('enterFullScreen')),
        ],
      },
      {
        label: t('conversation'),
        items: [runs('focusBox', t('focusMessageBox')), runs('stopAgent', t('stopAgent')), runs('latestMessage', t('jumpToLatest')), runs('foldTools', t('foldTools')), runs('copyAnswer', t('copyAnswer'))],
      },
      { label: t('engine'), items: [runs('startOrStop', copy.shortcutStartOrStop(locale)), runs('pauseOrResume', copy.shortcutPauseOrResume(locale)), runs('checkNow', copy.shortcutCheckNow(locale))] },
      { label: t('window'), role: 'window', items: [system('minimize', t('minimize')), system('zoom', t('zoom')), ...(mac ? [line, system('front', t('bringAllToFront'))] as const : [])] },
      { label: t('help'), role: 'help', items: [does('help', t('carrierOnGitHub'))] },
    ],
    dock: [{ label: t('newSession'), id: 'newSession' }, ...scratch.map((): AppMenuRow => ({ label: t('newScratch'), id: 'newScratch' })), does('openWindow', t('openWindow'))],
  };
}
