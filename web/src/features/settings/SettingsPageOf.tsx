import type { ComponentType } from 'react';
import type { SettingsPage } from '../../core/preferences/capabilities.ts';
import { DictationPage } from '../dictation/DictationPage.tsx';
import { AboutPage } from './AboutPage.tsx';
import { AppearancePage } from './appearance/AppearancePage.tsx';
import { AudioPage } from './AudioPage.tsx';
import { CallsPage } from './CallsPage.tsx';
import { ChatPage } from './ChatPage.tsx';
import { BehaviorPage } from './fleet/BehaviorPage.tsx';
import { IdentitiesPage } from './fleet/IdentitiesPage.tsx';
import { RolesPage } from './fleet/RolesPage.tsx';
import { WatchingPage } from './fleet/WatchingPage.tsx';
import { GeneralPage } from './GeneralPage.tsx';
import { KeepAwakePage } from './KeepAwakePage.tsx';
import { KeybindingsPage } from './KeybindingsPage.tsx';
import { HostsPage } from './machine/HostsPage.tsx';
import { ServerPage } from './machine/ServerPage.tsx';
import { PermissionsPage } from './PermissionsPage.tsx';
import { NotificationsPage } from './NotificationsPage.tsx';
import { ProjectsPage } from './projects/ProjectsPage.tsx';
import { ProvidersPage } from './providers/ProvidersPage.tsx';
import type { SettingsProps } from './settings-props.ts';
import { SessionsPage } from './SessionsPage.tsx';
import { SidebarPage } from './SidebarPage.tsx';

const pages: Record<Exclude<SettingsPage, 'keepAwake'>, ComponentType<SettingsProps>> = {
  server: ServerPage, hosts: HostsPage,
  providers: ProvidersPage, sessions: SessionsPage, projects: ProjectsPage,
  watching: WatchingPage, roles: RolesPage, identities: IdentitiesPage, behavior: BehaviorPage,
  general: GeneralPage, appearance: AppearancePage, notifications: NotificationsPage, keybindings: KeybindingsPage,
  chat: ChatPage, sidebar: SidebarPage,
  dictation: DictationPage, calls: CallsPage, audio: AudioPage,
  permissions: PermissionsPage, about: AboutPage,
};

export function SettingsPageOf({ page, ...props }: SettingsProps & { page: SettingsPage }) {
  if (page === 'keepAwake') return props.desktop && <KeepAwakePage {...props} desktop={props.desktop} />;
  const Page = pages[page];
  return <Page {...props} />;
}
