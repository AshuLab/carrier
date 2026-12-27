import { useCallback, useSyncExternalStore, type ComponentProps, type CSSProperties } from 'react';
import { SidebarInset, SidebarProvider } from '@/components/ui/sidebar';
import type { AskMachine } from '../../connection/machine.ts';
import type { Calls } from '../../core/call/call.ts';
import type { Dictation } from '../../core/dictation/dictation.ts';
import type { EpicActions } from '../../core/fleet/epics/actions.ts';
import type { Fleet } from '../../core/fleet/fleet.ts';
import type { AllSessions } from '../../core/app/all-sessions.ts';
import { LOCAL, type Host, type Hosts } from '../../core/app/hosts.ts';
import type { Navigation, OpenSession } from '../../core/app/navigation.ts';
import * as copy from '../../core/copy/copy.generated.ts';
import type { Platform } from '../../core/preferences/capabilities.ts';
import type { PreferencesStore } from '../../core/preferences/preferences.ts';
import type { AsideMessages } from '../../core/message/aside.ts';
import type { RecordingPlayer } from '../../core/dictation/recording.ts';
import type { DictationSounds } from '../../core/dictation/sounds.ts';
import { AudioPage, type AudioParts } from '../audio/AudioPage.tsx';
import { CallPanel } from '../call/CallPanel.tsx';
import { ConversationPage } from '../chat/ConversationPage.tsx';
import { DictationPage } from '../dictation/DictationPage.tsx';
import { FloatingWindow } from '../floating/FloatingWindow.tsx';
import { FleetPage } from '../fleet/FleetPage.tsx';
import { HostsPage } from '../machine/HostsPage.tsx';
import { MachinePage } from '../machine/MachinePage.tsx';
import { NewSessionPage } from '../new-session/NewSessionPage.tsx';
import { SessionsPage } from '../sessions/SessionsPage.tsx';
import { UsagePage } from '../usage/UsagePage.tsx';
import { AppSidebar } from './AppSidebar.tsx';
import { HostNotice } from './HostNotice.tsx';
import { PlainPage } from './PlainPage.tsx';
import { Shortcuts } from './Shortcuts.tsx';
import { sidebarWidth } from './SidebarResizer.tsx';
import type { Checks } from '../../core/machine/checks.ts';
import type { Onboarding } from '../../core/onboarding/onboarding.ts';
import type { Desktop } from '../../desktop.ts';
import { KeepAwakePage } from '../keep-awake/KeepAwakePage.tsx';
import { OnboardingPage } from '../onboarding/OnboardingPage.tsx';
import { PreferencesPage } from '../settings/PreferencesPage.tsx';

type Props = {
  hosts: Hosts;
  all: AllSessions;
  aside: AsideMessages;
  fleet: Fleet;
  epics: EpicActions;
  ask: AskMachine;
  preferences: PreferencesStore;
  platform: Platform;
  dictation: Dictation;
  recording: RecordingPlayer;
  sounds?: DictationSounds;
  audio: AudioParts;
  /** Starts the sessions service of this machine, for who does not want it to start by itself. */
  startServer: () => void;
  calls: Calls;
  where: Navigation;
  firstRun: Onboarding;
  checks: Checks;
  /** Only in the desktop app. */
  desktop?: Desktop;
  permission: ComponentProps<typeof PreferencesPage>['permission'];
};

/** The first run, or everything else: never both, so the keys of what is behind it do nothing. */
export function App(props: Props) {
  const { showing } = useSyncExternalStore(props.firstRun.subscribe, props.firstRun.state);
  const { firstRun, checks, preferences, calls, dictation, desktop } = props;
  return (
    <>
      {showing ? <div className="undesigned p-6"><OnboardingPage flow={firstRun} checks={checks} preferences={preferences} locale={navigator.language} /></div> : <Window {...props} />}
      {desktop && <FloatingWindow {...{ calls, dictation, preferences }} {...desktop.floating} locale={navigator.language} />}
    </>
  );
}

/** The sidebar, and beside it the page the person is at. */
function Window(props: Props) {
  const { hosts, all, fleet, epics, preferences, platform, startServer, where } = props;
  const { hosts: every } = useSyncExternalStore(hosts.subscribe, hosts.state);
  const { hostId } = useSyncExternalStore(where.subscribe, where.state);
  const { 'sidebar.width': width } = useSyncExternalStore(preferences.subscribe, preferences.state);
  const goTo = useCallback((place: string) => {
    if (place === 'search' || place === 'message') return document.getElementById(place)?.focus();
    if (place === 'sessions' || place === 'archive' || place === 'usage') return where.show(place);
    where.show(place === 'carrier' ? 'fleet' : 'settings');
  }, [where]);
  const host = every.find(({ id }) => id === hostId) ?? every[0]!;
  return (
    <SidebarProvider className="h-svh" style={{ '--sidebar-width': `${sidebarWidth(width)}px` } as CSSProperties}>
      <Shortcuts {...{ hosts, all, fleet, epics, where, preferences, platform, goTo }} />
      <AppSidebar {...{ all, hosts, where, preferences }} />
      <SidebarInset className="h-svh min-w-0 overflow-hidden">
        <HostNotice host={host} startServer={startServer} />
        <Page key={host.id} {...props} host={host} />
      </SidebarInset>
    </SidebarProvider>
  );
}

function Page({ host, hosts, all, aside, fleet, epics, ask, preferences, platform, dictation, recording, sounds, audio, calls, where, firstRun, desktop, permission }: Props & { host: Host }) {
  const { view, session } = useSyncExternalStore(where.subscribe, where.state);
  const locale = navigator.language;
  const local = hosts.find(LOCAL)!;
  if (view === 'sessions' || view === 'snoozed' || view === 'archive') return <SessionsPage key={view} list={view} {...{ all, hosts, preferences, where }} />;
  if (view === 'fleet') return <PlainPage where={where} title={copy.fleetName(locale)}><FleetPage fleet={fleet} epics={epics} host={local} where={where} /></PlainPage>;
  if (view === 'usage') return <PlainPage where={where} title={copy.sidebarUsage(locale)}><UsagePage usage={host.usage} /></PlainPage>;
  if (view === 'call') return <PlainPage where={where} title={copy.callsCall(locale)}><CallPanel calls={calls} locale={locale} open={(sessionId) => where.open(LOCAL, { sessionId })} /></PlainPage>;
  if (view === 'settings') {
    return (
      <PlainPage where={where} title={copy.sidebarSettings(locale)}>
        <HostsPage hosts={hosts} preferences={preferences} chosen={host.id} choose={where.chooseHost} />
        <PreferencesPage store={preferences} platform={platform} permission={permission} openAtLogin={desktop?.openAtLogin} showWelcome={firstRun.show} />
        {desktop && <KeepAwakePage awake={desktop.awake} preferences={preferences} locale={locale} />}
        <AudioPage {...audio} preferences={preferences} locale={locale} />
        <DictationPage {...{ dictation, recording, sounds, preferences }} />
        <MachinePage ask={ask} host={local.connection} />
      </PlainPage>
    );
  }
  const otherHost = host.id === LOCAL ? undefined : (host.record?.name ?? host.id);
  const setOpen = (next: OpenSession) => where.open(host.id, next);
  if (session === undefined) return <NewSessionPage {...{ host, otherHost, where, preferences, aside }} sent={(made) => where.started(host.id, made)} />;
  return (
    <ConversationPage
      key={session.sessionId}
      {...{ host, hosts, otherHost, where, preferences, aside }}
      openSession={session}
      open={(sessionId) => setOpen({ sessionId })}
      openHere={host.id === LOCAL ? ({ do: how, path }) => ask(how === 'open' ? 'openFile' : 'showFile', { path }) : undefined}
      cancelled={(plan) => {
        where.chooseHost(host.id);
        void host.newSession.restore(plan);
      }}
    />
  );
}
