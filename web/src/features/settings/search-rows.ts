import * as copy from '../../../../src/client/copy/copy.generated.ts';
import type { SettingsPage } from '../../core/preferences/capabilities.ts';

const locale = navigator.language;
export type SearchRow = { page: SettingsPage; /** The screen of the page it is in. */ inside?: string; title: string; /** Only the desktop app draws it. */ desktop?: true };
const rows = (path: string, titles: string[], desktop?: true): SearchRow[] => {
  const [page, inside] = path.split('/') as [SettingsPage, string?];
  return titles.map((title) => ({ page, inside, title, desktop }));
};

/** The settings the search finds by their title, which is the one the page draws. */
export const searchRows: SearchRow[] = [
  ...rows('server', [copy.serverShareTitle(locale), copy.serverMobileTitle(locale), copy.serverSSHTitle(locale), copy.serverDevicesTitle(locale), copy.serverMapView(locale), copy.serverStartupTitle(locale), copy.engineServerStartOnOpenTitle(locale), copy.engineGroupPrograms(locale), copy.serverShareTailscaleTitle(locale)]),
  ...rows('server/programs', [copy.engineGroupEnvironment(locale)]),
  ...rows('server/devices', [copy.serverShareTokenTitle(locale)]),
  ...rows('behavior', [copy.engineStartOnOpenTitle(locale)], true),
  ...rows('server/mobile', [copy.serverCodeLinkTitle(locale)]),
  ...rows('hosts', [copy.serversAddSheetTitle(locale)]),
  ...rows('general', [copy.generalTimeFormat(locale), copy.generalClock(locale), copy.storageCache(locale), copy.storageLimit(locale)]),
  ...rows('general', [copy.generalOpenAtLogin(locale), copy.generalAnimate(locale), copy.generalListEpics(locale)], true),
  ...rows('appearance', [copy.appearanceTheme(locale), copy.appearanceColorScheme(locale), copy.appearanceAccent(locale), copy.appearanceTint(locale), copy.appearanceTextSize(locale), copy.appearanceDensity(locale), copy.appearanceCards(locale), copy.appearanceCardBorder(locale), copy.appearanceSurfaces(locale), copy.appearanceSidebar(locale), copy.appearanceBackgroundImage(locale), copy.appearanceBackgroundPresets(locale), copy.appearanceBackgroundBlur(locale), copy.appearanceBackgroundVeil(locale), copy.appearanceBackgroundSaturation(locale), copy.appearanceIconSet(locale), copy.appearanceIconWeight(locale), copy.appearanceFileIconSet(locale), copy.appearanceByShape(locale), copy.appearanceFont(locale), copy.appearanceLigatures(locale), copy.appearanceSize(locale), copy.appearanceLineHeight(locale), copy.appearanceWrap(locale), copy.appearanceLineNumbers(locale)]),
  ...rows('chat', [copy.chatSettingsSendWith(locale), copy.chatSettingsWhileWorking(locale), copy.chatSettingsCheckSpelling(locale), copy.chatSettingsFollowOutput(locale), copy.chatSettingsOpenFailed(locale), copy.chatSettingsDiffStyle(locale), copy.chatSettingsOutputLength(locale), copy.chatSettingsShowReasoning(locale), copy.chatSettingsFooterShows(locale), copy.chatSettingsFooterNumbers(locale), copy.chatSettingsFooterDuration(locale), copy.chatSettingsFooterTime(locale), copy.chatSettingsTextSize(locale), copy.chatSettingsLineSpacing(locale), copy.chatSettingsMessageSpacing(locale), copy.chatSettingsMessageWidth(locale), copy.chatSettingsAskBeforeDeleting(locale)]),
  ...rows('sidebar', [copy.sessionsSortBy(locale), copy.sidebarSettingsSortArchive(locale), copy.sidebarGroupEpicsBy(locale), copy.sidebarSettingsHostStyle(locale), copy.sidebarSettingsProjectIcon(locale), copy.sidebarSettingsBranch(locale), copy.sidebarSettingsPullRequest(locale), copy.sidebarSettingsLinesChanged(locale), copy.sidebarSettingsProviders(locale), copy.sidebarSettingsAge(locale)]),
  ...rows('notifications', [copy.notificationsNeedsAttention(locale), copy.notificationsChatDone(locale), copy.notificationsChatFailed(locale), copy.notificationsReady(locale), copy.notificationsProblem(locale), copy.notificationsOnlyAway(locale), copy.notificationsSound(locale), copy.notificationsRemind(locale), copy.notificationsQuiet(locale)]),
  ...rows('notifications', [copy.notificationsDock(locale)], true),
  ...rows('audio', [copy.audioTest(locale), copy.audioPlay(locale), copy.audioShared(locale)]),
  ...rows('dictation', [copy.dictationSwitch(locale)]),
  ...rows('dictation/recognition', [copy.dictationLanguage(locale), copy.dictationKeepReady(locale)]),
  ...rows('dictation/global', [copy.dictationAnyApp(locale), copy.dictationShortcutTitle(locale), copy.dictationWidgetStyle(locale), copy.dictationWidgetTheme(locale), copy.dictationLiveText(locale), copy.dictationPosition(locale)], true),
  ...rows('dictation/cleanup', [copy.cleanupGroupToggle(locale), copy.cleanupGroupPrompt(locale)]),
  ...rows('dictation/sounds', [copy.dictationVolume(locale)], true),
  ...rows('dictation/history', [copy.dictationKeepText(locale), copy.dictationKeepAudio(locale), copy.dictationDeleteAudio(locale)]),
  ...rows('dictation/statistics', [copy.dictationTypingSpeed(locale), copy.dictationResetStats(locale)]),
  ...rows('calls', [copy.callsProvider(locale), copy.callsModel(locale), copy.callsVoice(locale), copy.callsLanguage(locale), copy.callsHistory(locale)]),
  ...rows('calls', [copy.callsShortcutMute(locale), copy.callsHangUp(locale), copy.callsWidgetShown(locale), copy.callsWidgetText(locale), copy.callsWidgetPlace(locale)], true),
  ...rows('keepAwake', [copy.awakeRowLength(locale), copy.awakeRowShortcut(locale), copy.awakeRowAgents(locale), copy.awakeRowGrace(locale), copy.awakeRowBattery(locale), copy.awakeRowScreen(locale), copy.awakeRowNotify(locale)]),
  ...rows('permissions', [copy.dictationItemMicrophone(locale), copy.dictationItemAccessibility(locale), copy.permissionsFullDiskAccess(locale), copy.permissionsScreenRecording(locale)], true),
  ...rows('providers', [copy.providersInUse(locale), copy.providersTitlesTitle(locale)]),
  ...rows('sessions', [copy.sessionsSettingsStartsWith(locale), copy.sessionsSettingsWorkIn(locale), copy.sessionsSettingsStartFrom(locale), copy.sessionsSettingsInstructions(locale), copy.sessionsSettingsSleepAfter(locale), copy.sessionsSettingsScratch(locale)]),
  ...rows('identities', [copy.engineProfileTitle(locale)]),
  ...rows('behavior', [copy.engineConfirmStopTitle(locale), copy.behaviorPollTitle(locale), copy.behaviorConcurrentTitle(locale), copy.behaviorReviewsTitle(locale), copy.behaviorLeadTitle(locale), copy.behaviorRetriesTitle(locale), copy.behaviorRunTimeTitle(locale), copy.behaviorFinishedTitle(locale), copy.behaviorTimeoutTitle(locale), copy.behaviorLogTitle(locale)]),
  ...rows('about', [copy.aboutRowCheck(locale), copy.aboutRowInstall(locale), copy.aboutRowDelay(locale)], true),
];
