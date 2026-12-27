import { useCallback, useMemo, useSyncExternalStore, type CSSProperties } from 'react';
import { SidebarInset, SidebarProvider } from '@/components/ui/sidebar';
import type { AllSessions } from '../../core/app/all-sessions.ts';
import { LOCAL, type Host } from '../../core/app/hosts.ts';
import type { OpenSession } from '../../core/app/navigation.ts';
import * as copy from '../../core/copy/copy.generated.ts';
import type { AsideMessages } from '../../core/message/aside.ts';
import { CallPanel } from '../call/CallPanel.tsx';
import { ConversationPage } from '../chat/ConversationPage.tsx';
import { FloatingWindow } from '../floating/FloatingWindow.tsx';
import { FleetPage } from '../fleet/FleetPage.tsx';
import { NewSessionPage } from '../new-session/NewSessionPage.tsx';
import { SessionsPage } from '../sessions/SessionsPage.tsx';
import { UsagePage } from '../usage/UsagePage.tsx';
import { AppSidebar } from './AppSidebar.tsx';
import { HostNotice } from './HostNotice.tsx';
import { PlainPage } from './PlainPage.tsx';
import { Shortcuts } from './Shortcuts.tsx';
import { sidebarWidth } from './SidebarResizer.tsx';
import { OnboardingPage } from '../onboarding/OnboardingPage.tsx';
import { CodeReading } from '@/components/CodeText';
import type { SettingsParts } from '../settings/settings-props.ts';
import { SettingsView } from '../settings/SettingsView.tsx';

type Props = SettingsParts & { all: AllSessions; aside: AsideMessages };

/** The first run, or everything else: never both, so the keys of what is behind it do nothing. */
export function App(props: Props) {
  const { showing } = useSyncExternalStore(props.firstRun.subscribe, props.firstRun.state);
  const { firstRun, checks, preferences, calls, dictation, desktop } = props;
  return (
    <>
      {showing ? <OnboardingPage flow={firstRun} checks={checks} preferences={preferences} /> : <Window {...props} />}
      {desktop && <FloatingWindow {...{ calls, dictation, preferences }} {...desktop.floating} locale={navigator.language} />}
    </>
  );
}

/** The sidebar, and beside it the page the person is at. */
function Window(props: Props) {
  const { hosts, all, fleet, epics, preferences, platform, startServer, where } = props;
  const { hosts: every } = useSyncExternalStore(hosts.subscribe, hosts.state);
  const { hostId } = useSyncExternalStore(where.subscribe, where.state);
  const { 'sidebar.width': width, 'appearance.mono.wrap': wrap, 'appearance.mono.lineNumbers': lineNumbers } = useSyncExternalStore(preferences.subscribe, preferences.state);
  const goTo = useCallback((place: string) => {
    if (place === 'search' || place === 'message') return document.getElementById(place)?.focus();
    if (place === 'sessions' || place === 'archive' || place === 'usage') return where.show(place);
    where.show(place === 'carrier' ? 'fleet' : 'settings');
  }, [where]);
  const reading = useMemo(() => ({ wrap, lineNumbers }), [wrap, lineNumbers]);
  const host = every.find(({ id }) => id === hostId) ?? every[0]!;
  return (
    <SidebarProvider className="h-svh" style={{ '--sidebar-width': `${sidebarWidth(width)}px` } as CSSProperties}>
      <Shortcuts {...{ hosts, all, fleet, epics, where, preferences, platform, goTo }} />
      <AppSidebar {...{ all, hosts, where, preferences }} />
      <SidebarInset className="h-svh min-w-0 overflow-hidden">
        <HostNotice host={host} startServer={startServer} />
        <CodeReading value={reading}><Page key={host.id} {...props} host={host} /></CodeReading>
      </SidebarInset>
    </SidebarProvider>
  );
}

function Page({ host, ...props }: Props & { host: Host }) {
  const { hosts, all, aside, fleet, epics, ask, preferences, calls, where } = props;
  const { view, session } = useSyncExternalStore(where.subscribe, where.state);
  const locale = navigator.language;
  const local = hosts.find(LOCAL)!;
  if (view === 'sessions' || view === 'snoozed' || view === 'archive') return <SessionsPage key={view} list={view} {...{ all, hosts, preferences, where }} />;
  if (view === 'fleet') return <PlainPage where={where} title={copy.fleetName(locale)}><FleetPage fleet={fleet} epics={epics} host={local} where={where} /></PlainPage>;
  if (view === 'usage') return <PlainPage where={where} title={copy.sidebarUsage(locale)}><UsagePage usage={host.usage} /></PlainPage>;
  if (view === 'call') return <PlainPage where={where} title={copy.callsCall(locale)}><CallPanel calls={calls} locale={locale} open={(sessionId) => where.open(LOCAL, { sessionId })} /></PlainPage>;
  if (view === 'settings') return <SettingsView {...props} />;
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
