import * as copy from '../../../../src/client/copy/copy.generated.ts';
import type { ShortcutCommand } from '../../core/preferences/shortcuts.ts';

const locale = navigator.language;
/** What each action of the keyboard is called, in Settings and in the palette. */
export const commandNames: Record<ShortcutCommand, string> = {
  sessions: copy.shortcutSessions(locale), carrier: copy.shortcutCarrier(locale), archive: copy.shortcutArchive(locale), back: copy.shortcutBack(locale), forward: copy.shortcutForward(locale),
  palette: copy.shortcutPalette(locale), quickOpen: copy.shortcutQuickOpen(locale), newSession: copy.shortcutNewSession(locale), newScratch: copy.shortcutNewScratch(locale),
  search: copy.shortcutSearch(locale), nextSession: copy.shortcutNextSession(locale), previousSession: copy.shortcutPreviousSession(locale), archiveSession: copy.shortcutArchiveSession(locale),
  focusBox: copy.shortcutFocusBox(locale), stopAgent: copy.shortcutStopAgent(locale), latestMessage: copy.shortcutLatestMessage(locale), foldTools: copy.shortcutFoldTools(locale),
  copyAnswer: copy.shortcutCopyAnswer(locale), takeSuggestion: copy.shortcutTakeSuggestion(locale), nextSuggestionTab: copy.shortcutNextSuggestionTab(locale),
  startOrStop: copy.shortcutStartOrStop(locale), pauseOrResume: copy.shortcutPauseOrResume(locale), checkNow: copy.shortcutCheckNow(locale),
};
