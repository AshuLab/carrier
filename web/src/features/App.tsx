import { useState, useSyncExternalStore } from 'react';
import type { AskMachine } from '../connection/machine.ts';
import type { Dictation } from '../core/dictation/dictation.ts';
import type { Fleet } from '../core/fleet/fleet.ts';
import type { HostStatus } from '../core/host/host.ts';
import { LOCAL, type Host, type Hosts } from '../core/host/hosts.ts';
import type { Platform } from '../core/preferences/platform.ts';
import type { PreferencesStore } from '../core/preferences/preferences.ts';
import { ConversationPage } from './chat/ConversationPage.tsx';
import { DictationPage } from './dictation/DictationPage.tsx';
import { FleetPage } from './fleet/FleetPage.tsx';
import { HostsPage } from './machine/HostsPage.tsx';
import { MachinePage } from './machine/MachinePage.tsx';
import { NewSessionPage } from './new-session/NewSessionPage.tsx';
import { SessionsPage } from './sessions/SessionsPage.tsx';
import { PreferencesPage } from './settings/PreferencesPage.tsx';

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

type Props = { hosts: Hosts; fleet: Fleet; ask: AskMachine; preferences: PreferencesStore; platform: Platform; dictation: Dictation };

export function App({ hosts, fleet, ask, preferences, platform, dictation }: Props) {
  const { hosts: all } = useSyncExternalStore(hosts.subscribe, hosts.state);
  const [chosen, choose] = useState(LOCAL);
  const local = all[0]!;
  const host = all.find(({ id }) => id === chosen) ?? local;
  return (
    <main>
      <HostsPage hosts={hosts} chosen={host.id} choose={choose} />
      <HostPage key={host.id} host={host} />
      <FleetPage fleet={fleet} />
      <PreferencesPage store={preferences} platform={platform} />
      <DictationPage dictation={dictation} preferences={preferences} />
      <MachinePage ask={ask} host={local.connection} />
    </main>
  );
}

type Open = { sessionId: string; message?: string; typedSince?: string };

/** The sessions of one host, and the one that is open or being written. */
function HostPage({ host }: { host: Host }) {
  const { connection, sessions, catalog, newSession, conversations } = host;
  const { status } = useSyncExternalStore(connection.subscribe, connection.state);
  const [open, setOpen] = useState<Open>();
  return (
    <>
      <p role="status">{words[status]}</p>
      <SessionsPage
        store={sessions}
        open={(sessionId) => setOpen({ sessionId })}
        write={() => setOpen(undefined)}
        openDraft={(draft) => {
          setOpen(undefined);
          return newSession.openDraft(draft);
        }}
        deleteDraft={(draftId) => connection.ask('deleteNewDraft', { draftId })}
      />
      {open ? (
        <ConversationPage
          key={open.sessionId}
          host={connection}
          all={conversations}
          sessions={sessions}
          catalog={catalog}
          open={(sessionId) => setOpen({ sessionId })}
          {...open}
          cancelled={(plan) => {
            setOpen(undefined);
            void newSession.restore(plan);
          }}
        />
      ) : (
        <NewSessionPage host={connection} catalog={catalog} store={newSession} sent={setOpen} />
      )}
    </>
  );
}
