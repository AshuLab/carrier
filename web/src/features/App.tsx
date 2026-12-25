import { useState, useSyncExternalStore } from 'react';
import type { Catalog } from '../core/catalog.ts';
import type { HostConnection, HostStatus } from '../core/host.ts';
import type { NewSessionStore } from '../core/new-session.ts';
import type { SessionsStore } from '../core/sessions.ts';
import { ConversationPage } from './chat/ConversationPage.tsx';
import { NewSessionPage } from './new-session/NewSessionPage.tsx';
import { SessionsPage } from './sessions/SessionsPage.tsx';

const words: Record<HostStatus, string> = {
  connecting: 'Connecting…',
  connected: 'Connected',
  denied: 'This page has no access. Run `carrier web` again to open it.',
  noService: 'The sessions service is not running. Trying again…',
  lost: 'Carrier does not answer. Is `carrier web` running? Trying again…',
  otherVersion: 'This page is from another version of Carrier. Reload it.',
};

type Open = { sessionId: string; message?: string; typedSince?: string };

export function App({ host, sessions, catalog, newSession }: { host: HostConnection; sessions: SessionsStore; catalog: Catalog; newSession: NewSessionStore }) {
  const { status } = useSyncExternalStore(host.subscribe, host.state);
  const [open, setOpen] = useState<Open>();
  return (
    <main>
      <p role="status">{words[status]}</p>
      <SessionsPage
        store={sessions}
        open={(sessionId) => setOpen({ sessionId })}
        write={() => setOpen(undefined)}
        openDraft={(draft) => {
          setOpen(undefined);
          return newSession.openDraft(draft);
        }}
        deleteDraft={(draftId) => host.ask('deleteNewDraft', { draftId })}
      />
      {open ? (
        <ConversationPage
          key={open.sessionId}
          host={host}
          {...open}
          cancelled={(plan) => {
            setOpen(undefined);
            void newSession.restore(plan);
          }}
        />
      ) : (
        <NewSessionPage host={host} catalog={catalog} store={newSession} sent={setOpen} />
      )}
    </main>
  );
}
