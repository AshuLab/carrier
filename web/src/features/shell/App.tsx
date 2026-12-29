import { cn } from 'cn';
import { useCallback, useMemo, useSyncExternalStore, type CSSProperties } from 'react';
import { SidebarInset, SidebarProvider } from '@/components/ui/sidebar';
import * as copy from '../../../../src/client/copy/copy.generated.ts';
import type { SessionThere } from '../../core/chat/feed/handed.ts';
import type { AllSessions } from '../../core/app/all-sessions.ts';
import { LOCAL, type Host } from '../../core/app/hosts.ts';
import { hostWith } from '../../core/app/named-hosts.ts';
import { askApart } from '../../core/app/from-session.ts';
import type { OpenSession } from '../../core/app/navigation.ts';
import type { EpicAnswers } from '../../core/fleet/epics/answers.ts';
import type { Choices } from '../../core/onboarding/choices.ts';
import type { CommandBus } from '../../core/app/command-bus.ts';
import type { AsideMessages } from '../../core/message/aside.ts';
import { ConversationPage, type Elsewhere } from '../chat/ConversationPage.tsx';
import { BackgroundPicture } from '../look/BackgroundPicture.tsx';
import { useBackground } from '../look/useBackground.ts';
import { windowLayout } from './window-layout.ts';
import { FloatingWindow } from '../floating/FloatingWindow.tsx';
import { FleetPage } from '../fleet/FleetPage.tsx';
import { NewSessionPage } from '../new-session/NewSessionPage.tsx';
import { SessionsPage } from '../sessions/SessionsPage.tsx';
import { UsagePage } from '../usage/UsagePage.tsx';
import { AppSidebar } from './AppSidebar.tsx';
import { SidebarToggle } from './SidebarToggle.tsx';
import { HostNotice } from './HostNotice.tsx';
import { Shortcuts } from './Shortcuts.tsx';
import { sidebarWidth } from './SidebarResizer.tsx';
import { OnboardingPage } from '../onboarding/OnboardingPage.tsx';
import { CodeReading } from '@/components/CodeText';
import type { SettingsParts } from '../settings/settings-props.ts';
import { SettingsDialog } from '../settings/SettingsDialog.tsx';

type Props = SettingsParts & { all: AllSessions; aside: AsideMessages; answers: EpicAnswers; bus: CommandBus; choices: Choices };

/** The first run, or everything else: never both, so the keys of what is behind it do nothing. */
export function App(props: Props) {
  const { showing } = useSyncExternalStore(props.firstRun.subscribe, props.firstRun.state);
  const { firstRun, checks, choices, preferences, calls, dictation, desktop } = props;
  return (
    <>
      {showing ? <OnboardingPage flow={firstRun} checks={checks} choices={choices} preferences={preferences} /> : <Window {...props} />}
      {desktop && <FloatingWindow {...{ calls, dictation, preferences }} {...desktop.floating} />}
    </>
  );
}

/** The sidebar, and beside it the page the person is at. */
function Window(props: Props) {
  const { hosts, all, fleet, epics, preferences, platform, server, where, bus } = props;
  const { hosts: every } = useSyncExternalStore(hosts.subscribe, hosts.state);
  const { hostId } = useSyncExternalStore(where.subscribe, where.state);
  const chosen = useSyncExternalStore(preferences.subscribe, preferences.state);
  const { 'sidebar.width': width, 'appearance.mono.wrap': wrap, 'appearance.mono.lineNumbers': lineNumbers } = chosen;
  const picture = useBackground(props.background, preferences);
  const layout = windowLayout(chosen, picture.isDrawn);
  const goTo = useCallback((place: string) => {
    const element = document.getElementById(place);
    if (['search', 'message', 'put-aside', 'panel-switch'].includes(place)) return element instanceof HTMLButtonElement ? element.click() : element?.focus(); // a closed search is its button
    if (place === 'sessions' || place === 'archive' || place === 'usage') return where.show(place);
    if (place === 'carrier') return where.show('fleet');
    where.settings.show();
  }, [where]);
  const reading = useMemo(() => ({ wrap, lineNumbers }), [wrap, lineNumbers]);
  const host = every.find(({ id }) => id === hostId) ?? every[0]!;
  return (
    <SidebarProvider className={cn(layout.window)} style={{ '--sidebar-width': `${sidebarWidth(width)}px` } as CSSProperties}>
      {picture.isDrawn && <BackgroundPicture {...picture} />}
      <Shortcuts {...{ hosts, all, fleet, epics, where, preferences, platform, goTo, bus }} />
      <AppSidebar {...{ all, fleet, epics, calls: props.calls, hosts, where, preferences }} updates={props.desktop?.updates} variant={layout.variant} className={cn(layout.sidebar)} />
      <SidebarInset className={cn(layout.page)}>
        <HostNotice host={host} startServer={server.start} />
        <CodeReading value={reading}><Page key={host.id} {...props} host={host} /></CodeReading>
      </SidebarInset>
      <SidebarToggle isOnCards={chosen['appearance.cards']} />
      <SettingsDialog {...props} />
    </SidebarProvider>
  );
}

function Page({ host, ...props }: Props & { host: Host }) {
  const { hosts, all, aside, dictation, fleet, epics, answers, ask, preferences, where } = props;
  const { view, session } = useSyncExternalStore(where.subscribe, where.state);
  const { rows } = useSyncExternalStore(all.subscribe, all.state);
  const local = hosts.find(LOCAL)!;
  if (view === 'sessions' || view === 'archive') return <SessionsPage key={view} list={view} {...{ all, hosts, preferences, where }} />;
  if (view === 'fleet') return <FleetPage {...{ fleet, epics, answers, where, preferences, dictation, aside }} host={local} />;
  if (view === 'usage') return <UsagePage usage={host.usage} where={where} />;
  const otherHost = host.id === LOCAL ? undefined : (host.record?.name ?? host.id);
  const row = rows.find((one) => one.hostId === host.id && one.session.id === session?.sessionId);
  const elsewhere: Elsewhere = (serverId) => {
    const other = hostWith(hosts.state().hosts, serverId);
    return other && { name: other.record?.name ?? copy.serversThisMac(navigator.language), open: (sessionId) => where.open(other.id, { sessionId }) };
  };
  const there: SessionThere = (serverId, sessionId) => {
    const other = hostWith(hosts.state().hosts, serverId);
    return other && rows.find((one) => one.hostId === other.id && one.session.id === sessionId)?.session;
  };
  const setOpen = (next: OpenSession) => where.open(host.id, next);
  if (session === undefined) return <NewSessionPage {...{ hosts, host, otherHost, where, preferences, aside, dictation }} sent={(made) => where.started(host.id, made)} />;
  return (
    <ConversationPage
      key={session.sessionId}
      {...{ host, hosts, otherHost, where, preferences, aside, dictation }}
      openSession={session}
      row={row}
      open={(sessionId) => setOpen({ sessionId })}
      {...{ elsewhere, there }}
      openHere={host.id === LOCAL ? ({ do: how, path }) => ask(how === 'open' ? 'openFile' : 'showFile', { path }) : undefined}
      askApart={row && ((words) => askApart({ hosts, where }, row, words))}
      cancelled={(plan) => {
        where.chooseHost(host.id);
        void host.newSession.restore(plan);
      }}
    />
  );
}
