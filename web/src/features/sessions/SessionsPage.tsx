import { useState, useSyncExternalStore } from 'react';
import type { NewSessionDraft, SessionsStore } from '../../core/sessions/sessions.ts';

type Props = { store: SessionsStore; open(sessionId: string): void; write(): void; openDraft(draft: NewSessionDraft): Promise<void>; deleteDraft(draftId: string): Promise<unknown> };

export function SessionsPage({ store, open, write, openDraft, deleteDraft }: Props) {
  const [problem, setProblem] = useState('');
  const run = (action: Promise<unknown>) => {
    setProblem('');
    action.catch((error: Error) => setProblem(error.message));
  };
  const { loaded, sessions, drafts, refused } = useSyncExternalStore(store.subscribe, store.state);
  return (
    <section>
      <h1>Sessions</h1>
      <button onClick={write}>New session</button>
      {(problem || refused) && <p role="alert">{problem || refused?.message}</p>}
      {loaded && sessions.length === 0 && <p>No sessions.</p>}
      {drafts.length > 0 && (
        <>
          <h2>Not sent</h2>
          <ul>
            {drafts.map((draft) => (
              <li key={draft.id}>
                <button onClick={() => run(openDraft(draft))}>{draft.text || draft.files[0]?.name}</button> <button onClick={() => run(deleteDraft(draft.id))}>Delete</button>
              </li>
            ))}
          </ul>
        </>
      )}
      <ul>
        {sessions.map((session) => (
          <li key={session.id}>
            <button onClick={() => open(session.id)}>{session.title ?? 'Untitled'}</button> {session.agent} · {session.state}
          </li>
        ))}
      </ul>
    </section>
  );
}
