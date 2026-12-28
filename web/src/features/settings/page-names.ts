import * as copy from '../../../../src/client/copy/copy.generated.ts';
import type { SettingsPage } from '../../core/preferences/capabilities.ts';
import type { PreferencePage } from '../../../../src/client/preferences/preferences.ts';

const locale = navigator.language;

export const pageNames: Record<SettingsPage, { title: string; detail: string }> = {
  server: { title: copy.settingsPageServer(locale), detail: copy.settingsPageServerDetail(locale) },
  hosts: { title: copy.settingsPageServers(locale), detail: copy.settingsPageServersDetail(locale) },
  providers: { title: copy.settingsPageProviders(locale), detail: copy.settingsPageProvidersDetail(locale) },
  sessions: { title: copy.settingsPageSessions(locale), detail: copy.settingsPageSessionsDetail(locale) },
  projects: { title: copy.settingsPageProjects(locale), detail: copy.settingsPageProjectsDetail(locale) },
  watching: { title: copy.settingsPageWatching(locale), detail: copy.settingsPageWatchingDetail(locale) },
  roles: { title: copy.settingsPageRoles(locale), detail: copy.settingsPageRolesDetail(locale) },
  identities: { title: copy.settingsPageIdentities(locale), detail: copy.settingsPageIdentitiesDetail(locale) },
  behavior: { title: copy.settingsPageBehavior(locale), detail: copy.settingsPageBehaviorDetail(locale) },
  general: { title: copy.settingsPageGeneral(locale), detail: copy.settingsPageGeneralDetail(locale) },
  appearance: { title: copy.settingsPageAppearance(locale), detail: copy.settingsPageAppearanceDetail(locale) },
  notifications: { title: copy.settingsPageNotifications(locale), detail: copy.settingsPageNotificationsDetail(locale) },
  keybindings: { title: copy.settingsPageKeybindings(locale), detail: copy.settingsPageKeybindingsDetail(locale) },
  chat: { title: copy.settingsPageChat(locale), detail: copy.settingsPageChatDetail(locale) },
  sidebar: { title: copy.settingsPageSidebar(locale), detail: copy.settingsPageSidebarDetail(locale) },
  dictation: { title: copy.settingsPageDictation(locale), detail: copy.settingsPageDictationDetail(locale) },
  calls: { title: copy.settingsPageCalls(locale), detail: copy.settingsPageCallsDetail(locale) },
  audio: { title: copy.settingsPageAudio(locale), detail: copy.settingsPageAudioDetail(locale) },
  keepAwake: { title: copy.settingsPageKeepAwake(locale), detail: copy.settingsPageKeepAwakeDetail(locale) },
  permissions: { title: copy.settingsPagePermissions(locale), detail: copy.settingsPagePermissionsDetail(locale) },
  about: { title: copy.aboutGroupAbout(locale), detail: '' },
};

/** The pages as the list shows them. */
export const pageGroups: { title?: string; pages: SettingsPage[] }[] = [
  { pages: ['server', 'hosts'] },
  { title: copy.settingsGroupWork(locale), pages: ['providers', 'sessions', 'projects'] },
  { title: copy.settingsGroupFleet(locale), pages: ['watching', 'roles', 'identities', 'behavior'] },
  { pages: ['general', 'appearance', 'notifications', 'keybindings'] },
  { title: copy.settingsGroupWorkspace(locale), pages: ['chat', 'sidebar'] },
  { title: copy.settingsGroupVoice(locale), pages: ['dictation', 'calls', 'audio'] },
  { title: copy.settingsGroupSystem(locale), pages: ['keepAwake', 'permissions', 'about'] },
];

/** The pages whose settings this client keeps, which go back to their defaults together. */
const kept = ['general', 'appearance', 'notifications', 'keybindings', 'chat', 'sidebar', 'dictation', 'calls', 'audio', 'keepAwake'] as const satisfies PreferencePage[];
export const keptPage = (page: SettingsPage) => kept.find((one) => one === page);
