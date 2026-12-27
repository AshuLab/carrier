import { useCallback, useState, useSyncExternalStore, type ComponentProps } from 'react';
import type { AskMachine } from '../../connection/machine.ts';
import type { Calls } from '../../core/call/call.ts';
import type { Dictation } from '../../core/dictation/dictation.ts';
import type { EpicActions } from '../../core/fleet/epics/actions.ts';
import type { Fleet } from '../../core/fleet/fleet.ts';
import type { HostStatus } from '../../core/host/host.ts';
import type { AllSessions } from '../../core/app/all-sessions.ts';
import { LOCAL, type Host, type Hosts } from '../../core/app/hosts.ts';
import type { Navigation, OpenSession } from '../../core/app/navigation.ts';
import type { Platform } from '../../core/preferences/capabilities.ts';
import type { PreferencesStore } from '../../core/preferences/preferences.ts';
import type { AsideMessages } from '../../core/message/aside.ts';
import type { WhileWorking } from '../../core/message/composing.ts';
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
import { DraftsList } from '../sessions/DraftsList.tsx';
import { SessionsPage, type SessionsListName } from '../sessions/SessionsPage.tsx';
import { UsagePage } from '../usage/UsagePage.tsx';
import { Shortcuts } from './Shortcuts.tsx';
import type { Checks } from '../../core/machine/checks.ts';
import type { Onboarding } from '../../core/onboarding/onboarding.ts';
import type { Desktop } from '../../desktop.ts';
import { KeepAwakePage } from '../keep-awake/KeepAwakePage.tsx';
import { OnboardingPage } from '../onboarding/OnboardingPage.tsx';
import { PreferencesPage } from '../settings/PreferencesPage.tsx';

const words: Record<HostStatus, string> = {
  connecting: 'Connecting…',
  connected: 'Connected',
  denied: 'This page has no access. Run `carrier web` again to open it.',
  unknownHost: 'This host is not in the list any more.',
  needsToken: 'This host did not accept its token.',
  blocked: 'This host blocked this machine.',
  unreachable: 'This host does not answer. Trying again…',
  noService: 'The sessions service is not running. Trying again…',
  lost: 'Carrier does not answer. Is `carrier web` running? Trying again…',
  otherVersion: 'This page is from another version of Carrier. Reload it.',
};

/** With no design yet everything is on one page: going to a place is having the keyboard there. */
const placesOf: Record<string, string> = { archive: '#sessions', search: '#sessions input', message: 'textarea' };
const focusOn = (place: string) => document.querySelector<HTMLElement>(placesOf[place] ?? `#${place}`)?.focus();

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
      {showing ? <OnboardingPage flow={firstRun} checks={checks} preferences={preferences} locale={navigator.language} /> : <Panel {...props} />}
      {desktop && <FloatingWindow {...{ calls, dictation, preferences }} {...desktop.floating} locale={navigator.language} />}
    </>
  );
}

function Panel({ hosts, all, aside, fleet, epics, ask, preferences, platform, dictation, recording, sounds, audio, startServer, calls, where, firstRun, desktop, permission }: Props) {
  const { hosts: every } = useSyncExternalStore(hosts.subscribe, hosts.state);
  const { hostId } = useSyncExternalStore(where.subscribe, where.state);
  const { 'chat.whileWorking': whileWorking } = useSyncExternalStore(preferences.subscribe, preferences.state);
  const [list, setList] = useState<SessionsListName>('sessions');
  const goTo = useCallback((place: string) => {
    if (place === 'sessions' || place === 'archive') setList(place);
    focusOn(place);
  }, []);
  const local = every[0]!;
  const host = every.find(({ id }) => id === hostId) ?? local;
  return (
    <main>
      <HostsPage hosts={hosts} preferences={preferences} chosen={host.id} choose={where.chooseHost} />
      <Shortcuts {...{ hosts, all, fleet, epics, where, preferences, platform, goTo }} />
      <div id="sessions" tabIndex={-1}><SessionsPage {...{ all, hosts, preferences, where, list, setList }} /></div>
      <HostPage key={host.id} host={host} where={where} whileWorking={whileWorking} aside={aside} ask={ask} startServer={startServer} />
      <div id="usage" tabIndex={-1}><UsagePage key={`usage ${host.id}`} usage={host.usage} /></div>
      <div id="carrier" tabIndex={-1}><FleetPage fleet={fleet} epics={epics} host={local} where={where} /></div>
      <div id="settings" tabIndex={-1}><PreferencesPage store={preferences} platform={platform} permission={permission} openAtLogin={desktop?.openAtLogin} showWelcome={firstRun.show} /></div>
      {desktop && <div id="keepAwake" tabIndex={-1}><KeepAwakePage awake={desktop.awake} preferences={preferences} locale={navigator.language} /></div>}
      <CallPanel calls={calls} locale={navigator.language} open={(sessionId) => where.open(LOCAL, { sessionId })} />
      <AudioPage {...audio} preferences={preferences} locale={navigator.language} />
      <DictationPage {...{ dictation, recording, sounds, preferences }} />
      <MachinePage ask={ask} host={local.connection} />
    </main>
  );
}

/** What is on screen of one host: a session, or the one being written. */
function HostPage({ host, where, whileWorking, aside, ask, startServer }: { startServer: () => void; host: Host; where: Navigation; whileWorking: WhileWorking; aside: AsideMessages; ask: AskMachine }) {
  const { connection, sessions, catalog, newSession, conversations } = host;
  const { status } = useSyncExternalStore(connection.subscribe, connection.state);
  const { hostId, session } = useSyncExternalStore(where.subscribe, where.state);
  const open = hostId === host.id ? session : undefined; // its host can be one that is not read yet
  const otherHost = host.id === LOCAL ? undefined : (host.record?.name ?? host.id);
  const setOpen = (session: OpenSession) => where.open(host.id, session);
  return (
    <>
      <p role="status">{words[status]}</p>
      {status === 'noService' && host.id === LOCAL && <button onClick={startServer}>Start the sessions service</button>}
      <DraftsList
        store={sessions}
        open={(draft) => {
          where.chooseHost(host.id);
          return newSession.openDraft(draft);
        }}
        remove={newSession.deleteDraft}
      />
      {open ? (
        <ConversationPage
          key={open.sessionId}
          host={connection}
          otherHost={otherHost}
          all={conversations}
          sessions={sessions}
          catalog={catalog}
          open={(sessionId) => setOpen({ sessionId })}
          whileWorking={whileWorking}
          aside={aside}
          usage={host.usage}
          openHere={host.id === LOCAL ? ({ do: how, path }) => ask(how === 'open' ? 'openFile' : 'showFile', { path }) : undefined}
          {...open}
          cancelled={(plan) => {
            where.chooseHost(host.id);
            void newSession.restore(plan);
          }}
        />
      ) : (
        <NewSessionPage host={connection} otherHost={otherHost} catalog={catalog} images={host.images} store={newSession} aside={aside} sent={(session) => where.started(host.id, session)} />
      )}
    </>
  );
}
